/*
 * Copyright (c) 2013-2026, Daniel Kirstenpfad, www.miataru.com
 *
 * LocationUpdateDeliveryCoordinatorTests.swift
 * miataruTests
 *
 * Created by Codex on 04.03.26.
 */

import Testing
import Foundation
import CoreLocation
import MiataruAPIClient
import UIKit
@testable import miataru

struct LocationUpdateDeliveryCoordinatorTests {
    @Test("Location payloads reject an unavailable device identity")
    func locationPayloadRejectsUnavailableDeviceIdentity() {
        let location = CLLocation(
            coordinate: CLLocationCoordinate2D(latitude: 49.8, longitude: 10.8),
            altitude: 250,
            horizontalAccuracy: 10,
            verticalAccuracy: 10,
            timestamp: Date(timeIntervalSince1970: 2_000)
        )

        #expect(LocationUpdateUploadService.payload(
            from: location,
            deviceID: "  ",
            deviceKey: nil,
            batteryLevel: 0.5
        ) == nil)
        #expect(LocationUpdateUploadService.payload(
            from: location,
            deviceID: "stored-device",
            deviceKey: nil,
            batteryLevel: 0.5
        )?.Device == "stored-device")
    }

    @Test("Submit queues update after transient failure")
    func submitQueuesAfterTransientFailure() async throws {
        let tempURL = temporaryOutboxURL()
        defer { try? FileManager.default.removeItem(at: tempURL.deletingLastPathComponent()) }

        let store = LocationUpdateOutboxStore(fileURL: tempURL, maxItems: 20, ttl: 3600)
        let sender = MockUpdateSender(outcomes: [
            .failure(MiataruAPIClient.APIError.requestFailed(URLError(.timedOut)))
        ])

        let coordinator = LocationUpdateDeliveryCoordinator(
            outboxStore: store,
            flushBatchSize: 25,
            flushInterval: 60,
            updateSender: { url, payload, enableHistory, retentionTime in
                try await sender.send(url: url, payload: payload, enableHistory: enableHistory, retentionTime: retentionTime)
            },
            visitorProcessor: Self.noOpVisitorProcessor
        )

        let result = await coordinator.submit(
            serverURL: URL(string: "https://example.org")!,
            payload: payload(timestamp: "1"),
            enableHistory: true,
            retentionTime: 60
        )

        switch result {
        case .queued:
            break
        default:
            Issue.record("Expected queued result")
        }

        let pendingCount = await coordinator.pendingOutboxCount()
        #expect(pendingCount == 1)
        let snapshot = await store.itemsSnapshot()
        #expect(snapshot.first?.payload.Timestamp == "1")
        #expect(snapshot.first?.enableHistory == true)
        #expect(snapshot.first?.retentionTime == 60)
        #expect(await sender.callCount == 1)
    }

    @Test("Submit queues update after expired TLS certificate failure")
    func submitQueuesAfterExpiredTLSCertificateFailure() async throws {
        let tempURL = temporaryOutboxURL()
        defer { try? FileManager.default.removeItem(at: tempURL.deletingLastPathComponent()) }

        let store = LocationUpdateOutboxStore(fileURL: tempURL, maxItems: 20, ttl: 3600)
        let sender = MockUpdateSender(outcomes: [
            .failure(MiataruAPIClient.APIError.requestFailed(URLError(.serverCertificateHasBadDate)))
        ])
        let coordinator = LocationUpdateDeliveryCoordinator(
            outboxStore: store,
            flushBatchSize: 25,
            flushInterval: 60,
            updateSender: { url, payload, enableHistory, retentionTime in
                try await sender.send(url: url, payload: payload, enableHistory: enableHistory, retentionTime: retentionTime)
            },
            visitorProcessor: Self.noOpVisitorProcessor
        )

        let result = await coordinator.submit(
            serverURL: URL(string: "https://example.org")!,
            payload: payload(timestamp: "tls-expired"),
            enableHistory: true,
            retentionTime: 60
        )

        if case .failed = result {
        } else {
            Issue.record("Expected expired TLS certificate failure to remain visible while queueing original payload")
        }
        #expect(await store.itemsSnapshot().map(\.payload.Timestamp) == ["tls-expired"])
        #expect(await sender.callCount == 1)
    }

    @Test("Submit queues update when server does not acknowledge it")
    func submitQueuesWhenServerDoesNotAcknowledge() async throws {
        let tempURL = temporaryOutboxURL()
        defer { try? FileManager.default.removeItem(at: tempURL.deletingLastPathComponent()) }

        let store = LocationUpdateOutboxStore(fileURL: tempURL, maxItems: 20, ttl: 3600)
        let sender = MockUpdateSender(outcomes: [.success(false)])
        let coordinator = LocationUpdateDeliveryCoordinator(
            outboxStore: store,
            flushBatchSize: 25,
            flushInterval: 60,
            updateSender: { url, payload, enableHistory, retentionTime in
                try await sender.send(url: url, payload: payload, enableHistory: enableHistory, retentionTime: retentionTime)
            },
            visitorProcessor: Self.noOpVisitorProcessor
        )

        let result = await coordinator.submit(
            serverURL: URL(string: "https://example.org")!,
            payload: payload(timestamp: "not-acknowledged"),
            enableHistory: true,
            retentionTime: 60
        )

        if case .failed = result {
        } else {
            Issue.record("Expected non-acknowledged update to report failure while remaining queued")
        }
        #expect(await store.itemsSnapshot().map(\.payload.Timestamp) == ["not-acknowledged"])
    }

    @Test("Startup heartbeat preserves cached location and refreshes timestamp and battery")
    func startupHeartbeatPreservesCachedLocationAndRefreshesMetadata() throws {
        let cachedTimestamp = Date(timeIntervalSince1970: 1_000)
        let heartbeatTimestamp = Date(timeIntervalSince1970: 2_000)
        let cachedLocation = CachedDeviceLocation(
            deviceID: "heartbeat-device",
            latitude: 49.860511,
            longitude: 10.859793,
            accuracy: 4.7,
            timestamp: cachedTimestamp,
            batteryLevel: 12,
            altitude: 273.2,
            speed: 12.6
        )

        let heartbeatLocation = try #require(
            LocationManager.startupHeartbeatLocation(
                from: cachedLocation,
                timestamp: heartbeatTimestamp
            )
        )
        let payload = try #require(
            LocationUpdateUploadService.payload(
                from: heartbeatLocation,
                deviceID: cachedLocation.deviceID,
                deviceKey: "key",
                batteryLevel: 0.85
            )
        )

        #expect(payload.Latitude == cachedLocation.latitude)
        #expect(payload.Longitude == cachedLocation.longitude)
        #expect(payload.HorizontalAccuracy == cachedLocation.accuracy)
        #expect(payload.Altitude == cachedLocation.altitude)
        #expect(payload.Speed == cachedLocation.speed)
        #expect(payload.Timestamp == "2000")
        #expect(payload.BatteryLevel == 85)
        #expect(cachedLocation.timestamp == cachedTimestamp)
        #expect(cachedLocation.batteryLevel == 12)
    }

    @Test("Startup heartbeat uses the current server-history setting")
    func startupHeartbeatUsesCurrentServerHistorySetting() async throws {
        let tempURL = temporaryOutboxURL()
        defer { try? FileManager.default.removeItem(at: tempURL.deletingLastPathComponent()) }

        let store = LocationUpdateOutboxStore(fileURL: tempURL, maxItems: 20, ttl: 3600)
        let sender = MockUpdateSender(outcomes: [.success(true), .success(true)])
        let historyEnabledCoordinator = LocationUpdateDeliveryCoordinator(
            outboxStore: store,
            flushBatchSize: 25,
            flushInterval: 60,
            updateSender: { url, payload, enableHistory, retentionTime in
                try await sender.send(url: url, payload: payload, enableHistory: enableHistory, retentionTime: retentionTime)
            },
            visitorProcessor: Self.noOpVisitorProcessor,
            historyEnabledProvider: { true }
        )

        let enabledResult = await historyEnabledCoordinator.submit(
            serverURL: URL(string: "https://example.org")!,
            payload: payload(timestamp: "heartbeat"),
            enableHistory: false,
            retentionTime: 60
        )

        if case .sent = enabledResult {
        } else {
            Issue.record("Expected history-enabled heartbeat submission to be sent")
        }

        let historyDisabledCoordinator = LocationUpdateDeliveryCoordinator(
            outboxStore: store,
            flushBatchSize: 25,
            flushInterval: 60,
            updateSender: { url, payload, enableHistory, retentionTime in
                try await sender.send(url: url, payload: payload, enableHistory: enableHistory, retentionTime: retentionTime)
            },
            visitorProcessor: Self.noOpVisitorProcessor,
            historyEnabledProvider: { false }
        )
        let disabledResult = await historyDisabledCoordinator.submit(
            serverURL: URL(string: "https://example.org")!,
            payload: payload(timestamp: "heartbeat-history-disabled"),
            enableHistory: true,
            retentionTime: 60
        )

        if case .sent = disabledResult {
        } else {
            Issue.record("Expected history-disabled heartbeat submission to be sent")
        }
        #expect(await sender.sentHistorySettings == [true, false])
    }

    @Test("Startup heartbeat requires enabled reporting and a stale server update")
    func startupHeartbeatRequiresEnabledReportingAndStaleServerUpdate() {
        let now = Date(timeIntervalSince1970: 20_000)
        let minimumAge = LocationManager.startupHeartbeatMinimumServerUpdateAge

        #expect(LocationManager.shouldSendStartupHeartbeat(
            reportingEnabled: false,
            lastServerUpdate: nil,
            now: now
        ) == false)
        #expect(LocationManager.shouldSendStartupHeartbeat(
            reportingEnabled: true,
            lastServerUpdate: now.addingTimeInterval(-(minimumAge - 1)),
            now: now
        ) == false)
        #expect(LocationManager.shouldSendStartupHeartbeat(
            reportingEnabled: true,
            lastServerUpdate: now.addingTimeInterval(-minimumAge),
            now: now
        ) == true)
        #expect(LocationManager.shouldSendStartupHeartbeat(
            reportingEnabled: true,
            lastServerUpdate: nil,
            now: now
        ) == true)
    }

    @Test("Submit queues update after uncertain decoding failure")
    func submitQueuesAfterDecodingFailure() async throws {
        let tempURL = temporaryOutboxURL()
        defer { try? FileManager.default.removeItem(at: tempURL.deletingLastPathComponent()) }

        let store = LocationUpdateOutboxStore(fileURL: tempURL, maxItems: 20, ttl: 3600)
        let sender = MockUpdateSender(outcomes: [
            .failure(MiataruAPIClient.APIError.decodingError(NSError(domain: "decode", code: 1)))
        ])

        let coordinator = LocationUpdateDeliveryCoordinator(
            outboxStore: store,
            flushBatchSize: 25,
            flushInterval: 60,
            updateSender: { url, payload, enableHistory, retentionTime in
                try await sender.send(url: url, payload: payload, enableHistory: enableHistory, retentionTime: retentionTime)
            },
            visitorProcessor: Self.noOpVisitorProcessor
        )

        let result = await coordinator.submit(
            serverURL: URL(string: "https://example.org")!,
            payload: payload(timestamp: "decode-failed"),
            enableHistory: true,
            retentionTime: 60
        )

        if case .queued = result {
        } else {
            Issue.record("Expected decoding failure to queue original payload")
        }

        let snapshot = await store.itemsSnapshot()
        #expect(snapshot.map(\.payload.Timestamp) == ["decode-failed"])
    }

    @Test("Unreadable outbox never reports an update as queued or overwrites its bytes")
    func unreadableOutboxRejectsSubmissionsWithoutOverwriting() async throws {
        let tempURL = temporaryOutboxURL()
        defer { try? FileManager.default.removeItem(at: tempURL.deletingLastPathComponent()) }
        try FileManager.default.createDirectory(at: tempURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let originalBytes = Data("protected-outbox-placeholder".utf8)
        let retainedURL = tempURL.appendingPathExtension("saved")
        try originalBytes.write(to: retainedURL)
        try FileManager.default.createDirectory(at: tempURL, withIntermediateDirectories: false)

        let store = LocationUpdateOutboxStore(fileURL: tempURL, maxItems: 20, ttl: 3600)
        let sender = MockUpdateSender(outcomes: [.success(true)])
        let coordinator = LocationUpdateDeliveryCoordinator(
            outboxStore: store,
            updateSender: { url, payload, enableHistory, retentionTime in
                try await sender.send(url: url, payload: payload, enableHistory: enableHistory, retentionTime: retentionTime)
            },
            visitorProcessor: Self.noOpVisitorProcessor
        )

        let directResult = await coordinator.submit(
            serverURL: URL(string: "https://example.org")!,
            payload: payload(timestamp: "direct"),
            enableHistory: true,
            retentionTime: 60
        )
        let delayedResult = await coordinator.submit(
            serverURL: URL(string: "https://example.org")!,
            payload: payload(timestamp: "delayed"),
            enableHistory: true,
            retentionTime: 60,
            deliveryDelay: 60
        )

        for result in [directResult, delayedResult] {
            if case .failed(let error) = result {
                #expect((error as? LocationUpdateDeliveryError) == .outboxUnavailable)
            } else {
                Issue.record("Expected outbox storage failure instead of a queued or sent update")
            }
        }
        #expect(await sender.callCount == 0)
        #expect(try Data(contentsOf: retainedURL) == originalBytes)
        let attributes = try FileManager.default.attributesOfItem(atPath: tempURL.path)
        #expect(attributes[.type] as? FileAttributeType == .typeDirectory)
    }

    @Test("Undecodable outbox is retained and a new location still reaches the server")
    func undecodableOutboxAllowsNewDirectSend() async throws {
        let tempURL = temporaryOutboxURL()
        defer { try? FileManager.default.removeItem(at: tempURL.deletingLastPathComponent()) }
        try FileManager.default.createDirectory(at: tempURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let originalBytes = Data("{incomplete-outbox".utf8)
        try originalBytes.write(to: tempURL)

        let store = LocationUpdateOutboxStore(fileURL: tempURL, maxItems: 20, ttl: 3600)
        let sender = MockUpdateSender(outcomes: [.success(true)])
        let coordinator = LocationUpdateDeliveryCoordinator(
            outboxStore: store,
            updateSender: { url, payload, enableHistory, retentionTime in
                try await sender.send(url: url, payload: payload, enableHistory: enableHistory, retentionTime: retentionTime)
            },
            visitorProcessor: Self.noOpVisitorProcessor
        )

        let result = await coordinator.submit(
            serverURL: URL(string: "https://example.org")!,
            payload: payload(timestamp: "new-location"),
            enableHistory: true,
            retentionTime: 60
        )
        if case .sent = result {
        } else {
            Issue.record("Expected a fresh direct location send after retaining the undecodable outbox")
        }
        #expect(await sender.sentTimestamps == ["new-location"])
        #expect(await store.count() == 0)

        let retainedFiles = try FileManager.default.contentsOfDirectory(
            at: tempURL.deletingLastPathComponent(),
            includingPropertiesForKeys: nil
        ).filter { $0.lastPathComponent.hasPrefix("locationUpdateOutbox.unreadable-") }
        #expect(retainedFiles.count == 1)
        if let retainedFile = retainedFiles.first {
            #expect(try Data(contentsOf: retainedFile) == originalBytes)
        }
    }

    @Test("Submit queues update after uncertain invalid response")
    func submitQueuesAfterInvalidResponse() async throws {
        let tempURL = temporaryOutboxURL()
        defer { try? FileManager.default.removeItem(at: tempURL.deletingLastPathComponent()) }

        let store = LocationUpdateOutboxStore(fileURL: tempURL, maxItems: 20, ttl: 3600)
        let sender = MockUpdateSender(outcomes: [
            .failure(MiataruAPIClient.APIError.invalidResponse(nil))
        ])

        let coordinator = LocationUpdateDeliveryCoordinator(
            outboxStore: store,
            flushBatchSize: 25,
            flushInterval: 60,
            updateSender: { url, payload, enableHistory, retentionTime in
                try await sender.send(url: url, payload: payload, enableHistory: enableHistory, retentionTime: retentionTime)
            },
            visitorProcessor: Self.noOpVisitorProcessor
        )

        let result = await coordinator.submit(
            serverURL: URL(string: "https://example.org")!,
            payload: payload(timestamp: "invalid-response"),
            enableHistory: true,
            retentionTime: 60
        )

        if case .queued = result {
        } else {
            Issue.record("Expected invalid response to queue original payload")
        }

        let snapshot = await store.itemsSnapshot()
        #expect(snapshot.map(\.payload.Timestamp) == ["invalid-response"])
    }

    @Test("Submit appends behind pending outbox instead of bypassing order")
    func submitAppendsBehindPendingOutbox() async throws {
        let tempURL = temporaryOutboxURL()
        defer { try? FileManager.default.removeItem(at: tempURL.deletingLastPathComponent()) }

        let store = LocationUpdateOutboxStore(fileURL: tempURL, maxItems: 20, ttl: 3600)
        await store.enqueue(serverURL: URL(string: "https://example.org")!, payload: payload(timestamp: "old"), enableHistory: true, retentionTime: 60)

        let sender = MockUpdateSender(outcomes: [
            .success(true),
            .success(true)
        ])

        let coordinator = LocationUpdateDeliveryCoordinator(
            outboxStore: store,
            flushBatchSize: 25,
            flushInterval: 60,
            updateSender: { url, payload, enableHistory, retentionTime in
                try await sender.send(url: url, payload: payload, enableHistory: enableHistory, retentionTime: retentionTime)
            },
            visitorProcessor: Self.noOpVisitorProcessor
        )

        let result = await coordinator.submit(
            serverURL: URL(string: "https://example.org")!,
            payload: payload(timestamp: "new"),
            enableHistory: false,
            retentionTime: 90
        )

        switch result {
        case .queued:
            break
        default:
            Issue.record("Expected queued result when older outbox entries exist")
        }

        var snapshot = await store.itemsSnapshot()
        #expect(snapshot.map(\.payload.Timestamp) == ["old", "new"])
        #expect(snapshot[1].enableHistory == false)
        #expect(snapshot[1].retentionTime == 90)
        #expect(await sender.callCount == 0)

        await coordinator.flushOutboxNow()

        snapshot = await store.itemsSnapshot()
        #expect(snapshot.isEmpty)
        #expect(await sender.sentTimestamps == ["old", "new"])
    }

    @Test("Submit with pending outbox schedules deferred drain")
    func submitWithPendingOutboxSchedulesDeferredDrain() async throws {
        let tempURL = temporaryOutboxURL()
        defer { try? FileManager.default.removeItem(at: tempURL.deletingLastPathComponent()) }

        let store = LocationUpdateOutboxStore(fileURL: tempURL, maxItems: 20, ttl: 3600)
        await store.enqueue(serverURL: URL(string: "https://example.org")!, payload: payload(timestamp: "old"), enableHistory: true, retentionTime: 60)

        let sender = MockUpdateSender(outcomes: [
            .success(true),
            .success(true)
        ])

        let coordinator = LocationUpdateDeliveryCoordinator(
            outboxStore: store,
            flushBatchSize: 25,
            flushInterval: 60,
            deferredFlushDelay: 0.05,
            updateSender: { url, payload, enableHistory, retentionTime in
                try await sender.send(url: url, payload: payload, enableHistory: enableHistory, retentionTime: retentionTime)
            },
            visitorProcessor: Self.noOpVisitorProcessor
        )

        let result = await coordinator.submit(
            serverURL: URL(string: "https://example.org")!,
            payload: payload(timestamp: "new"),
            enableHistory: false,
            retentionTime: 90
        )

        switch result {
        case .queued:
            break
        default:
            Issue.record("Expected queued result when older outbox entries exist")
        }

        try await Task.sleep(nanoseconds: 200_000_000)

        #expect(await store.count() == 0)
        #expect(await sender.sentTimestamps == ["old", "new"])
        await coordinator.stopPeriodicFlushTaskForTesting()
    }

    @Test("Background upload drains a pending outbox before its protected submission ends")
    @MainActor
    func backgroundUploadDrainsPendingOutboxBeforeReturning() async throws {
        let tempURL = temporaryOutboxURL()
        defer { try? FileManager.default.removeItem(at: tempURL.deletingLastPathComponent()) }

        let serverURL = URL(string: "https://example.org")!
        let store = LocationUpdateOutboxStore(fileURL: tempURL, maxItems: 20, ttl: 3600)
        await store.enqueue(serverURL: serverURL, payload: payload(timestamp: "old"), enableHistory: true, retentionTime: 60)
        let sender = MockUpdateSender(outcomes: [.success(true), .success(true)])
        let coordinator = LocationUpdateDeliveryCoordinator(
            outboxStore: store,
            flushInterval: 60,
            deferredFlushDelay: 60,
            updateSender: { url, payload, enableHistory, retentionTime in
                try await sender.send(url: url, payload: payload, enableHistory: enableHistory, retentionTime: retentionTime)
            },
            visitorProcessor: Self.noOpVisitorProcessor
        )
        let service = LocationUpdateUploadService(coordinator: coordinator)
        let location = CLLocation(
            coordinate: CLLocationCoordinate2D(latitude: 50, longitude: 8),
            altitude: 0,
            horizontalAccuracy: 15,
            verticalAccuracy: 15,
            timestamp: Date(timeIntervalSince1970: 2_000)
        )

        let result = await service.submit(
            location: location,
            serverURL: serverURL,
            deviceID: "TEST_DEVICE",
            deviceKey: "KEY",
            enableHistory: true,
            retentionTime: 60,
            deliveryDelay: nil,
            visitorCheckMinimumInterval: nil,
            processKnownVisitorAlerts: false,
            applicationState: .background,
            batteryLevel: 0.8
        )

        if case .delivery(.sent) = result {
        } else {
            Issue.record("Expected the protected background submission to deliver both queued updates")
        }
        #expect(await sender.sentTimestamps == ["old", "2000"])
        #expect(await store.count() == 0)
    }

    @Test("Background submission retains new and old updates when the queued head is not acknowledged")
    func backgroundSubmissionRetainsFIFOAfterHeadFailure() async throws {
        let tempURL = temporaryOutboxURL()
        defer { try? FileManager.default.removeItem(at: tempURL.deletingLastPathComponent()) }

        let serverURL = URL(string: "https://example.org")!
        let store = LocationUpdateOutboxStore(fileURL: tempURL, maxItems: 20, ttl: 3600)
        await store.enqueue(serverURL: serverURL, payload: payload(timestamp: "old"), enableHistory: true, retentionTime: 60)
        let sender = MockUpdateSender(outcomes: [.success(false)])
        let coordinator = LocationUpdateDeliveryCoordinator(
            outboxStore: store,
            flushInterval: 60,
            deferredFlushDelay: 60,
            updateSender: { url, payload, enableHistory, retentionTime in
                try await sender.send(url: url, payload: payload, enableHistory: enableHistory, retentionTime: retentionTime)
            },
            visitorProcessor: Self.noOpVisitorProcessor
        )

        let result = await coordinator.submit(
            serverURL: serverURL,
            payload: payload(timestamp: "new"),
            enableHistory: true,
            retentionTime: 60,
            flushPendingDuringSubmission: true
        )

        if case .queued = result {
        } else {
            Issue.record("Expected the new update to stay queued behind a failed head")
        }
        #expect(await sender.sentTimestamps == ["old"])
        #expect(await store.itemsSnapshot().map(\.payload.Timestamp) == ["old", "new"])
    }

    @Test("Submit during in-flight direct send queues without waiting")
    func submitDuringInFlightDirectSendQueuesWithoutWaiting() async throws {
        let tempURL = temporaryOutboxURL()
        defer { try? FileManager.default.removeItem(at: tempURL.deletingLastPathComponent()) }

        let store = LocationUpdateOutboxStore(fileURL: tempURL, maxItems: 20, ttl: 3600)
        let sender = BlockingFirstUpdateSender()
        let coordinator = LocationUpdateDeliveryCoordinator(
            outboxStore: store,
            flushBatchSize: 25,
            flushInterval: 60,
            deferredFlushDelay: 0.2,
            updateSender: { url, payload, enableHistory, retentionTime in
                try await sender.send(url: url, payload: payload, enableHistory: enableHistory, retentionTime: retentionTime)
            },
            visitorProcessor: Self.noOpVisitorProcessor
        )

        let firstTask = Task {
            await coordinator.submit(
                serverURL: URL(string: "https://example.org")!,
                payload: payload(timestamp: "first"),
                enableHistory: true,
                retentionTime: 60
            )
        }
        await sender.waitForFirstCall()

        let secondTask = Task {
            await coordinator.submit(
                serverURL: URL(string: "https://example.org")!,
                payload: payload(timestamp: "second"),
                enableHistory: true,
                retentionTime: 60
            )
        }

        try await Task.sleep(nanoseconds: 50_000_000)
        let snapshotWhileFirstSendIsBlocked = await store.itemsSnapshot()
        #expect(snapshotWhileFirstSendIsBlocked.map(\.payload.Timestamp) == ["first", "second"])

        let restartedStore = LocationUpdateOutboxStore(fileURL: tempURL, maxItems: 20, ttl: 3600)
        #expect(await restartedStore.itemsSnapshot().map(\.payload.Timestamp) == ["first", "second"])

        await sender.releaseFirstCall()
        if case .sent = await firstTask.value {
        } else {
            Issue.record("Expected first direct submit to report sent after release")
        }
        if case .queued = await secondTask.value {
        } else {
            Issue.record("Expected second submit to queue while first send is in flight")
        }
        await coordinator.stopPeriodicFlushTaskForTesting()
    }

    @Test("Direct send survives process termination before the server responds")
    func inFlightDirectSendIsPersistedBeforeNetworkCompletion() async throws {
        let tempURL = temporaryOutboxURL()
        defer { try? FileManager.default.removeItem(at: tempURL.deletingLastPathComponent()) }

        let store = LocationUpdateOutboxStore(fileURL: tempURL, maxItems: 20, ttl: 3600)
        let sender = BlockingFirstUpdateSender()
        let coordinator = LocationUpdateDeliveryCoordinator(
            outboxStore: store,
            flushInterval: 60,
            updateSender: { url, payload, enableHistory, retentionTime in
                try await sender.send(url: url, payload: payload, enableHistory: enableHistory, retentionTime: retentionTime)
            },
            visitorProcessor: Self.noOpVisitorProcessor
        )

        let sendTask = Task {
            await coordinator.submit(
                serverURL: URL(string: "https://example.org")!,
                payload: payload(timestamp: "survives-relaunch"),
                enableHistory: true,
                retentionTime: 60
            )
        }
        await sender.waitForFirstCall()

        let restartedStore = LocationUpdateOutboxStore(fileURL: tempURL, maxItems: 20, ttl: 3600)
        #expect(await restartedStore.itemsSnapshot().map(\.payload.Timestamp) == ["survives-relaunch"])

        await sender.releaseFirstCall()
        if case .sent = await sendTask.value {
        } else {
            Issue.record("Expected the direct send to succeed")
        }
        #expect(await store.count() == 0)
        await coordinator.stopPeriodicFlushTaskForTesting()
    }

    @Test("Relaunch immediately retries a persisted direct-send head")
    func relaunchRetriesPersistedDirectSendHead() async throws {
        let tempURL = temporaryOutboxURL()
        defer { try? FileManager.default.removeItem(at: tempURL.deletingLastPathComponent()) }

        let originalStore = LocationUpdateOutboxStore(fileURL: tempURL, maxItems: 20, ttl: 3600)
        await originalStore.enqueue(
            serverURL: URL(string: "https://example.org")!,
            payload: payload(timestamp: "interrupted"),
            enableHistory: true,
            retentionTime: 60
        )

        let relaunchedStore = LocationUpdateOutboxStore(fileURL: tempURL, maxItems: 20, ttl: 3600)
        let sender = MockUpdateSender(outcomes: [.success(true)])
        let coordinator = LocationUpdateDeliveryCoordinator(
            outboxStore: relaunchedStore,
            flushInterval: 60,
            updateSender: { url, payload, enableHistory, retentionTime in
                try await sender.send(url: url, payload: payload, enableHistory: enableHistory, retentionTime: retentionTime)
            },
            visitorProcessor: Self.noOpVisitorProcessor
        )

        await coordinator.start()
        #expect(await relaunchedStore.count() == 0)
        #expect(await sender.sentTimestamps == ["interrupted"])
        await coordinator.stopPeriodicFlushTaskForTesting()
    }

    @Test("Discard during a direct send does not resurrect its queued head")
    func discardDuringDirectSendDoesNotRestoreHead() async throws {
        let tempURL = temporaryOutboxURL()
        defer { try? FileManager.default.removeItem(at: tempURL.deletingLastPathComponent()) }

        let store = LocationUpdateOutboxStore(fileURL: tempURL, maxItems: 20, ttl: 3600)
        let sender = BlockingFirstUpdateSender(firstOutcome: .failure(
            MiataruAPIClient.APIError.requestFailed(URLError(.timedOut))
        ))
        let coordinator = LocationUpdateDeliveryCoordinator(
            outboxStore: store,
            flushInterval: 60,
            updateSender: { url, payload, enableHistory, retentionTime in
                try await sender.send(url: url, payload: payload, enableHistory: enableHistory, retentionTime: retentionTime)
            },
            visitorProcessor: Self.noOpVisitorProcessor
        )

        let sendTask = Task {
            await coordinator.submit(
                serverURL: URL(string: "https://example.org")!,
                payload: payload(timestamp: "discarded"),
                enableHistory: true,
                retentionTime: 60
            )
        }
        await sender.waitForFirstCall()
        await coordinator.discardPendingOutbox()
        await sender.releaseFirstCall()

        if case .dropped = await sendTask.value {
        } else {
            Issue.record("Expected discarded direct send to stay discarded")
        }
        #expect(await store.count() == 0)
        await coordinator.stopPeriodicFlushTaskForTesting()
    }

    @Test("In-flight direct send drains queued tail in FIFO order")
    func inFlightDirectSendDrainsQueuedTailInFIFOOrder() async throws {
        let tempURL = temporaryOutboxURL()
        defer { try? FileManager.default.removeItem(at: tempURL.deletingLastPathComponent()) }

        let store = LocationUpdateOutboxStore(fileURL: tempURL, maxItems: 20, ttl: 3600)
        let sender = BlockingFirstUpdateSender()
        let coordinator = LocationUpdateDeliveryCoordinator(
            outboxStore: store,
            flushBatchSize: 25,
            flushInterval: 60,
            deferredFlushDelay: 0.05,
            updateSender: { url, payload, enableHistory, retentionTime in
                try await sender.send(url: url, payload: payload, enableHistory: enableHistory, retentionTime: retentionTime)
            },
            visitorProcessor: Self.noOpVisitorProcessor
        )

        let firstTask = Task {
            await coordinator.submit(
                serverURL: URL(string: "https://example.org")!,
                payload: payload(timestamp: "first"),
                enableHistory: true,
                retentionTime: 60
            )
        }
        await sender.waitForFirstCall()

        let secondResult = await coordinator.submit(
            serverURL: URL(string: "https://example.org")!,
            payload: payload(timestamp: "second"),
            enableHistory: false,
            retentionTime: 90
        )
        if case .queued = secondResult {
        } else {
            Issue.record("Expected second submit to queue behind in-flight direct send")
        }

        await sender.releaseFirstCall()
        _ = await firstTask.value
        try await Task.sleep(nanoseconds: 200_000_000)

        #expect(await store.count() == 0)
        #expect(await sender.sentTimestamps == ["first", "second"])
        await coordinator.stopPeriodicFlushTaskForTesting()
    }

    @Test("Submission queues while an acknowledged flush is still finishing")
    func submissionQueuesWhileAcknowledgedFlushIsStillFinishing() async throws {
        let tempURL = temporaryOutboxURL()
        defer { try? FileManager.default.removeItem(at: tempURL.deletingLastPathComponent()) }

        let serverURL = URL(string: "https://example.org")!
        let store = LocationUpdateOutboxStore(fileURL: tempURL, maxItems: 20, ttl: 3600)
        #expect(await store.enqueue(
            serverURL: serverURL,
            payload: payload(timestamp: "already-queued"),
            enableHistory: true,
            retentionTime: 60
        ))

        let sender = MockUpdateSender(outcomes: [.success(true), .success(true)])
        let flushObserver = BlockingFirstFlushObserver()
        let coordinator = LocationUpdateDeliveryCoordinator(
            outboxStore: store,
            flushInterval: 60,
            deferredFlushDelay: 1,
            updateSender: { url, payload, enableHistory, retentionTime in
                try await sender.send(url: url, payload: payload, enableHistory: enableHistory, retentionTime: retentionTime)
            },
            visitorProcessor: Self.noOpVisitorProcessor,
            flushObserver: { item, trigger, flushedAt in
                await flushObserver.observe(item: item, trigger: trigger, flushedAt: flushedAt)
            }
        )

        let flushTask = Task { await coordinator.flushOutboxNow() }
        await flushObserver.waitForFirstCall()
        #expect(await store.count() == 0)

        let concurrentResult = await coordinator.submit(
            serverURL: serverURL,
            payload: payload(timestamp: "submitted-during-flush"),
            enableHistory: true,
            retentionTime: 60
        )
        if case .queued = concurrentResult {
        } else {
            Issue.record("Expected a submission during an active flush to queue")
        }
        #expect(await sender.sentTimestamps == ["already-queued"])
        #expect(await store.itemsSnapshot().map(\.payload.Timestamp) == ["submitted-during-flush"])

        await flushObserver.releaseFirstCall()
        await flushTask.value

        #expect(await sender.sentTimestamps == ["already-queued", "submitted-during-flush"])
        #expect(await store.count() == 0)
        await coordinator.stopPeriodicFlushTaskForTesting()
    }

    @Test("Retryable in-flight direct failure queues original before later submissions")
    func retryableInFlightDirectFailureQueuesOriginalBeforeLaterSubmissions() async throws {
        let tempURL = temporaryOutboxURL()
        defer { try? FileManager.default.removeItem(at: tempURL.deletingLastPathComponent()) }

        let store = LocationUpdateOutboxStore(fileURL: tempURL, maxItems: 20, ttl: 3600)
        let sender = BlockingFirstUpdateSender(firstOutcome: .failure(MiataruAPIClient.APIError.requestFailed(URLError(.timedOut))))
        let coordinator = LocationUpdateDeliveryCoordinator(
            outboxStore: store,
            flushBatchSize: 25,
            flushInterval: 60,
            deferredFlushDelay: 0.5,
            updateSender: { url, payload, enableHistory, retentionTime in
                try await sender.send(url: url, payload: payload, enableHistory: enableHistory, retentionTime: retentionTime)
            },
            visitorProcessor: Self.noOpVisitorProcessor
        )

        let firstTask = Task {
            await coordinator.submit(
                serverURL: URL(string: "https://example.org")!,
                payload: payload(timestamp: "first"),
                enableHistory: true,
                retentionTime: 60
            )
        }
        await sender.waitForFirstCall()

        let secondResult = await coordinator.submit(
            serverURL: URL(string: "https://example.org")!,
            payload: payload(timestamp: "second"),
            enableHistory: true,
            retentionTime: 60
        )
        if case .queued = secondResult {
        } else {
            Issue.record("Expected second submit to queue while first send is in flight")
        }

        await sender.releaseFirstCall()
        if case .queued = await firstTask.value {
        } else {
            Issue.record("Expected retryable first send failure to queue original payload")
        }

        var snapshot = await store.itemsSnapshot()
        #expect(snapshot.map(\.payload.Timestamp) == ["first", "second"])

        await coordinator.flushOutboxNow()

        snapshot = await store.itemsSnapshot()
        #expect(snapshot.isEmpty)
        #expect(await sender.sentTimestamps == ["first", "first", "second"])
        await coordinator.stopPeriodicFlushTaskForTesting()
    }

    @Test("Delayed submit batches updates until the selected delivery window")
    func delayedSubmitBatchesUpdatesUntilDeliveryWindow() async throws {
        let tempURL = temporaryOutboxURL()
        defer { try? FileManager.default.removeItem(at: tempURL.deletingLastPathComponent()) }

        let store = LocationUpdateOutboxStore(fileURL: tempURL, maxItems: 20, ttl: 3600)
        let sender = MockUpdateSender(outcomes: [
            .success(true),
            .success(true)
        ])

        let coordinator = LocationUpdateDeliveryCoordinator(
            outboxStore: store,
            flushBatchSize: 25,
            flushInterval: 60,
            deferredFlushDelay: 0.05,
            updateSender: { url, payload, enableHistory, retentionTime in
                try await sender.send(url: url, payload: payload, enableHistory: enableHistory, retentionTime: retentionTime)
            },
            visitorProcessor: Self.noOpVisitorProcessor
        )

        let firstResult = await coordinator.submit(
            serverURL: URL(string: "https://example.org")!,
            payload: payload(timestamp: "1"),
            enableHistory: true,
            retentionTime: 60,
            deliveryDelay: 0.1,
            visitorCheckMinimumInterval: 600
        )
        let secondResult = await coordinator.submit(
            serverURL: URL(string: "https://example.org")!,
            payload: payload(timestamp: "2"),
            enableHistory: true,
            retentionTime: 60,
            deliveryDelay: 0.1,
            visitorCheckMinimumInterval: 600
        )

        if case .queued = firstResult {
        } else {
            Issue.record("Expected first delayed update to be queued")
        }
        if case .queued = secondResult {
        } else {
            Issue.record("Expected second delayed update to be queued")
        }

        var snapshot = await store.itemsSnapshot()
        #expect(snapshot.map(\.payload.Timestamp) == ["1", "2"])
        #expect(snapshot[0].availableAfter == snapshot[1].availableAfter)
        #expect(snapshot[0].visitorCheckMinimumInterval == 600)
        #expect(snapshot[1].visitorCheckMinimumInterval == 600)
        #expect(await sender.callCount == 0)

        try await Task.sleep(nanoseconds: 300_000_000)

        snapshot = await store.itemsSnapshot()
        #expect(snapshot.isEmpty)
        #expect(await sender.sentTimestamps == ["1", "2"])
        await coordinator.stopPeriodicFlushTaskForTesting()
    }

    @Test("Flush forwards queued visitor check context")
    func flushForwardsQueuedVisitorCheckContext() async throws {
        let tempURL = temporaryOutboxURL()
        defer { try? FileManager.default.removeItem(at: tempURL.deletingLastPathComponent()) }

        let store = LocationUpdateOutboxStore(fileURL: tempURL, maxItems: 20, ttl: 3600)
        await store.enqueue(
            serverURL: URL(string: "https://example.org")!,
            payload: payload(timestamp: "visitor-check"),
            enableHistory: true,
            retentionTime: 60,
            visitorCheckMinimumInterval: 600,
            processKnownVisitorAlerts: true
        )

        let sender = MockUpdateSender(outcomes: [.success(true)])
        let visitorProcessor = RecordingVisitorProcessor()
        let coordinator = LocationUpdateDeliveryCoordinator(
            outboxStore: store,
            flushBatchSize: 25,
            flushInterval: 60,
            updateSender: { url, payload, enableHistory, retentionTime in
                try await sender.send(url: url, payload: payload, enableHistory: enableHistory, retentionTime: retentionTime)
            },
            visitorProcessor: { url, minimumInterval, processKnownVisitorAlerts in
                await visitorProcessor.record(
                    url: url,
                    minimumInterval: minimumInterval,
                    processKnownVisitorAlerts: processKnownVisitorAlerts
                )
            }
        )

        await coordinator.flushOutboxNow()

        var records = await visitorProcessor.recordsSnapshot()
        for _ in 0..<100 {
            if !records.isEmpty { break }
            try await Task.sleep(nanoseconds: 50_000_000)
            records = await visitorProcessor.recordsSnapshot()
        }
        #expect(records.count == 1)
        #expect(records.first?.urlString == "https://example.org")
        #expect(records.first?.minimumInterval == 600)
        #expect(records.first?.processKnownVisitorAlerts == true)
    }

    @Test("Flush observer receives original queued payload metadata")
    func flushObserverReceivesOriginalQueuedPayloadMetadata() async throws {
        let tempURL = temporaryOutboxURL()
        defer { try? FileManager.default.removeItem(at: tempURL.deletingLastPathComponent()) }

        let store = LocationUpdateOutboxStore(fileURL: tempURL, maxItems: 20, ttl: 3600)
        await store.enqueue(
            serverURL: URL(string: "https://example.org")!,
            payload: payload(timestamp: "original-timestamp"),
            enableHistory: false,
            retentionTime: 90
        )

        let sender = MockUpdateSender(outcomes: [.success(true)])
        let flushObserver = RecordingFlushObserver()
        let coordinator = LocationUpdateDeliveryCoordinator(
            outboxStore: store,
            flushBatchSize: 25,
            flushInterval: 60,
            updateSender: { url, payload, enableHistory, retentionTime in
                try await sender.send(url: url, payload: payload, enableHistory: enableHistory, retentionTime: retentionTime)
            },
            visitorProcessor: Self.noOpVisitorProcessor,
            flushObserver: { item, trigger, flushedAt in
                await flushObserver.record(item: item, trigger: trigger, flushedAt: flushedAt)
            }
        )

        await coordinator.flushOutboxNow()

        let records = await flushObserver.recordsSnapshot()
        #expect(records.count == 1)
        #expect(records.first?.timestamp == "original-timestamp")
        #expect(records.first?.trigger == "manual")
        #expect(records.first?.enableHistory == false)
        #expect(records.first?.retentionTime == 90)
    }

    @Test("Flush replaces a stale queued history flag with the current setting")
    func flushUsesCurrentServerHistorySettingForQueuedUpdate() async throws {
        let tempURL = temporaryOutboxURL()
        defer { try? FileManager.default.removeItem(at: tempURL.deletingLastPathComponent()) }

        let store = LocationUpdateOutboxStore(fileURL: tempURL, maxItems: 20, ttl: 3600)
        await store.enqueue(
            serverURL: URL(string: "https://example.org")!,
            payload: payload(timestamp: "legacy-heartbeat"),
            enableHistory: false,
            retentionTime: 90
        )

        let sender = MockUpdateSender(outcomes: [.success(true)])
        let coordinator = LocationUpdateDeliveryCoordinator(
            outboxStore: store,
            flushBatchSize: 25,
            flushInterval: 60,
            updateSender: { url, payload, enableHistory, retentionTime in
                try await sender.send(url: url, payload: payload, enableHistory: enableHistory, retentionTime: retentionTime)
            },
            visitorProcessor: Self.noOpVisitorProcessor,
            historyEnabledProvider: { true }
        )

        await coordinator.flushOutboxNow()

        #expect(await sender.sentTimestamps == ["legacy-heartbeat"])
        #expect(await sender.sentHistorySettings == [true])
        #expect(await coordinator.pendingOutboxCount() == 0)
    }

    @Test("Flush gate blocks automatic sends until server update pause ends")
    func flushGateBlocksSendsUntilServerUpdatePauseEnds() async throws {
        let tempURL = temporaryOutboxURL()
        defer { try? FileManager.default.removeItem(at: tempURL.deletingLastPathComponent()) }

        let store = LocationUpdateOutboxStore(fileURL: tempURL, maxItems: 20, ttl: 3600)
        await store.enqueue(
            serverURL: URL(string: "https://example.org")!,
            payload: payload(timestamp: "paused"),
            enableHistory: true,
            retentionTime: 60
        )

        let sender = MockUpdateSender(outcomes: [.success(true)])
        let gate = FlushEligibilityGate(allowed: false)
        let coordinator = LocationUpdateDeliveryCoordinator(
            outboxStore: store,
            flushBatchSize: 25,
            flushInterval: 60,
            updateSender: { url, payload, enableHistory, retentionTime in
                try await sender.send(url: url, payload: payload, enableHistory: enableHistory, retentionTime: retentionTime)
            },
            visitorProcessor: Self.noOpVisitorProcessor,
            flushEligibilityProvider: {
                await gate.isAllowed()
            }
        )

        await coordinator.flushOutboxNow()
        #expect(await sender.callCount == 0)
        #expect(await store.count() == 1)

        await gate.setAllowed(true)
        await coordinator.flushOutboxNow()

        #expect(await sender.sentTimestamps == ["paused"])
        #expect(await store.count() == 0)
    }

    @Test("Discarded pause outbox is not delivered after server update pause ends")
    func discardedPauseOutboxIsNotDeliveredAfterServerUpdatePauseEnds() async throws {
        let tempURL = temporaryOutboxURL()
        defer { try? FileManager.default.removeItem(at: tempURL.deletingLastPathComponent()) }

        let store = LocationUpdateOutboxStore(fileURL: tempURL, maxItems: 20, ttl: 3600)
        await store.enqueue(
            serverURL: URL(string: "https://example.org")!,
            payload: payload(timestamp: "queued-before-pause"),
            enableHistory: true,
            retentionTime: 60
        )

        let sender = MockUpdateSender(outcomes: [.success(true)])
        let gate = FlushEligibilityGate(allowed: false)
        let coordinator = LocationUpdateDeliveryCoordinator(
            outboxStore: store,
            flushBatchSize: 25,
            flushInterval: 60,
            updateSender: { url, payload, enableHistory, retentionTime in
                try await sender.send(url: url, payload: payload, enableHistory: enableHistory, retentionTime: retentionTime)
            },
            visitorProcessor: Self.noOpVisitorProcessor,
            flushEligibilityProvider: {
                await gate.isAllowed()
            }
        )

        await coordinator.discardPendingOutbox()
        await gate.setAllowed(true)
        await coordinator.flushOutboxNow()

        #expect(await sender.callCount == 0)
        #expect(await store.count() == 0)
    }

    @Test("Submit drops new updates while server update pause gate is closed")
    func submitDropsNewUpdatesWhileServerUpdatePauseGateIsClosed() async throws {
        let tempURL = temporaryOutboxURL()
        defer { try? FileManager.default.removeItem(at: tempURL.deletingLastPathComponent()) }

        let store = LocationUpdateOutboxStore(fileURL: tempURL, maxItems: 20, ttl: 3600)
        let sender = MockUpdateSender(outcomes: [.success(true)])
        let gate = FlushEligibilityGate(allowed: false)
        let coordinator = LocationUpdateDeliveryCoordinator(
            outboxStore: store,
            flushBatchSize: 25,
            flushInterval: 60,
            updateSender: { url, payload, enableHistory, retentionTime in
                try await sender.send(url: url, payload: payload, enableHistory: enableHistory, retentionTime: retentionTime)
            },
            visitorProcessor: Self.noOpVisitorProcessor,
            flushEligibilityProvider: {
                await gate.isAllowed()
            }
        )

        let dropped = await coordinator.submit(
            serverURL: URL(string: "https://example.org")!,
            payload: payload(timestamp: "during-pause"),
            enableHistory: true,
            retentionTime: 60
        )

        if case .dropped = dropped {
        } else {
            Issue.record("Expected server update pause to drop the update")
        }
        #expect(await sender.callCount == 0)
        #expect(await store.count() == 0)

        await gate.setAllowed(true)
        let sent = await coordinator.submit(
            serverURL: URL(string: "https://example.org")!,
            payload: payload(timestamp: "after-pause"),
            enableHistory: true,
            retentionTime: 60
        )

        if case .sent = sent {
        } else {
            Issue.record("Expected updates after the pause to send normally")
        }
        #expect(await sender.sentTimestamps == ["after-pause"])
        #expect(await store.count() == 0)
    }

    @Test("Flushed upload diagnostics are coalesced")
    @MainActor
    func flushedUploadDiagnosticsAreCoalesced() throws {
        let suiteName = "LocationUpdateDeliveryDiagnosticsTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("LocationUpdateDeliveryDiagnosticsTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let diagnosticsURL = directoryURL.appendingPathComponent("diagnostics.json")

        let diagnosticsLog = LocationDiagnosticsLogStore(
            userDefaults: defaults,
            fileURL: diagnosticsURL,
            automaticallyFlushesDeferredPersistence: false,
            registersLifecycleFlushObservers: false
        )
        diagnosticsLog.setEnabled(true)

        let enqueuedAt = Date(timeIntervalSince1970: 1_000)
        let flushedAt = Date(timeIntervalSince1970: 2_000)
        for index in 1...101 {
            let item = LocationUpdateOutboxItem(
                serverURLString: "https://example.org",
                enqueuedAt: enqueuedAt.addingTimeInterval(TimeInterval(index)),
                attemptCount: index,
                payload: payload(
                    timestamp: index == 101 ? "1500" : "timestamp-\(index)",
                    latitude: 50 + Double(index) / 1_000
                ),
                enableHistory: index.isMultiple(of: 2),
                retentionTime: 90 + index
            )
            LocationUpdateDeliveryCoordinator.recordFlushedLocationUpdateDiagnostics(
                item: item,
                trigger: index == 101 ? "manual" : "timer",
                flushedAt: flushedAt.addingTimeInterval(TimeInterval(index)),
                diagnosticsLog: diagnosticsLog
            )
        }

        #expect(diagnosticsLog.coalescedCounts.count == 1)
        #expect(diagnosticsLog.coalescedCounts.first?.count == 101)
        #expect(diagnosticsLog.entries.map(\.event) == ["locationUpload", "locationUpload"])
        #expect(diagnosticsLog.persistenceWriteCount == 0)
        #expect(diagnosticsLog.hasPendingPersistence)

        let firstFlushedContext = try #require(diagnosticsLog.entries.first?.context)
        #expect(firstFlushedContext["measurementTimestampEpochSeconds"] == nil)
        #expect(firstFlushedContext["measurementToAckAgeSeconds"] == nil)
        #expect(firstFlushedContext["enqueueToAckAgeSeconds"] == .double(1_000))

        let lastContext = try #require(diagnosticsLog.coalescedCounts.first?.lastContext)
        #expect(lastContext["trigger"] == .string("manual"))
        #expect(lastContext["locationTimestamp"] == .string("1500"))
        #expect(lastContext["measurementTimestampEpochSeconds"] == .double(1_500))
        #expect(lastContext["enqueueToAckAgeSeconds"] == .double(1_000))
        #expect(lastContext["measurementToAckAgeSeconds"] == .double(601))
        #expect(lastContext["attemptCount"] == .integer(101))
        #expect(lastContext["retentionTime"] == .integer(191))
        #expect(lastContext["serverURL"] == .string("https://example.org"))

        let exportData = try diagnosticsLog.exportData(appVersion: "9.9", build: "42")
        #expect(diagnosticsLog.persistenceWriteCount == 1)
        let exportObject = try #require(JSONSerialization.jsonObject(with: exportData) as? [String: Any])
        let coalescedCounts = try #require(exportObject["coalescedCounts"] as? [[String: Any]])
        #expect(coalescedCounts.first?["count"] as? Int == 101)
    }

    @Test("Manual full flush drains more than one batch")
    func manualFullFlushDrainsMoreThanOneBatch() async throws {
        let tempURL = temporaryOutboxURL()
        defer { try? FileManager.default.removeItem(at: tempURL.deletingLastPathComponent()) }

        let store = LocationUpdateOutboxStore(fileURL: tempURL, maxItems: 20, ttl: 3600)
        await store.enqueue(serverURL: URL(string: "https://example.org")!, payload: payload(timestamp: "1"), enableHistory: true, retentionTime: 60)
        await store.enqueue(serverURL: URL(string: "https://example.org")!, payload: payload(timestamp: "2"), enableHistory: true, retentionTime: 60)
        await store.enqueue(serverURL: URL(string: "https://example.org")!, payload: payload(timestamp: "3"), enableHistory: true, retentionTime: 60)

        let sender = MockUpdateSender(outcomes: [
            .success(true),
            .success(true),
            .success(true)
        ])

        let coordinator = LocationUpdateDeliveryCoordinator(
            outboxStore: store,
            flushBatchSize: 2,
            flushInterval: 60,
            updateSender: { url, payload, enableHistory, retentionTime in
                try await sender.send(url: url, payload: payload, enableHistory: enableHistory, retentionTime: retentionTime)
            },
            visitorProcessor: Self.noOpVisitorProcessor
        )

        await coordinator.flushOutboxCompletelyNow()

        #expect(await store.count() == 0)
        #expect(await sender.sentTimestamps == ["1", "2", "3"])
    }

    @Test("Flush stops on transient head error and keeps queue order")
    func flushStopsOnTransientHeadError() async throws {
        let tempURL = temporaryOutboxURL()
        defer { try? FileManager.default.removeItem(at: tempURL.deletingLastPathComponent()) }

        let store = LocationUpdateOutboxStore(fileURL: tempURL, maxItems: 20, ttl: 3600)
        await store.enqueue(serverURL: URL(string: "https://example.org")!, payload: payload(timestamp: "head"), enableHistory: true, retentionTime: 60)
        await store.enqueue(serverURL: URL(string: "https://example.org")!, payload: payload(timestamp: "tail"), enableHistory: true, retentionTime: 60)

        let sender = MockUpdateSender(outcomes: [
            .failure(MiataruAPIClient.APIError.requestFailed(URLError(.networkConnectionLost)))
        ])

        let coordinator = LocationUpdateDeliveryCoordinator(
            outboxStore: store,
            flushBatchSize: 25,
            flushInterval: 60,
            updateSender: { url, payload, enableHistory, retentionTime in
                try await sender.send(url: url, payload: payload, enableHistory: enableHistory, retentionTime: retentionTime)
            },
            visitorProcessor: Self.noOpVisitorProcessor
        )

        await coordinator.flushOutboxNow()

        let snapshot = await store.itemsSnapshot()
        #expect(snapshot.count == 2)
        #expect(snapshot[0].payload.Timestamp == "head")
        #expect(snapshot[0].attemptCount == 1)
        #expect(snapshot[1].payload.Timestamp == "tail")
        #expect(snapshot[1].attemptCount == 0)
        #expect(await sender.callCount == 1)
    }

    @Test("Flush retains failed head regardless of retry classification")
    func flushRetainsFailedHeadRegardlessOfRetryClassification() async throws {
        let tempURL = temporaryOutboxURL()
        defer { try? FileManager.default.removeItem(at: tempURL.deletingLastPathComponent()) }

        let store = LocationUpdateOutboxStore(fileURL: tempURL, maxItems: 20, ttl: 3600)
        await store.enqueue(serverURL: URL(string: "https://example.org")!, payload: payload(timestamp: "first"), enableHistory: true, retentionTime: 60)
        await store.enqueue(serverURL: URL(string: "https://example.org")!, payload: payload(timestamp: "second"), enableHistory: true, retentionTime: 60)

        let sender = MockUpdateSender(outcomes: [
            .failure(MiataruAPIClient.APIError.serverError(statusCode: 403, message: "forbidden")),
            .success(true)
        ])

        let coordinator = LocationUpdateDeliveryCoordinator(
            outboxStore: store,
            flushBatchSize: 25,
            flushInterval: 60,
            updateSender: { url, payload, enableHistory, retentionTime in
                try await sender.send(url: url, payload: payload, enableHistory: enableHistory, retentionTime: retentionTime)
            },
            visitorProcessor: Self.noOpVisitorProcessor
        )

        await coordinator.flushOutboxNow()

        let snapshot = await store.itemsSnapshot()
        #expect(snapshot.map(\.payload.Timestamp) == ["first", "second"])
        #expect(snapshot[0].attemptCount == 1)
        #expect(snapshot[1].attemptCount == 0)
        #expect(await sender.callCount == 1)
    }

    @Test("Submit queues update for non-retryable error")
    func submitQueuesOnNonRetryableError() async throws {
        let tempURL = temporaryOutboxURL()
        defer { try? FileManager.default.removeItem(at: tempURL.deletingLastPathComponent()) }

        let store = LocationUpdateOutboxStore(fileURL: tempURL, maxItems: 20, ttl: 3600)
        let sender = MockUpdateSender(outcomes: [
            .failure(MiataruAPIClient.APIError.serverError(statusCode: 401, message: "unauthorized"))
        ])

        let coordinator = LocationUpdateDeliveryCoordinator(
            outboxStore: store,
            flushBatchSize: 25,
            flushInterval: 60,
            updateSender: { url, payload, enableHistory, retentionTime in
                try await sender.send(url: url, payload: payload, enableHistory: enableHistory, retentionTime: retentionTime)
            },
            visitorProcessor: Self.noOpVisitorProcessor
        )

        let result = await coordinator.submit(
            serverURL: URL(string: "https://example.org")!,
            payload: payload(timestamp: "1"),
            enableHistory: true,
            retentionTime: 60
        )

        if case .failed = result {
        } else {
            Issue.record("Expected non-retryable error to report failure while queueing the update")
        }

        #expect(await store.count() == 1)
        #expect(await sender.callCount == 1)
    }

    @Test("Submit queues clear auth invalid response")
    func submitQueuesClearAuthInvalidResponse() async throws {
        let tempURL = temporaryOutboxURL()
        defer { try? FileManager.default.removeItem(at: tempURL.deletingLastPathComponent()) }

        let store = LocationUpdateOutboxStore(fileURL: tempURL, maxItems: 20, ttl: 3600)
        let sender = MockUpdateSender(outcomes: [
            .failure(MiataruAPIClient.APIError.invalidResponse(Self.httpResponse(statusCode: 401)))
        ])

        let coordinator = LocationUpdateDeliveryCoordinator(
            outboxStore: store,
            flushBatchSize: 25,
            flushInterval: 60,
            updateSender: { url, payload, enableHistory, retentionTime in
                try await sender.send(url: url, payload: payload, enableHistory: enableHistory, retentionTime: retentionTime)
            },
            visitorProcessor: Self.noOpVisitorProcessor
        )

        let result = await coordinator.submit(
            serverURL: URL(string: "https://example.org")!,
            payload: payload(timestamp: "auth-failed"),
            enableHistory: true,
            retentionTime: 60
        )

        if case .failed = result {
        } else {
            Issue.record("Expected clear auth invalid response to report failure while queueing the update")
        }

        #expect(await store.count() == 1)
        #expect(await sender.callCount == 1)
    }

    @Test("Pending outbox can be sent to changed server URL")
    func pendingOutboxCanBeSentToChangedServerURL() async throws {
        let tempURL = temporaryOutboxURL()
        defer { try? FileManager.default.removeItem(at: tempURL.deletingLastPathComponent()) }

        let oldServerURL = URL(string: "https://old.example.org")!
        let olderServerURL = URL(string: "https://older.example.org")!
        let newServerURL = URL(string: "https://new.example.org")!
        let store = LocationUpdateOutboxStore(fileURL: tempURL, maxItems: 20, ttl: 3600)
        await store.enqueue(serverURL: oldServerURL, payload: payload(timestamp: "queued-1"), enableHistory: true, retentionTime: 60)
        await store.enqueue(serverURL: olderServerURL, payload: payload(timestamp: "queued-2"), enableHistory: true, retentionTime: 60)

        let sender = MockUpdateSender(outcomes: [
            .success(true),
            .success(true)
        ])

        let coordinator = LocationUpdateDeliveryCoordinator(
            outboxStore: store,
            flushBatchSize: 25,
            flushInterval: 60,
            updateSender: { url, payload, enableHistory, retentionTime in
                try await sender.send(url: url, payload: payload, enableHistory: enableHistory, retentionTime: retentionTime)
            },
            visitorProcessor: Self.noOpVisitorProcessor
        )

        await coordinator.sendPendingOutbox(to: newServerURL)

        #expect(await store.count() == 0)
        #expect(await sender.sentURLs == [newServerURL.absoluteString, newServerURL.absoluteString])
        #expect(await sender.sentTimestamps == ["queued-1", "queued-2"])
    }

    @Test("Server URL retarget keeps in-flight old URL item queued for new URL")
    func serverURLRetargetKeepsInFlightOldURLItemQueuedForNewURL() async throws {
        let tempURL = temporaryOutboxURL()
        defer { try? FileManager.default.removeItem(at: tempURL.deletingLastPathComponent()) }

        let oldServerURL = URL(string: "https://old.example.org")!
        let newServerURL = URL(string: "https://new.example.org")!
        let store = LocationUpdateOutboxStore(fileURL: tempURL, maxItems: 20, ttl: 3600)
        await store.enqueue(serverURL: oldServerURL, payload: payload(timestamp: "queued"), enableHistory: true, retentionTime: 60)

        let sender = BlockingFirstUpdateSender()
        let coordinator = LocationUpdateDeliveryCoordinator(
            outboxStore: store,
            flushBatchSize: 25,
            flushInterval: 60,
            deferredFlushDelay: 0.05,
            updateSender: { url, payload, enableHistory, retentionTime in
                try await sender.send(url: url, payload: payload, enableHistory: enableHistory, retentionTime: retentionTime)
            },
            visitorProcessor: Self.noOpVisitorProcessor
        )

        let flushTask = Task {
            await coordinator.flushOutboxNow()
        }
        await sender.waitForFirstCall()

        let retargetTask = Task {
            await coordinator.sendPendingOutbox(to: newServerURL)
        }
        try await Task.sleep(nanoseconds: 50_000_000)
        await sender.releaseFirstCall()
        await flushTask.value
        await retargetTask.value
        try await Task.sleep(nanoseconds: 200_000_000)

        #expect(await store.count() == 0)
        #expect(await sender.sentURLs == [oldServerURL.absoluteString, newServerURL.absoluteString])
        #expect(await sender.sentTimestamps == ["queued", "queued"])
    }

    @Test("Server URL retarget replays in-flight direct send to new URL")
    func serverURLRetargetReplaysInFlightDirectSendToNewURL() async throws {
        let tempURL = temporaryOutboxURL()
        defer { try? FileManager.default.removeItem(at: tempURL.deletingLastPathComponent()) }

        let oldServerURL = URL(string: "https://old.example.org")!
        let newServerURL = URL(string: "https://new.example.org")!
        let store = LocationUpdateOutboxStore(fileURL: tempURL, maxItems: 20, ttl: 3600)
        let sender = BlockingFirstUpdateSender()
        let coordinator = LocationUpdateDeliveryCoordinator(
            outboxStore: store,
            flushBatchSize: 25,
            flushInterval: 60,
            deferredFlushDelay: 0.05,
            updateSender: { url, payload, enableHistory, retentionTime in
                try await sender.send(url: url, payload: payload, enableHistory: enableHistory, retentionTime: retentionTime)
            },
            visitorProcessor: Self.noOpVisitorProcessor
        )

        let submitTask = Task {
            await coordinator.submit(
                serverURL: oldServerURL,
                payload: payload(timestamp: "direct"),
                enableHistory: true,
                retentionTime: 60
            )
        }
        await sender.waitForFirstCall()

        await coordinator.sendPendingOutbox(to: newServerURL)
        try await Task.sleep(nanoseconds: 50_000_000)
        #expect(await sender.sentURLs == [oldServerURL.absoluteString])

        await sender.releaseFirstCall()
        if case .sent = await submitTask.value {
        } else {
            Issue.record("Expected original direct send to report sent")
        }
        try await Task.sleep(nanoseconds: 200_000_000)

        #expect(await store.count() == 0)
        #expect(await sender.sentURLs == [oldServerURL.absoluteString, newServerURL.absoluteString])
        #expect(await sender.sentTimestamps == ["direct", "direct"])
        await coordinator.stopPeriodicFlushTaskForTesting()
    }

    @Test("Pending outbox can be discarded after server URL change")
    func pendingOutboxCanBeDiscardedAfterServerURLChange() async throws {
        let tempURL = temporaryOutboxURL()
        defer { try? FileManager.default.removeItem(at: tempURL.deletingLastPathComponent()) }

        let store = LocationUpdateOutboxStore(fileURL: tempURL, maxItems: 20, ttl: 3600)
        await store.enqueue(serverURL: URL(string: "https://old.example.org")!, payload: payload(timestamp: "queued"), enableHistory: true, retentionTime: 60)

        let sender = MockUpdateSender(outcomes: [
            .success(true)
        ])

        let coordinator = LocationUpdateDeliveryCoordinator(
            outboxStore: store,
            flushBatchSize: 25,
            flushInterval: 60,
            updateSender: { url, payload, enableHistory, retentionTime in
                try await sender.send(url: url, payload: payload, enableHistory: enableHistory, retentionTime: retentionTime)
            },
            visitorProcessor: Self.noOpVisitorProcessor
        )

        await coordinator.discardPendingOutbox()

        #expect(await store.count() == 0)
        #expect(await sender.callCount == 0)
    }

    @Test("Callback batch is durable and chronological before its first network response")
    func callbackBatchIsDurableBeforeFirstNetworkResponse() async throws {
        let tempURL = temporaryOutboxURL()
        defer { try? FileManager.default.removeItem(at: tempURL.deletingLastPathComponent()) }

        let store = LocationUpdateOutboxStore(fileURL: tempURL, maxItems: 20, ttl: 3600)
        let sender = BlockingFirstUpdateSender()
        let coordinator = LocationUpdateDeliveryCoordinator(
            outboxStore: store,
            updateSender: { url, payload, enableHistory, retentionTime in
                try await sender.send(url: url, payload: payload, enableHistory: enableHistory, retentionTime: retentionTime)
            },
            visitorProcessor: Self.noOpVisitorProcessor
        )
        let sendTask = Task {
            await coordinator.submitBatch(
                serverURL: URL(string: "https://example.org")!,
                payloads: [payload(timestamp: "1"), payload(timestamp: "2"), payload(timestamp: "3")],
                enableHistory: true,
                retentionTime: 60,
                flushPendingDuringSubmission: true
            )
        }
        await sender.waitForFirstCall()

        let relaunchedStore = LocationUpdateOutboxStore(fileURL: tempURL, maxItems: 20, ttl: 3600)
        #expect(await relaunchedStore.itemsSnapshot().map(\.payload.Timestamp) == ["1", "2", "3"])
        await sender.releaseFirstCall()
        let results = await sendTask.value
        #expect(results.count == 3)
        for result in results {
            if case .sent = result {
            } else {
                Issue.record("Every acknowledged callback sample should report sent")
            }
        }
        #expect(await sender.sentTimestamps == ["1", "2", "3"])
        #expect(await store.count() == 0)
    }

    @Test("Failed callback batch survives relaunch with its newest point last")
    func failedCallbackBatchReplaysInOrderAfterRelaunch() async throws {
        let tempURL = temporaryOutboxURL()
        defer { try? FileManager.default.removeItem(at: tempURL.deletingLastPathComponent()) }

        let store = LocationUpdateOutboxStore(fileURL: tempURL, maxItems: 20, ttl: 3600)
        let failingSender = MockUpdateSender(outcomes: [
            .failure(MiataruAPIClient.APIError.requestFailed(URLError(.timedOut)))
        ])
        let coordinator = LocationUpdateDeliveryCoordinator(
            outboxStore: store,
            updateSender: { url, payload, enableHistory, retentionTime in
                try await failingSender.send(url: url, payload: payload, enableHistory: enableHistory, retentionTime: retentionTime)
            },
            visitorProcessor: Self.noOpVisitorProcessor
        )
        let results = await coordinator.submitBatch(
            serverURL: URL(string: "https://example.org")!,
            payloads: [payload(timestamp: "1"), payload(timestamp: "2"), payload(timestamp: "3")],
            enableHistory: true,
            retentionTime: 60,
            flushPendingDuringSubmission: true
        )
        #expect(results.count == 3)
        for result in results {
            if case .queued = result {
            } else {
                Issue.record("Every sample should remain queued after a retryable head failure")
            }
        }
        #expect(await store.itemsSnapshot().map(\.payload.Timestamp) == ["1", "2", "3"])

        let relaunchedStore = LocationUpdateOutboxStore(fileURL: tempURL, maxItems: 20, ttl: 3600)
        let recoverySender = MockUpdateSender(outcomes: [])
        let relaunchedCoordinator = LocationUpdateDeliveryCoordinator(
            outboxStore: relaunchedStore,
            updateSender: { url, payload, enableHistory, retentionTime in
                try await recoverySender.send(url: url, payload: payload, enableHistory: enableHistory, retentionTime: retentionTime)
            },
            visitorProcessor: Self.noOpVisitorProcessor
        )
        await relaunchedCoordinator.start()
        #expect(await recoverySender.sentTimestamps == ["1", "2", "3"])
        #expect(await relaunchedStore.count() == 0)
        await relaunchedCoordinator.stopPeriodicFlushTaskForTesting()
    }

    @Test("Callback batch queues behind an in-flight upload without waiting for it")
    func callbackBatchQueuesBehindInFlightUpload() async throws {
        let tempURL = temporaryOutboxURL()
        defer { try? FileManager.default.removeItem(at: tempURL.deletingLastPathComponent()) }

        let store = LocationUpdateOutboxStore(fileURL: tempURL, maxItems: 20, ttl: 3600)
        let sender = BlockingFirstUpdateSender()
        let coordinator = LocationUpdateDeliveryCoordinator(
            outboxStore: store,
            deferredFlushDelay: 0.05,
            updateSender: { url, payload, enableHistory, retentionTime in
                try await sender.send(url: url, payload: payload, enableHistory: enableHistory, retentionTime: retentionTime)
            },
            visitorProcessor: Self.noOpVisitorProcessor
        )
        let firstTask = Task {
            await coordinator.submit(
                serverURL: URL(string: "https://example.org")!,
                payload: payload(timestamp: "1"),
                enableHistory: true,
                retentionTime: 60
            )
        }
        await sender.waitForFirstCall()

        let results = await coordinator.submitBatch(
            serverURL: URL(string: "https://example.org")!,
            payloads: [payload(timestamp: "2"), payload(timestamp: "3")],
            enableHistory: true,
            retentionTime: 60,
            flushPendingDuringSubmission: true
        )
        #expect(results.count == 2)
        for result in results {
            if case .queued = result {
            } else {
                Issue.record("A blocked older upload should not block batch persistence")
            }
        }
        let relaunchedStore = LocationUpdateOutboxStore(fileURL: tempURL, maxItems: 20, ttl: 3600)
        #expect(await relaunchedStore.itemsSnapshot().map(\.payload.Timestamp) == ["1", "2", "3"])

        await sender.releaseFirstCall()
        _ = await firstTask.value
        await coordinator.stopPeriodicFlushTaskForTesting()
    }

    @Test("Background callback batch drains an older outbox before returning")
    @MainActor
    func backgroundCallbackBatchDrainsOlderOutbox() async throws {
        let tempURL = temporaryOutboxURL()
        defer { try? FileManager.default.removeItem(at: tempURL.deletingLastPathComponent()) }

        let serverURL = URL(string: "https://example.org")!
        let store = LocationUpdateOutboxStore(fileURL: tempURL, maxItems: 20, ttl: 3600)
        await store.enqueue(serverURL: serverURL, payload: payload(timestamp: "old"), enableHistory: true, retentionTime: 60)
        let sender = MockUpdateSender(outcomes: [])
        let coordinator = LocationUpdateDeliveryCoordinator(
            outboxStore: store,
            deferredFlushDelay: 60,
            updateSender: { url, payload, enableHistory, retentionTime in
                try await sender.send(url: url, payload: payload, enableHistory: enableHistory, retentionTime: retentionTime)
            },
            visitorProcessor: Self.noOpVisitorProcessor
        )
        let service = LocationUpdateUploadService(coordinator: coordinator)
        let locations = [2_000.0, 2_001.0].map { timestamp in
            CLLocation(
                coordinate: CLLocationCoordinate2D(latitude: 50, longitude: 8),
                altitude: 0,
                horizontalAccuracy: 15,
                verticalAccuracy: 15,
                timestamp: Date(timeIntervalSince1970: timestamp)
            )
        }
        let results = await service.submitBatch(
            locations: locations,
            serverURL: serverURL,
            deviceID: "TEST_DEVICE",
            deviceKey: "KEY",
            enableHistory: true,
            retentionTime: 60,
            deliveryDelay: nil,
            visitorCheckMinimumInterval: nil,
            processKnownVisitorAlerts: false,
            applicationState: .background,
            batteryLevel: 0.8
        )
        #expect(results.count == 2)
        for result in results {
            if case .delivery(.sent) = result {
            } else {
                Issue.record("The background callback should deliver each acknowledged location")
            }
        }
        #expect(await sender.sentTimestamps == ["old", "2000", "2001"])
        #expect(await store.count() == 0)
    }

    @Test("Outbox sends bounded FIFO packets and retains them until acknowledged")
    func drainsOutboxInAcknowledgedPackets() async throws {
        let fileURL = temporaryOutboxURL()
        defer { try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent()) }

        let store = LocationUpdateOutboxStore(fileURL: fileURL, maxItems: 40, ttl: nil)
        let serverURL = try #require(URL(string: "https://example.org"))
        let timestamps = (1...15).map(String.init)
        for (index, timestamp) in timestamps.enumerated() {
            let inserted = await store.enqueue(
                serverURL: serverURL,
                payload: payload(timestamp: timestamp),
                enableHistory: true,
                retentionTime: index < 12 ? 60 : 120
            )
            try #require(inserted)
        }

        let sender = RecordingPacketSender()
        let coordinator = LocationUpdateDeliveryCoordinator(
            outboxStore: store,
            updateSender: { _, payload, _, _ in await sender.send([payload]) },
            bulkUpdateSender: { _, payloads, _, _ in await sender.send(payloads) },
            visitorProcessor: Self.noOpVisitorProcessor,
            flushObserver: { _, _, _ in }
        )

        await coordinator.flushOutboxCompletelyNow()
        #expect(await sender.packets == [Array(timestamps.prefix(10))])
        let retainedTimestamps = await store.itemsSnapshot().map { $0.payload.Timestamp }
        #expect(retainedTimestamps == timestamps)

        await coordinator.flushOutboxCompletelyNow()
        #expect(await sender.packets == [
            Array(timestamps.prefix(10)),
            Array(timestamps.prefix(10)),
            Array(timestamps[10..<12]),
            Array(timestamps.suffix(3))
        ])
        #expect(await store.isEmpty())
    }

    private func payload(
        timestamp: String,
        latitude: Double = 50.0,
        longitude: Double = 8.0
    ) -> UpdateLocationPayload {
        UpdateLocationPayload(
            Device: "TEST_DEVICE",
            DeviceKey: "KEY",
            Timestamp: timestamp,
            Longitude: longitude,
            Latitude: latitude,
            HorizontalAccuracy: 15.0,
            Speed: nil,
            BatteryLevel: nil,
            Altitude: nil
        )
    }

    private func temporaryOutboxURL() -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        return directory.appendingPathComponent("locationUpdateOutbox.json")
    }

    private static func httpResponse(statusCode: Int) -> HTTPURLResponse {
        HTTPURLResponse(
            url: URL(string: "https://example.org")!,
            statusCode: statusCode,
            httpVersion: nil,
            headerFields: nil
        )!
    }

    private static let noOpVisitorProcessor: LocationUpdateDeliveryCoordinator.VisitorProcessor = { _, _, _ in }
}

private actor MockUpdateSender {
    enum Outcome {
        case success(Bool)
        case failure(Error)
    }

    private(set) var callCount: Int = 0
    private(set) var sentTimestamps: [String] = []
    private(set) var sentURLs: [String] = []
    private(set) var sentHistorySettings: [Bool] = []
    private var outcomes: [Outcome]

    init(outcomes: [Outcome]) {
        self.outcomes = outcomes
    }

    func send(
        url: URL,
        payload: UpdateLocationPayload,
        enableHistory: Bool,
        retentionTime: Int
    ) async throws -> Bool {
        _ = retentionTime

        callCount += 1
        sentTimestamps.append(payload.Timestamp)
        sentURLs.append(url.absoluteString)
        sentHistorySettings.append(enableHistory)
        guard !outcomes.isEmpty else {
            return true
        }

        let outcome = outcomes.removeFirst()
        switch outcome {
        case .success(let success):
            return success
        case .failure(let error):
            throw error
        }
    }
}

private actor RecordingVisitorProcessor {
    struct Record: Sendable {
        let urlString: String
        let minimumInterval: TimeInterval?
        let processKnownVisitorAlerts: Bool
    }

    private var records: [Record] = []

    func record(url: URL, minimumInterval: TimeInterval?, processKnownVisitorAlerts: Bool) {
        records.append(Record(
            urlString: url.absoluteString,
            minimumInterval: minimumInterval,
            processKnownVisitorAlerts: processKnownVisitorAlerts
        ))
    }

    func recordsSnapshot() -> [Record] {
        records
    }
}

private actor RecordingFlushObserver {
    struct Record: Sendable {
        let timestamp: String
        let trigger: String
        let flushedAt: Date
        let enableHistory: Bool
        let retentionTime: Int
    }

    private var records: [Record] = []

    func record(item: LocationUpdateOutboxItem, trigger: String, flushedAt: Date) {
        records.append(Record(
            timestamp: item.payload.Timestamp,
            trigger: trigger,
            flushedAt: flushedAt,
            enableHistory: item.enableHistory,
            retentionTime: item.retentionTime
        ))
    }

    func recordsSnapshot() -> [Record] {
        records
    }
}

private actor FlushEligibilityGate {
    private var allowed: Bool

    init(allowed: Bool) {
        self.allowed = allowed
    }

    func isAllowed() -> Bool {
        allowed
    }

    func setAllowed(_ allowed: Bool) {
        self.allowed = allowed
    }
}

private actor BlockingFirstFlushObserver {
    private var didStart = false
    private var isReleased = false
    private var firstCallContinuation: CheckedContinuation<Void, Never>?
    private var firstCallWaiters: [CheckedContinuation<Void, Never>] = []

    func observe(item: LocationUpdateOutboxItem, trigger: String, flushedAt: Date) async {
        _ = item
        _ = trigger
        _ = flushedAt
        guard !didStart else { return }
        didStart = true
        firstCallWaiters.forEach { $0.resume() }
        firstCallWaiters.removeAll()
        guard !isReleased else { return }
        await withCheckedContinuation { continuation in
            firstCallContinuation = continuation
        }
    }

    func waitForFirstCall() async {
        guard !didStart else { return }
        await withCheckedContinuation { continuation in
            firstCallWaiters.append(continuation)
        }
    }

    func releaseFirstCall() {
        isReleased = true
        firstCallContinuation?.resume()
        firstCallContinuation = nil
    }
}

private actor BlockingFirstUpdateSender {
    enum FirstOutcome {
        case success(Bool)
        case failure(Error)
    }

    private(set) var sentTimestamps: [String] = []
    private(set) var sentURLs: [String] = []
    private let firstOutcome: FirstOutcome
    private var firstCallContinuation: CheckedContinuation<Void, Never>?
    private var firstCallWaiters: [CheckedContinuation<Void, Never>] = []

    init(firstOutcome: FirstOutcome = .success(true)) {
        self.firstOutcome = firstOutcome
    }

    func send(
        url: URL,
        payload: UpdateLocationPayload,
        enableHistory: Bool,
        retentionTime: Int
    ) async throws -> Bool {
        _ = enableHistory
        _ = retentionTime

        sentTimestamps.append(payload.Timestamp)
        sentURLs.append(url.absoluteString)

        if sentURLs.count == 1 {
            firstCallWaiters.forEach { $0.resume() }
            firstCallWaiters.removeAll()
            await withCheckedContinuation { continuation in
                firstCallContinuation = continuation
            }

            switch firstOutcome {
            case .success(let success):
                return success
            case .failure(let error):
                throw error
            }
        }

        return true
    }

    func waitForFirstCall() async {
        guard sentURLs.isEmpty else { return }
        await withCheckedContinuation { continuation in
            firstCallWaiters.append(continuation)
        }
    }

    func releaseFirstCall() {
        firstCallContinuation?.resume()
        firstCallContinuation = nil
    }
}

private actor RecordingPacketSender {
    private(set) var packets: [[String]] = []

    func send(_ payloads: [UpdateLocationPayload]) -> Bool {
        packets.append(payloads.map { $0.Timestamp })
        return packets.count > 1
    }
}
