import Foundation
import CoreLocation
import Testing
import UIKit
@testable import miataru

@Suite("Location tracking policy tests")
struct LocationTrackingPolicyTests {
    @Test("Background location configuration preserves significant-change default")
    func backgroundLocationConfigurationPreservesSignificantChangeDefault() {
        let defaultConfiguration = LocationTrackingPolicy.backgroundUpdateConfiguration(
            frequentUpdatesEnabled: false,
            distanceFilterMeters: 25
        )
        #expect(defaultConfiguration.usesSignificantChangeMonitoring)
        #expect(defaultConfiguration.distanceFilter == kCLDistanceFilterNone)

        let hundredMeterConfiguration = LocationTrackingPolicy.backgroundUpdateConfiguration(
            frequentUpdatesEnabled: true,
            distanceFilterMeters: 100
        )
        #expect(!hundredMeterConfiguration.usesSignificantChangeMonitoring)
        #expect(hundredMeterConfiguration.distanceFilter == 100)
        #expect(hundredMeterConfiguration.desiredAccuracy == kCLLocationAccuracyHundredMeters)

        let frequentConfiguration = LocationTrackingPolicy.backgroundUpdateConfiguration(
            frequentUpdatesEnabled: true,
            distanceFilterMeters: 50
        )
        #expect(!frequentConfiguration.usesSignificantChangeMonitoring)
        #expect(frequentConfiguration.distanceFilter == 50)
        #expect(frequentConfiguration.desiredAccuracy == kCLLocationAccuracyNearestTenMeters)

        let normalizedConfiguration = LocationTrackingPolicy.backgroundUpdateConfiguration(
            frequentUpdatesEnabled: true,
            distanceFilterMeters: 10
        )
        #expect(!normalizedConfiguration.usesSignificantChangeMonitoring)
        #expect(normalizedConfiguration.distanceFilter == 10)
        #expect(normalizedConfiguration.desiredAccuracy == kCLLocationAccuracyNearestTenMeters)

        let fallbackConfiguration = LocationTrackingPolicy.backgroundUpdateConfiguration(
            frequentUpdatesEnabled: true,
            distanceFilterMeters: 3
        )
        #expect(fallbackConfiguration.distanceFilter == CLLocationDistance(SettingsDefaultValues.frequentBackgroundLocationDistanceFilter))
        #expect(SettingsDefaultValues.locationDiagnosticsLoggingEnabled == false)
        #expect(SettingsDefaultValues.registrations[SettingsKeys.locationDiagnosticsLoggingEnabled] as? Bool == false)
    }

    @Test("Frequent background accuracy recovery temporarily uses precise configuration for 100m mode")
    func frequentBackgroundAccuracyRecoveryUsesPreciseConfigurationForHundredMeterMode() {
        let recoveryConfiguration = LocationTrackingPolicy.backgroundUpdateConfiguration(
            frequentUpdatesEnabled: true,
            distanceFilterMeters: 100,
            accuracyRecoveryActive: true
        )
        #expect(!recoveryConfiguration.usesSignificantChangeMonitoring)
        #expect(recoveryConfiguration.distanceFilter == 10)
        #expect(recoveryConfiguration.desiredAccuracy == kCLLocationAccuracyNearestTenMeters)

        let nonTriggerConfiguration = LocationTrackingPolicy.backgroundUpdateConfiguration(
            frequentUpdatesEnabled: true,
            distanceFilterMeters: 50,
            accuracyRecoveryActive: true
        )
        #expect(nonTriggerConfiguration.distanceFilter == 50)
        #expect(nonTriggerConfiguration.desiredAccuracy == kCLLocationAccuracyNearestTenMeters)

        #expect(LocationTrackingPolicy.resolvedTrackingMode(
            isTracking: true,
            authorizationStatus: .authorizedAlways,
            applicationState: .background,
            frequentUpdatesEnabled: true,
            distanceFilterMeters: 100,
            hasNavigationLocationSession: false,
            accuracyRecoveryActive: true
        ) == .backgroundFrequent(distanceFilter: 10, desiredAccuracy: kCLLocationAccuracyNearestTenMeters))
    }

    @Test("Frequent background accuracy quality gates uploads and current location updates")
    func frequentBackgroundAccuracyQualityGatesUploadsAndCurrentLocationUpdates() {
        #expect(LocationTrackingPolicy.maximumAcceptedFrequentBackgroundAccuracy(distanceFilterMeters: 100) == 100)
        #expect(LocationTrackingPolicy.maximumAcceptedFrequentBackgroundAccuracy(distanceFilterMeters: 25) == 50)
        #expect(LocationTrackingPolicy.maximumAcceptedFrequentBackgroundAccuracy(distanceFilterMeters: 10) == 50)

        #expect(LocationTrackingPolicy.isFrequentBackgroundLocationAccuracyAcceptable(
            applicationState: .background,
            updateSourceIsFrequentBackground: true,
            horizontalAccuracy: 28.6,
            distanceFilterMeters: 100
        ))
        #expect(!LocationTrackingPolicy.isFrequentBackgroundLocationAccuracyAcceptable(
            applicationState: .background,
            updateSourceIsFrequentBackground: true,
            horizontalAccuracy: 69.4,
            distanceFilterMeters: 25
        ))
        #expect(!LocationTrackingPolicy.isFrequentBackgroundLocationAccuracyAcceptable(
            applicationState: .background,
            updateSourceIsFrequentBackground: true,
            horizontalAccuracy: 1_414,
            distanceFilterMeters: 100
        ))
        #expect(LocationTrackingPolicy.isFrequentBackgroundLocationAccuracyAcceptable(
            applicationState: .active,
            updateSourceIsFrequentBackground: true,
            horizontalAccuracy: 1_414,
            distanceFilterMeters: 100
        ))
        #expect(LocationTrackingPolicy.isFrequentBackgroundLocationAccuracyAcceptable(
            applicationState: .background,
            updateSourceIsFrequentBackground: false,
            horizontalAccuracy: 1_414,
            distanceFilterMeters: 100
        ))
        #expect(!LocationTrackingPolicy.isFrequentBackgroundLocationAccuracyAcceptable(
            applicationState: .background,
            updateSourceIsFrequentBackground: true,
            horizontalAccuracy: -1,
            distanceFilterMeters: 100
        ))
    }

    @Test("Smart frequent accuracy recovery starts stops and cools down")
    func smartFrequentAccuracyRecoveryStartsStopsAndCoolsDown() {
        let now = Date(timeIntervalSince1970: 10_000)
        let immediate = LocationTrackingPolicy.accuracyRecoveryEvaluation(
            applicationState: .background,
            manualFrequentEnabled: false,
            smartEnabled: true,
            smartRuntimeActive: true,
            distanceFilterMeters: 100,
            horizontalAccuracy: 1_414,
            currentPoorAccuracyStreak: 0,
            recoveryActive: false,
            recoveryStartedAt: nil,
            lastRecoveryEndedAt: nil,
            now: now
        )
        #expect(immediate.poorAccuracyStreak == 1)
        #expect(immediate.shouldStartRecovery)
        #expect(!immediate.shouldStopRecovery)

        let firstPoor = LocationTrackingPolicy.accuracyRecoveryEvaluation(
            applicationState: .background,
            manualFrequentEnabled: false,
            smartEnabled: true,
            smartRuntimeActive: true,
            distanceFilterMeters: 100,
            horizontalAccuracy: 301,
            currentPoorAccuracyStreak: 0,
            recoveryActive: false,
            recoveryStartedAt: nil,
            lastRecoveryEndedAt: nil,
            now: now
        )
        #expect(firstPoor.poorAccuracyStreak == 1)
        #expect(!firstPoor.shouldStartRecovery)

        let secondPoor = LocationTrackingPolicy.accuracyRecoveryEvaluation(
            applicationState: .background,
            manualFrequentEnabled: false,
            smartEnabled: true,
            smartRuntimeActive: true,
            distanceFilterMeters: 100,
            horizontalAccuracy: 301,
            currentPoorAccuracyStreak: firstPoor.poorAccuracyStreak,
            recoveryActive: false,
            recoveryStartedAt: nil,
            lastRecoveryEndedAt: nil,
            now: now.addingTimeInterval(1)
        )
        #expect(secondPoor.poorAccuracyStreak == 2)
        #expect(secondPoor.shouldStartRecovery)

        let manualMode = LocationTrackingPolicy.accuracyRecoveryEvaluation(
            applicationState: .background,
            manualFrequentEnabled: true,
            smartEnabled: true,
            smartRuntimeActive: true,
            distanceFilterMeters: 100,
            horizontalAccuracy: 1_414,
            currentPoorAccuracyStreak: 0,
            recoveryActive: false,
            recoveryStartedAt: nil,
            lastRecoveryEndedAt: nil,
            now: now
        )
        #expect(!manualMode.shouldStartRecovery)

        let cooldown = LocationTrackingPolicy.accuracyRecoveryEvaluation(
            applicationState: .background,
            manualFrequentEnabled: false,
            smartEnabled: true,
            smartRuntimeActive: true,
            distanceFilterMeters: 100,
            horizontalAccuracy: 1_414,
            currentPoorAccuracyStreak: 0,
            recoveryActive: false,
            recoveryStartedAt: nil,
            lastRecoveryEndedAt: now.addingTimeInterval(-60),
            now: now
        )
        #expect(!cooldown.shouldStartRecovery)

        let recovered = LocationTrackingPolicy.accuracyRecoveryEvaluation(
            applicationState: .background,
            manualFrequentEnabled: false,
            smartEnabled: true,
            smartRuntimeActive: true,
            distanceFilterMeters: 100,
            horizontalAccuracy: 80,
            currentPoorAccuracyStreak: 2,
            recoveryActive: true,
            recoveryStartedAt: now.addingTimeInterval(-30),
            lastRecoveryEndedAt: nil,
            now: now
        )
        #expect(recovered.poorAccuracyStreak == 0)
        #expect(recovered.shouldStopRecovery)

        let timedOut = LocationTrackingPolicy.accuracyRecoveryEvaluation(
            applicationState: .background,
            manualFrequentEnabled: false,
            smartEnabled: true,
            smartRuntimeActive: true,
            distanceFilterMeters: 100,
            horizontalAccuracy: 800,
            currentPoorAccuracyStreak: 2,
            recoveryActive: true,
            recoveryStartedAt: now.addingTimeInterval(-121),
            lastRecoveryEndedAt: nil,
            now: now
        )
        #expect(timedOut.shouldStopRecovery)
    }

    @Test("Navigation never overrides the existing background tracking policy")
    func navigationNeverOverridesExistingBackgroundTrackingPolicy() {
        #expect(LocationTrackingPolicy.resolvedTrackingMode(
            isTracking: false,
            authorizationStatus: .authorizedAlways,
            applicationState: .active,
            frequentUpdatesEnabled: true,
            distanceFilterMeters: 50,
            hasNavigationLocationSession: true
        ) == .stopped)

        #expect(LocationTrackingPolicy.resolvedTrackingMode(
            isTracking: true,
            authorizationStatus: .denied,
            applicationState: .active,
            frequentUpdatesEnabled: true,
            distanceFilterMeters: 50,
            hasNavigationLocationSession: true
        ) == .stopped)

        #expect(LocationTrackingPolicy.resolvedTrackingMode(
            isTracking: true,
            authorizationStatus: .authorizedAlways,
            applicationState: .active,
            frequentUpdatesEnabled: false,
            distanceFilterMeters: 100,
            hasNavigationLocationSession: false
        ) == .foregroundHighAccuracy)

        #expect(LocationTrackingPolicy.resolvedTrackingMode(
            isTracking: true,
            authorizationStatus: .authorizedAlways,
            applicationState: .active,
            frequentUpdatesEnabled: false,
            distanceFilterMeters: 100,
            hasNavigationLocationSession: true
        ) == .foregroundHighAccuracy)

        #expect(LocationTrackingPolicy.resolvedTrackingMode(
            isTracking: true,
            authorizationStatus: .authorizedAlways,
            applicationState: .background,
            frequentUpdatesEnabled: false,
            distanceFilterMeters: 25,
            hasNavigationLocationSession: true
        ) == .backgroundSignificantChange)

        #expect(LocationTrackingPolicy.resolvedTrackingMode(
            isTracking: true,
            authorizationStatus: .authorizedWhenInUse,
            applicationState: .background,
            frequentUpdatesEnabled: true,
            distanceFilterMeters: 50,
            hasNavigationLocationSession: false
        ) == .stopped)

        #expect(LocationTrackingPolicy.resolvedTrackingMode(
            isTracking: true,
            authorizationStatus: .authorizedWhenInUse,
            applicationState: .active,
            frequentUpdatesEnabled: true,
            distanceFilterMeters: 50,
            hasNavigationLocationSession: false
        ) == .foregroundHighAccuracy)

        #expect(LocationTrackingPolicy.resolvedTrackingMode(
            isTracking: true,
            authorizationStatus: .authorizedAlways,
            applicationState: .background,
            frequentUpdatesEnabled: true,
            distanceFilterMeters: 50,
            hasNavigationLocationSession: false
        ) == .backgroundFrequent(distanceFilter: 50, desiredAccuracy: kCLLocationAccuracyNearestTenMeters))

        let smartFrequentEnabled = LocationTrackingPolicy.effectiveFrequentBackgroundUpdatesEnabled(
            manualFrequentEnabled: false,
            smartEnabled: true,
            smartRuntimeActive: true
        )
        #expect(smartFrequentEnabled)
        #expect(LocationTrackingPolicy.resolvedTrackingMode(
            isTracking: true,
            authorizationStatus: .authorizedAlways,
            applicationState: .background,
            frequentUpdatesEnabled: smartFrequentEnabled,
            distanceFilterMeters: 10,
            hasNavigationLocationSession: true
        ) == .backgroundFrequent(distanceFilter: 10, desiredAccuracy: kCLLocationAccuracyNearestTenMeters))

        #expect(LocationTrackingPolicy.resolvedTrackingMode(
            isTracking: true,
            authorizationStatus: .authorizedAlways,
            applicationState: .background,
            frequentUpdatesEnabled: false,
            distanceFilterMeters: 50,
            hasNavigationLocationSession: false
        ) == .backgroundSignificantChange)

        #expect(!LocationTrackingPolicy.shouldShowBackgroundLocationIndicator(for: .backgroundSignificantChange))
    }

    @Test("Ending background navigation restores Significant-Change tracking")
    func endingBackgroundNavigationRestoresSignificantChangeTracking() {
        let modeAfterNavigationEnds = LocationTrackingPolicy.resolvedTrackingMode(
            isTracking: true,
            authorizationStatus: .authorizedAlways,
            applicationState: .background,
            frequentUpdatesEnabled: false,
            distanceFilterMeters: 50,
            hasNavigationLocationSession: false
        )

        #expect(modeAfterNavigationEnds == .backgroundSignificantChange)
        #expect(LocationTrackingPolicy.locationServiceCommandPlan(
            for: modeAfterNavigationEnds,
            shouldMaintainRecoveryAnchor: true
        ) == .init(
            primary: [.stopUpdatingLocation, .startMonitoringSignificantLocationChanges],
            secondary: [.stopUpdatingLocation, .stopMonitoringSignificantLocationChanges]
        ))
        #expect(!LocationTrackingPolicy.shouldShowBackgroundLocationIndicator(for: modeAfterNavigationEnds))
    }

    @Test("Server update pause keeps local tracking but downgrades frequent background mode")
    func trackingPauseDoesNotStopLocalTrackingDecisions() {
        #expect(LocationTrackingPolicy.trackingReconcileAction(
            trackAndReportLocation: true,
            deviceKeyAuthBlocked: false,
            authorizationStatus: .authorizedAlways,
            isTracking: true,
            trackingPaused: true
        ) == .applyTrackingMode)

        #expect(LocationTrackingPolicy.shouldRestoreTrackingAfterLaunch(
            trackAndReportLocation: true,
            deviceKeyAuthBlocked: false,
            trackingPaused: true
        ))

        #expect(LocationTrackingPolicy.shouldMaintainSignificantChangeRecoveryAnchor(
            trackAndReportLocation: true,
            authorizationStatus: .authorizedAlways,
            deviceKeyAuthBlocked: false,
            trackingPaused: true
        ))

        #expect(LocationTrackingPolicy.shouldMaintainLocationServiceSession(
            trackAndReportLocation: true,
            isTracking: true,
            authorizationStatus: .authorizedAlways,
            deviceKeyAuthBlocked: false,
            trackingPaused: true
        ))

        #expect(LocationTrackingPolicy.shouldMaintainFrequentBackgroundActivitySession(
            trackAndReportLocation: true,
            isTracking: true,
            frequentUpdatesEnabled: true,
            authorizationStatus: .authorizedAlways,
            deviceKeyAuthBlocked: false,
            trackingPaused: true
        ) == false)

        #expect(!LocationTrackingPolicy.shouldMaintainFrequentBackgroundActivitySession(
            trackAndReportLocation: true,
            isTracking: true,
            frequentUpdatesEnabled: false,
            authorizationStatus: .authorizedAlways,
            deviceKeyAuthBlocked: false,
            trackingPaused: true
        ))

        #expect(!LocationTrackingPolicy.shouldMaintainFrequentBackgroundActivitySession(
            trackAndReportLocation: false,
            isTracking: false,
            frequentUpdatesEnabled: false,
            authorizationStatus: .authorizedAlways,
            deviceKeyAuthBlocked: false,
            trackingPaused: false
        ))

        #expect(LocationTrackingPolicy.backgroundTrackingDisplayMode(
            applicationState: .background,
            smartEnabled: true,
            manualFrequentEnabled: true,
            smartRuntimeActive: true,
            trackingPaused: true
        ) == .significantChange)

        #expect(!LocationTrackingPolicy.effectiveFrequentBackgroundUpdatesEnabled(
            manualFrequentEnabled: true,
            smartEnabled: true,
            smartRuntimeActive: true,
            trackingPaused: true
        ))

        #expect(LocationTrackingPolicy.resolvedTrackingMode(
            isTracking: true,
            authorizationStatus: .authorizedAlways,
            applicationState: .background,
            frequentUpdatesEnabled: LocationTrackingPolicy.effectiveFrequentBackgroundUpdatesEnabled(
                manualFrequentEnabled: true,
                smartEnabled: true,
                smartRuntimeActive: true,
                trackingPaused: true
            ),
            distanceFilterMeters: 50,
            hasNavigationLocationSession: false
        ) == .backgroundSignificantChange)
    }

    @Test("Tracking policy resumes normal decisions when pause is not active")
    func trackingPolicyResumesNormalDecisionsWhenPauseIsNotActive() {
        #expect(LocationTrackingPolicy.trackingReconcileAction(
            trackAndReportLocation: true,
            deviceKeyAuthBlocked: false,
            authorizationStatus: .authorizedAlways,
            isTracking: false,
            trackingPaused: false
        ) == .startTracking)

        #expect(LocationTrackingPolicy.trackingReconcileAction(
            trackAndReportLocation: true,
            deviceKeyAuthBlocked: false,
            authorizationStatus: .authorizedAlways,
            isTracking: true,
            trackingPaused: false
        ) == .applyTrackingMode)

        #expect(LocationTrackingPolicy.shouldRestoreTrackingAfterLaunch(
            trackAndReportLocation: true,
            deviceKeyAuthBlocked: false,
            trackingPaused: false
        ))

        #expect(LocationTrackingPolicy.shouldMaintainFrequentBackgroundActivitySession(
            trackAndReportLocation: true,
            isTracking: true,
            frequentUpdatesEnabled: true,
            authorizationStatus: .authorizedAlways,
            deviceKeyAuthBlocked: false,
            trackingPaused: false
        ))
    }

    @Test("Location service command plan keeps primary recovery anchor separate from frequent updates")
    func locationServiceCommandPlanKeepsPrimaryRecoveryAnchorSeparateFromFrequentUpdates() {
        let frequentPlan = LocationTrackingPolicy.locationServiceCommandPlan(
            for: .backgroundFrequent(
                distanceFilter: 50,
                desiredAccuracy: kCLLocationAccuracyNearestTenMeters
            ),
            shouldMaintainRecoveryAnchor: true
        )
        #expect(frequentPlan.primary == [
            .stopUpdatingLocation,
            .startMonitoringSignificantLocationChanges
        ])
        #expect(frequentPlan.secondary == [
            .stopMonitoringSignificantLocationChanges,
            .startUpdatingLocation(
                allowsBackground: true,
                distanceFilter: 50,
                desiredAccuracy: kCLLocationAccuracyNearestTenMeters
            )
        ])

        let standardPlan = LocationTrackingPolicy.locationServiceCommandPlan(
            for: .backgroundSignificantChange,
            shouldMaintainRecoveryAnchor: true
        )
        #expect(standardPlan.primary == [
            .stopUpdatingLocation,
            .startMonitoringSignificantLocationChanges
        ])
        #expect(standardPlan.secondary == [
            .stopUpdatingLocation,
            .stopMonitoringSignificantLocationChanges
        ])

        let foregroundPlan = LocationTrackingPolicy.locationServiceCommandPlan(
            for: .foregroundHighAccuracy,
            shouldMaintainRecoveryAnchor: true
        )
        #expect(foregroundPlan.primary == [
            .startMonitoringSignificantLocationChanges,
            .startUpdatingLocation(
                allowsBackground: false,
                distanceFilter: kCLDistanceFilterNone,
                desiredAccuracy: kCLLocationAccuracyBestForNavigation
            )
        ])
        #expect(foregroundPlan.secondary == [
            .stopUpdatingLocation,
            .stopMonitoringSignificantLocationChanges
        ])

        let foregroundWhenInUsePlan = LocationTrackingPolicy.locationServiceCommandPlan(
            for: .foregroundHighAccuracy,
            shouldMaintainRecoveryAnchor: false
        )
        #expect(foregroundWhenInUsePlan.primary == [
            .stopMonitoringSignificantLocationChanges,
            .startUpdatingLocation(
                allowsBackground: false,
                distanceFilter: kCLDistanceFilterNone,
                desiredAccuracy: kCLLocationAccuracyBestForNavigation
            )
        ])
        #expect(foregroundWhenInUsePlan.secondary == [
            .stopUpdatingLocation,
            .stopMonitoringSignificantLocationChanges
        ])

        let stoppedPlan = LocationTrackingPolicy.locationServiceCommandPlan(
            for: .stopped,
            shouldMaintainRecoveryAnchor: false
        )
        #expect(stoppedPlan.primary == [
            .stopUpdatingLocation,
            .stopMonitoringSignificantLocationChanges
        ])
        #expect(stoppedPlan.secondary == [
            .stopUpdatingLocation,
            .stopMonitoringSignificantLocationChanges
        ])
    }

    @Test("Primary significant-change callback reasserts frequent background for effective frequent sessions")
    func primarySignificantChangeCallbackReassertsEffectiveFrequentSessions() {
        #expect(LocationTrackingPolicy.shouldReassertFrequentBackgroundUpdatesAfterPrimarySignificantChangeCallback(
            applicationState: .background,
            frequentUpdatesEnabled: true,
            didSwitchFrequentBackgroundMode: false,
            frequentBackgroundStandardUpdatesActiveInCurrentProcess: true,
            updateSourceIsPrimary: true
        ))

        #expect(LocationTrackingPolicy.shouldReassertFrequentBackgroundUpdatesAfterPrimarySignificantChangeCallback(
            applicationState: .background,
            frequentUpdatesEnabled: true,
            didSwitchFrequentBackgroundMode: false,
            frequentBackgroundStandardUpdatesActiveInCurrentProcess: false,
            updateSourceIsPrimary: true
        ))
        #expect(!LocationTrackingPolicy.shouldReassertFrequentBackgroundUpdatesAfterPrimarySignificantChangeCallback(
            applicationState: .active,
            frequentUpdatesEnabled: true,
            didSwitchFrequentBackgroundMode: false,
            frequentBackgroundStandardUpdatesActiveInCurrentProcess: true,
            updateSourceIsPrimary: true
        ))
        #expect(!LocationTrackingPolicy.shouldReassertFrequentBackgroundUpdatesAfterPrimarySignificantChangeCallback(
            applicationState: .background,
            frequentUpdatesEnabled: true,
            didSwitchFrequentBackgroundMode: true,
            frequentBackgroundStandardUpdatesActiveInCurrentProcess: true,
            updateSourceIsPrimary: true
        ))
        #expect(!LocationTrackingPolicy.shouldReassertFrequentBackgroundUpdatesAfterPrimarySignificantChangeCallback(
            applicationState: .background,
            frequentUpdatesEnabled: true,
            didSwitchFrequentBackgroundMode: false,
            frequentBackgroundStandardUpdatesActiveInCurrentProcess: true,
            updateSourceIsPrimary: false
        ))

        #expect(LocationTrackingPolicy.shouldCleanUpStaleFrequentBackgroundCallback(
            frequentUpdatesEnabled: false,
            didSwitchFrequentBackgroundMode: false,
            updateSourceIsFrequentBackground: true
        ))
        #expect(!LocationTrackingPolicy.shouldSuppressStaleFrequentBackgroundCallback(
            allowNextStaleCallback: true
        ))
        #expect(LocationTrackingPolicy.shouldSuppressStaleFrequentBackgroundCallback(
            allowNextStaleCallback: false
        ))
        #expect(LocationTrackingPolicy.shouldReassertStandardSignificantChangeAfterPrimaryCallback(
            applicationState: .background,
            frequentUpdatesEnabled: false,
            didSwitchFrequentBackgroundMode: false,
            shouldMaintainRecoveryAnchor: true,
            updateSourceIsPrimary: true
        ))
        #expect(!LocationTrackingPolicy.shouldReassertStandardSignificantChangeAfterPrimaryCallback(
            applicationState: .background,
            frequentUpdatesEnabled: true,
            didSwitchFrequentBackgroundMode: false,
            shouldMaintainRecoveryAnchor: true,
            updateSourceIsPrimary: true
        ))
        #expect(!LocationTrackingPolicy.shouldReassertStandardSignificantChangeAfterPrimaryCallback(
            applicationState: .active,
            frequentUpdatesEnabled: false,
            didSwitchFrequentBackgroundMode: false,
            shouldMaintainRecoveryAnchor: true,
            updateSourceIsPrimary: true
        ))
        #expect(!LocationTrackingPolicy.shouldReassertStandardSignificantChangeAfterPrimaryCallback(
            applicationState: .background,
            frequentUpdatesEnabled: false,
            didSwitchFrequentBackgroundMode: true,
            shouldMaintainRecoveryAnchor: true,
            updateSourceIsPrimary: true
        ))
        #expect(!LocationTrackingPolicy.shouldReassertStandardSignificantChangeAfterPrimaryCallback(
            applicationState: .background,
            frequentUpdatesEnabled: false,
            didSwitchFrequentBackgroundMode: false,
            shouldMaintainRecoveryAnchor: false,
            updateSourceIsPrimary: true
        ))
        #expect(!LocationTrackingPolicy.shouldReassertStandardSignificantChangeAfterPrimaryCallback(
            applicationState: .background,
            frequentUpdatesEnabled: false,
            didSwitchFrequentBackgroundMode: false,
            shouldMaintainRecoveryAnchor: true,
            updateSourceIsPrimary: false
        ))
        #expect(!LocationTrackingPolicy.shouldCleanUpStaleFrequentBackgroundCallback(
            frequentUpdatesEnabled: true,
            didSwitchFrequentBackgroundMode: false,
            updateSourceIsFrequentBackground: true
        ))
        #expect(!LocationTrackingPolicy.shouldCleanUpStaleFrequentBackgroundCallback(
            frequentUpdatesEnabled: false,
            didSwitchFrequentBackgroundMode: true,
            updateSourceIsFrequentBackground: true
        ))
        #expect(!LocationTrackingPolicy.shouldCleanUpStaleFrequentBackgroundCallback(
            frequentUpdatesEnabled: false,
            didSwitchFrequentBackgroundMode: false,
            updateSourceIsFrequentBackground: false
        ))
    }

    @Test("Background lifecycle context keeps frequent mode active even before UIKit reports background")
    func backgroundLifecycleContextKeepsFrequentModeActiveBeforeUIKitStateCatchesUp() {
        let pendingBackgroundState = LocationTrackingPolicy.effectiveApplicationState(
            currentState: .active,
            context: .current,
            backgroundLocationLaunchPendingForeground: true
        )
        #expect(pendingBackgroundState == .background)
        #expect(LocationTrackingPolicy.shouldEvaluateSmartFrequentRuntime(applicationState: pendingBackgroundState))
        #expect(LocationTrackingPolicy.resolvedTrackingMode(
            isTracking: true,
            authorizationStatus: .authorizedAlways,
            applicationState: pendingBackgroundState,
            frequentUpdatesEnabled: true,
            distanceFilterMeters: 50,
            hasNavigationLocationSession: false
        ) == .backgroundFrequent(distanceFilter: 50, desiredAccuracy: kCLLocationAccuracyNearestTenMeters))
        #expect(LocationTrackingPolicy.effectiveApplicationState(
            currentState: .active,
            context: .forceForeground,
            backgroundLocationLaunchPendingForeground: true
        ) == .active)
        let forcedBackgroundState = LocationTrackingPolicy.effectiveApplicationState(
            currentState: .active,
            context: .forceBackground
        )
        #expect(forcedBackgroundState == .background)
        #expect(LocationTrackingPolicy.resolvedTrackingMode(
            isTracking: true,
            authorizationStatus: .authorizedAlways,
            applicationState: forcedBackgroundState,
            frequentUpdatesEnabled: true,
            distanceFilterMeters: 50,
            hasNavigationLocationSession: false
        ) == .backgroundFrequent(distanceFilter: 50, desiredAccuracy: kCLLocationAccuracyNearestTenMeters))

        let forcedForegroundState = LocationTrackingPolicy.effectiveApplicationState(
            currentState: .background,
            context: .forceForeground
        )
        #expect(forcedForegroundState == .active)
        #expect(LocationTrackingPolicy.resolvedTrackingMode(
            isTracking: true,
            authorizationStatus: .authorizedAlways,
            applicationState: forcedForegroundState,
            frequentUpdatesEnabled: true,
            distanceFilterMeters: 50,
            hasNavigationLocationSession: false
        ) == .foregroundHighAccuracy)
    }

    @Test("Manual frequent mode overrides smart frequent runtime")
    func manualFrequentModeOverridesSmartFrequentRuntime() {
        #expect(LocationTrackingPolicy.effectiveFrequentBackgroundUpdatesEnabled(
            manualFrequentEnabled: true,
            smartEnabled: true,
            smartRuntimeActive: false,
            trackingPaused: false
        ))
        #expect(LocationTrackingPolicy.effectiveFrequentBackgroundUpdatesEnabled(
            manualFrequentEnabled: false,
            smartEnabled: true,
            smartRuntimeActive: true,
            trackingPaused: false
        ))
        #expect(!LocationTrackingPolicy.effectiveFrequentBackgroundUpdatesEnabled(
            manualFrequentEnabled: false,
            smartEnabled: true,
            smartRuntimeActive: false,
            trackingPaused: false
        ))
        #expect(!LocationTrackingPolicy.effectiveFrequentBackgroundUpdatesEnabled(
            manualFrequentEnabled: true,
            smartEnabled: true,
            smartRuntimeActive: true,
            trackingPaused: true
        ))

        #expect(LocationTrackingPolicy.shouldShowBackgroundLocationIndicator(
            for: .backgroundFrequent(
                distanceFilter: 100,
                desiredAccuracy: kCLLocationAccuracyHundredMeters
            )
        ))
        #expect(!LocationTrackingPolicy.shouldShowBackgroundLocationIndicator(for: .backgroundSignificantChange))
        #expect(!LocationTrackingPolicy.shouldShowBackgroundLocationIndicator(for: .foregroundHighAccuracy))
        #expect(!LocationTrackingPolicy.shouldShowBackgroundLocationIndicator(for: .stopped))

        #expect(LocationTrackingPolicy.locationUpdateCounterMode(
            applicationState: .background,
            manualFrequentEnabled: true,
            smartEnabled: true,
            smartRuntimeActive: true
        ) == .manualFrequent)
        #expect(LocationTrackingPolicy.locationUpdateCounterMode(
            applicationState: .background,
            manualFrequentEnabled: false,
            smartEnabled: true,
            smartRuntimeActive: true
        ) == .smartFrequent)
        #expect(LocationTrackingPolicy.locationUpdateCounterMode(
            applicationState: .background,
            manualFrequentEnabled: false,
            smartEnabled: true,
            smartRuntimeActive: false
        ) == .significantChange)
        #expect(LocationTrackingPolicy.locationUpdateCounterMode(
            applicationState: .active,
            manualFrequentEnabled: true,
            smartEnabled: true,
            smartRuntimeActive: true
        ) == .foregroundLive)
        #expect(LocationTrackingPolicy.locationUpdateCounterMode(
            applicationState: .background,
            manualFrequentEnabled: true,
            smartEnabled: true,
            smartRuntimeActive: true,
            trackingPaused: true
        ) == .significantChange)

        let manualEffective = LocationTrackingPolicy.effectiveFrequentBackgroundUpdatesEnabled(
            manualFrequentEnabled: true,
            smartEnabled: true,
            smartRuntimeActive: false
        )
        let smartEffective = LocationTrackingPolicy.effectiveFrequentBackgroundUpdatesEnabled(
            manualFrequentEnabled: false,
            smartEnabled: true,
            smartRuntimeActive: true
        )
        #expect(LocationTrackingPolicy.frequentBackgroundLocationDeliveryDelay(
            applicationState: .background,
            frequentUpdatesEnabled: manualEffective,
            deliveryMode: .everyFiveMinutes
        ) == 300)
        #expect(LocationTrackingPolicy.frequentBackgroundLocationDeliveryDelay(
            applicationState: .background,
            frequentUpdatesEnabled: smartEffective,
            deliveryMode: .everyFiveMinutes
        ) == 300)
        #expect(LocationTrackingPolicy.frequentBackgroundVisitorCheckMinimumInterval(
            applicationState: .background,
            frequentUpdatesEnabled: manualEffective,
            visitorCheckInterval: .tenMinutes
        ) == 600)
        #expect(LocationTrackingPolicy.frequentBackgroundVisitorCheckMinimumInterval(
            applicationState: .background,
            frequentUpdatesEnabled: smartEffective,
            visitorCheckInterval: .tenMinutes
        ) == 600)
        #expect(LocationTrackingPolicy.frequentBackgroundVisitorChecksEnabled(
            applicationState: .background,
            frequentUpdatesEnabled: smartEffective
        ))
        #expect(!LocationTrackingPolicy.frequentBackgroundVisitorChecksEnabled(
            applicationState: .active,
            frequentUpdatesEnabled: smartEffective
        ))
        #expect(LocationTrackingPolicy.frequentBackgroundLocationDeliveryDelay(
            applicationState: .active,
            frequentUpdatesEnabled: smartEffective,
            deliveryMode: .everyFiveMinutes
        ) == nil)
    }

    @Test("Significant-change recovery anchor is kept only for active Always-authorized tracking")
    func significantChangeRecoveryAnchorRequiresActiveAlwaysAuthorizedTracking() {
        #expect(LocationTrackingPolicy.shouldMaintainSignificantChangeRecoveryAnchor(
            trackAndReportLocation: true,
            authorizationStatus: .authorizedAlways,
            deviceKeyAuthBlocked: false
        ))
        #expect(LocationTrackingPolicy.shouldMaintainLocationServiceSession(
            trackAndReportLocation: true,
            isTracking: true,
            authorizationStatus: .authorizedAlways,
            deviceKeyAuthBlocked: false
        ))
        #expect(LocationTrackingPolicy.shouldMaintainFrequentBackgroundActivitySession(
            trackAndReportLocation: true,
            isTracking: true,
            frequentUpdatesEnabled: true,
            authorizationStatus: .authorizedAlways,
            deviceKeyAuthBlocked: false
        ))

        #expect(!LocationTrackingPolicy.shouldMaintainSignificantChangeRecoveryAnchor(
            trackAndReportLocation: false,
            authorizationStatus: .authorizedAlways,
            deviceKeyAuthBlocked: false
        ))
        #expect(!LocationTrackingPolicy.shouldMaintainLocationServiceSession(
            trackAndReportLocation: false,
            isTracking: true,
            authorizationStatus: .authorizedAlways,
            deviceKeyAuthBlocked: false
        ))
        #expect(!LocationTrackingPolicy.shouldMaintainLocationServiceSession(
            trackAndReportLocation: true,
            isTracking: false,
            authorizationStatus: .authorizedAlways,
            deviceKeyAuthBlocked: false
        ))
        #expect(!LocationTrackingPolicy.shouldMaintainFrequentBackgroundActivitySession(
            trackAndReportLocation: false,
            isTracking: true,
            frequentUpdatesEnabled: true,
            authorizationStatus: .authorizedAlways,
            deviceKeyAuthBlocked: false
        ))
        #expect(!LocationTrackingPolicy.shouldMaintainFrequentBackgroundActivitySession(
            trackAndReportLocation: true,
            isTracking: false,
            frequentUpdatesEnabled: true,
            authorizationStatus: .authorizedAlways,
            deviceKeyAuthBlocked: false
        ))
        #expect(!LocationTrackingPolicy.shouldMaintainFrequentBackgroundActivitySession(
            trackAndReportLocation: true,
            isTracking: true,
            frequentUpdatesEnabled: false,
            authorizationStatus: .authorizedAlways,
            deviceKeyAuthBlocked: false
        ))
        #expect(!LocationTrackingPolicy.shouldMaintainSignificantChangeRecoveryAnchor(
            trackAndReportLocation: true,
            authorizationStatus: .authorizedWhenInUse,
            deviceKeyAuthBlocked: false
        ))
        #expect(!LocationTrackingPolicy.shouldMaintainLocationServiceSession(
            trackAndReportLocation: true,
            isTracking: true,
            authorizationStatus: .authorizedWhenInUse,
            deviceKeyAuthBlocked: false
        ))
        #expect(!LocationTrackingPolicy.shouldMaintainFrequentBackgroundActivitySession(
            trackAndReportLocation: true,
            isTracking: true,
            frequentUpdatesEnabled: true,
            authorizationStatus: .authorizedWhenInUse,
            deviceKeyAuthBlocked: false
        ))
        #expect(!LocationTrackingPolicy.shouldMaintainSignificantChangeRecoveryAnchor(
            trackAndReportLocation: true,
            authorizationStatus: .authorizedAlways,
            deviceKeyAuthBlocked: true
        ))
        #expect(!LocationTrackingPolicy.shouldMaintainLocationServiceSession(
            trackAndReportLocation: true,
            isTracking: true,
            authorizationStatus: .authorizedAlways,
            deviceKeyAuthBlocked: true
        ))
        #expect(!LocationTrackingPolicy.shouldMaintainFrequentBackgroundActivitySession(
            trackAndReportLocation: true,
            isTracking: true,
            frequentUpdatesEnabled: true,
            authorizationStatus: .authorizedAlways,
            deviceKeyAuthBlocked: true
        ))
    }

    @Test("Tracking is restored after launch only when the user setting still permits it")
    func trackingRestoreAfterLaunchRequiresEnabledTrackingWithoutAuthBlock() {
        #expect(LocationTrackingPolicy.shouldRestoreTrackingAfterLaunch(
            trackAndReportLocation: true,
            deviceKeyAuthBlocked: false
        ))
        #expect(!LocationTrackingPolicy.shouldRestoreTrackingAfterLaunch(
            trackAndReportLocation: false,
            deviceKeyAuthBlocked: false
        ))
        #expect(!LocationTrackingPolicy.shouldRestoreTrackingAfterLaunch(
            trackAndReportLocation: true,
            deviceKeyAuthBlocked: true
        ))
        #expect(AppDelegate.didLaunchForLocation([.location: true]))
        #expect(!AppDelegate.didLaunchForLocation(nil))
        #expect(AppDelegate.shouldRestoreLocationLaunch([.location: true], didRestore: false))
        #expect(!AppDelegate.shouldRestoreLocationLaunch([.location: true], didRestore: true))
        #expect(!AppDelegate.shouldRestoreLocationLaunch(nil, didRestore: false))
    }

    @Test("Tracking reconcile suspends unavailable authorization and resumes retained tracking intent")
    func trackingReconcileSuspendsUnavailableAuthorizationAndResumesRetainedTrackingIntent() {
        #expect(LocationTrackingPolicy.shouldSuspendTrackingForUnavailableAuthorization(authorizationStatus: .denied))
        #expect(LocationTrackingPolicy.shouldSuspendTrackingForUnavailableAuthorization(authorizationStatus: .restricted))
        #expect(!LocationTrackingPolicy.shouldSuspendTrackingForUnavailableAuthorization(authorizationStatus: .notDetermined))
        #expect(!LocationTrackingPolicy.shouldSuspendTrackingForUnavailableAuthorization(authorizationStatus: .authorizedWhenInUse))
        #expect(!LocationTrackingPolicy.shouldSuspendTrackingForUnavailableAuthorization(authorizationStatus: .authorizedAlways))

        #expect(LocationTrackingPolicy.trackingReconcileAction(
            trackAndReportLocation: true,
            deviceKeyAuthBlocked: false,
            authorizationStatus: .denied,
            isTracking: true
        ) == .stopAuthorizationUnavailable)

        #expect(LocationTrackingPolicy.trackingReconcileAction(
            trackAndReportLocation: true,
            deviceKeyAuthBlocked: false,
            authorizationStatus: .restricted,
            isTracking: false
        ) == .stopAuthorizationUnavailable)

        #expect(LocationTrackingPolicy.trackingReconcileAction(
            trackAndReportLocation: true,
            deviceKeyAuthBlocked: false,
            authorizationStatus: .authorizedWhenInUse,
            isTracking: false
        ) == .startTracking)

        #expect(LocationTrackingPolicy.trackingReconcileAction(
            trackAndReportLocation: true,
            deviceKeyAuthBlocked: false,
            authorizationStatus: .authorizedAlways,
            isTracking: false
        ) == .startTracking)

        #expect(LocationTrackingPolicy.trackingReconcileAction(
            trackAndReportLocation: true,
            deviceKeyAuthBlocked: false,
            authorizationStatus: .authorizedAlways,
            isTracking: true
        ) == .applyTrackingMode)

        #expect(LocationTrackingPolicy.trackingReconcileAction(
            trackAndReportLocation: false,
            deviceKeyAuthBlocked: false,
            authorizationStatus: .authorizedAlways,
            isTracking: true
        ) == .stopTrackingDisabled)

        #expect(LocationTrackingPolicy.trackingReconcileAction(
            trackAndReportLocation: true,
            deviceKeyAuthBlocked: true,
            authorizationStatus: .authorizedAlways,
            isTracking: true
        ) == .stopDeviceKeyBlocked)

        #expect(LocationTrackingPolicy.trackingReconcileAction(
            trackAndReportLocation: true,
            deviceKeyAuthBlocked: false,
            authorizationStatus: .notDetermined,
            authorizationStatusResolved: false,
            isTracking: true
        ) == .deferAuthorizationStatus)
        #expect(LocationTrackingPolicy.trackingReconcileAction(
            trackAndReportLocation: false,
            deviceKeyAuthBlocked: false,
            authorizationStatus: .notDetermined,
            authorizationStatusResolved: false,
            isTracking: true
        ) == .stopTrackingDisabled)
        #expect(LocationTrackingPolicy.trackingReconcileAction(
            trackAndReportLocation: true,
            deviceKeyAuthBlocked: true,
            authorizationStatus: .notDetermined,
            authorizationStatusResolved: false,
            isTracking: true
        ) == .stopDeviceKeyBlocked)
    }

    @Test("Tracking reconciliation waits for protected preferences after reboot")
    func trackingReconciliationWaitsForProtectedPreferencesAfterReboot() {
        #expect(!LocationTrackingPolicy.trackingStorageAvailable(
            protectedDataAvailable: false,
            savedDeviceIDAvailable: false
        ))
        #expect(LocationTrackingPolicy.trackingStorageAvailable(
            protectedDataAvailable: false,
            savedDeviceIDAvailable: true
        ))
        #expect(LocationTrackingPolicy.trackingStorageAvailable(
            protectedDataAvailable: true,
            savedDeviceIDAvailable: false
        ))
        #expect(!LocationTrackingPolicy.shouldApplyTrackingPreferenceEvent(
            receivedValue: false,
            currentValue: false,
            trackingStorageAvailable: false
        ))
        #expect(!LocationTrackingPolicy.shouldApplyTrackingPreferenceEvent(
            receivedValue: false,
            currentValue: true,
            trackingStorageAvailable: true
        ))
        #expect(LocationTrackingPolicy.shouldApplyTrackingPreferenceEvent(
            receivedValue: true,
            currentValue: true,
            trackingStorageAvailable: true
        ))
        for savedTrackingValue in [false, true] {
            #expect(LocationTrackingPolicy.trackingReconcileAction(
                trackAndReportLocation: savedTrackingValue,
                deviceKeyAuthBlocked: false,
                authorizationStatus: .authorizedAlways,
                isTracking: false,
                trackingStorageAvailable: false
            ) == .deferProtectedDataUnavailable)
        }
        #expect(LocationTrackingPolicy.trackingReconcileAction(
            trackAndReportLocation: true,
            deviceKeyAuthBlocked: false,
            authorizationStatus: .authorizedAlways,
            isTracking: false,
            trackingStorageAvailable: true
        ) == .startTracking)
        #expect(LocationTrackingPolicy.trackingReconcileAction(
            trackAndReportLocation: false,
            deviceKeyAuthBlocked: false,
            authorizationStatus: .authorizedAlways,
            isTracking: false,
            trackingStorageAvailable: true
        ) == .stopTrackingDisabled)
    }

    @Test("Background relaunch defers location permission requests until the app becomes active")
    func backgroundRelaunchDefersLocationPermissionRequestsUntilActive() {
        let requestAction = LocationTrackingPolicy.authorizationRequestAction

        #expect(requestAction(true, .notDetermined, .background, false, false) == .none)
        #expect(requestAction(true, .authorizedWhenInUse, .background, false, false) == .none)
        #expect(requestAction(true, .authorizedWhenInUse, .inactive, false, false) == .none)
        #expect(requestAction(true, .notDetermined, .active, false, false) == .requestWhenInUse)
        #expect(requestAction(true, .authorizedWhenInUse, .active, false, false) == .requestAlways)
        #expect(requestAction(true, .authorizedWhenInUse, .active, false, true) == .none)
        #expect(requestAction(true, .authorizedWhenInUse, .active, true, false) == .none)
        #expect(requestAction(true, .authorizedAlways, .active, false, false) == .none)
        #expect(requestAction(false, .notDetermined, .active, false, false) == .none)
    }

    @Test("Stale background significant-change callback requests one fresh fix without a retry loop")
    func staleBackgroundSignificantChangeCallbackRequestsFreshFix() {
        let now = Date(timeIntervalSince1970: 50_000)
        let staleLocation = CLLocation(
            coordinate: CLLocationCoordinate2D(latitude: 49.82, longitude: 10.80),
            altitude: 0,
            horizontalAccuracy: 20,
            verticalAccuracy: 20,
            course: -1,
            speed: -1,
            timestamp: now.addingTimeInterval(-LocationSamplePolicy.maximumAge - 1)
        )
        let freshLocation = CLLocation(
            coordinate: staleLocation.coordinate,
            altitude: 0,
            horizontalAccuracy: 20,
            verticalAccuracy: 20,
            course: -1,
            speed: -1,
            timestamp: now
        )
        #expect(LocationSamplePolicy.processingDecision(
            for: staleLocation,
            now: now,
            latestRawLocation: nil,
            currentLocation: nil,
            smartReferenceLocation: nil
        ) == .stale)
        #expect(LocationSamplePolicy.processingDecision(
            for: freshLocation,
            now: now,
            latestRawLocation: nil,
            currentLocation: nil,
            smartReferenceLocation: nil
        ) == .process)

        func shouldRecover(
            state: UIApplication.State = .background,
            sourceIsPrimary: Bool = true,
            receivedStale: Bool = true,
            processedFresh: Bool = false,
            authorization: CLAuthorizationStatus = .authorizedAlways,
            tracking: Bool = true,
            lastRequestAt: Date? = nil
        ) -> Bool {
            LocationTrackingPolicy.shouldRequestFreshLocationAfterUnusableBackgroundBatch(
                isTracking: tracking,
                authorizationStatus: authorization,
                applicationState: state,
                receivedUnusablePrimarySample: sourceIsPrimary && receivedStale,
                receivedUsablePrimarySample: sourceIsPrimary && processedFresh,
                lastRequestAt: lastRequestAt,
                now: now
            )
        }

        #expect(shouldRecover())
        #expect(shouldRecover(state: .inactive))
        #expect(!shouldRecover(state: .active))
        #expect(!shouldRecover(sourceIsPrimary: false))
        #expect(!shouldRecover(receivedStale: false))
        #expect(!shouldRecover(processedFresh: true))
        #expect(!shouldRecover(authorization: .authorizedWhenInUse))
        #expect(!shouldRecover(tracking: false))
        #expect(!shouldRecover(lastRequestAt: now.addingTimeInterval(-59)))
        #expect(shouldRecover(lastRequestAt: now.addingTimeInterval(-60)))
    }

    @Test("A timestamp-fresh but unusably coarse primary fix needs background recovery")
    func coarseBackgroundSignificantChangeCallbackRequestsFreshFix() {
        let now = Date(timeIntervalSince1970: 50_000)
        let maximumAccuracy = LocationSamplePolicy.maximumAcceptedHorizontalAccuracy
        let unusableAccuracies: [CLLocationAccuracy] = [2_466, 2_000, -1, .infinity, .nan]
        for accuracy in unusableAccuracies {
            let quality = LocationTrackingPolicy.PrimaryBackgroundSampleQuality(
                decision: .process,
                horizontalAccuracy: accuracy
            )
            #expect(quality == .poorAccuracy)
            #expect(LocationTrackingPolicy.shouldRequestFreshLocationAfterUnusableBackgroundBatch(
                isTracking: true,
                authorizationStatus: .authorizedAlways,
                applicationState: .background,
                receivedUnusablePrimarySample: quality == .poorAccuracy,
                receivedUsablePrimarySample: false,
                lastRequestAt: nil,
                now: now
            ))
        }

        #expect(LocationTrackingPolicy.PrimaryBackgroundSampleQuality(
            decision: .process,
            horizontalAccuracy: maximumAccuracy
        ) == .usable)
        #expect(LocationTrackingPolicy.PrimaryBackgroundSampleQuality(
            decision: .outOfOrder,
            horizontalAccuracy: 2_466
        ) == .ignored)
        #expect(LocationTrackingPolicy.PrimaryBackgroundSampleQuality(
            decision: .stale,
            horizontalAccuracy: 2_466
        ) == .stale)
    }

    @Test("Deferred Smart fence exits are only replayed within the startup window")
    func deferredSmartExitFenceEventExpires() {
        let receivedAt = Date(timeIntervalSince1970: 50_000)
        #expect(LocationTrackingPolicy.isFreshDeferredSmartExitFenceEvent(receivedAt: receivedAt, now: receivedAt))
        #expect(LocationTrackingPolicy.isFreshDeferredSmartExitFenceEvent(
            receivedAt: receivedAt, now: receivedAt.addingTimeInterval(60)
        ))
        #expect(!LocationTrackingPolicy.isFreshDeferredSmartExitFenceEvent(
            receivedAt: receivedAt, now: receivedAt.addingTimeInterval(61)
        ))
        #expect(!LocationTrackingPolicy.isFreshDeferredSmartExitFenceEvent(
            receivedAt: receivedAt, now: receivedAt.addingTimeInterval(-1)
        ))
    }

    @Test("Background battery threshold only disables frequent mode when active and known")
    func backgroundBatteryThresholdOnlyDisablesFrequentModeWhenActiveAndKnown() {
        #expect(LocationTrackingPolicy.batteryPercent(from: 0.301) == 30)
        #expect(LocationTrackingPolicy.batteryPercent(from: -1) == nil)

        #expect(LocationTrackingPolicy.shouldDisableFrequentBackgroundUpdatesForBattery(
            frequentUpdatesEnabled: true,
            batteryPercent: 30,
            thresholdPercent: 30
        ))
        #expect(LocationTrackingPolicy.shouldDisableFrequentBackgroundUpdatesForBattery(
            frequentUpdatesEnabled: true,
            batteryPercent: 29,
            thresholdPercent: 25
        ))
        #expect(!LocationTrackingPolicy.shouldDisableFrequentBackgroundUpdatesForBattery(
            frequentUpdatesEnabled: true,
            batteryPercent: 31,
            thresholdPercent: 30
        ))
        #expect(!LocationTrackingPolicy.shouldDisableFrequentBackgroundUpdatesForBattery(
            frequentUpdatesEnabled: false,
            batteryPercent: 20,
            thresholdPercent: 30
        ))
        #expect(!LocationTrackingPolicy.shouldDisableFrequentBackgroundUpdatesForBattery(
            frequentUpdatesEnabled: true,
            batteryPercent: nil,
            thresholdPercent: 30
        ))
    }

    @Test("Frequent background one-shot request requires an active delegate-ready frequent service")
    func frequentBackgroundOneShotRequestRequiresActiveDelegateReadyFrequentService() {
        #expect(LocationTrackingPolicy.shouldRequestFrequentBackgroundOneShotLocation(
            isTracking: true,
            authorizationStatus: .authorizedAlways,
            frequentUpdatesEnabled: true,
            frequentBackgroundStandardUpdatesActive: true,
            delegateReady: true
        ))

        #expect(!LocationTrackingPolicy.shouldRequestFrequentBackgroundOneShotLocation(
            isTracking: false,
            authorizationStatus: .authorizedAlways,
            frequentUpdatesEnabled: true,
            frequentBackgroundStandardUpdatesActive: true,
            delegateReady: true
        ))
        #expect(!LocationTrackingPolicy.shouldRequestFrequentBackgroundOneShotLocation(
            isTracking: true,
            authorizationStatus: .authorizedWhenInUse,
            frequentUpdatesEnabled: true,
            frequentBackgroundStandardUpdatesActive: true,
            delegateReady: true
        ))
        #expect(!LocationTrackingPolicy.shouldRequestFrequentBackgroundOneShotLocation(
            isTracking: true,
            authorizationStatus: .authorizedAlways,
            frequentUpdatesEnabled: false,
            frequentBackgroundStandardUpdatesActive: true,
            delegateReady: true
        ))
        #expect(!LocationTrackingPolicy.shouldRequestFrequentBackgroundOneShotLocation(
            isTracking: true,
            authorizationStatus: .authorizedAlways,
            frequentUpdatesEnabled: true,
            frequentBackgroundStandardUpdatesActive: false,
            delegateReady: true
        ))
        #expect(!LocationTrackingPolicy.shouldRequestFrequentBackgroundOneShotLocation(
            isTracking: true,
            authorizationStatus: .authorizedAlways,
            frequentUpdatesEnabled: true,
            frequentBackgroundStandardUpdatesActive: true,
            delegateReady: false
        ))
    }

    @Test("Low-battery smart frequent deactivation blocks watchdog one-shot request")
    func lowBatterySmartFrequentDeactivationBlocksWatchdogOneShotRequest() {
        #expect(LocationTrackingPolicy.shouldDisableFrequentBackgroundUpdatesForBattery(
            frequentUpdatesEnabled: true,
            batteryPercent: 30,
            thresholdPercent: 30
        ))

        let effectiveFrequentAfterDeactivation = LocationTrackingPolicy.effectiveFrequentBackgroundUpdatesEnabled(
            manualFrequentEnabled: false,
            smartEnabled: true,
            smartRuntimeActive: false
        )
        #expect(!effectiveFrequentAfterDeactivation)
        #expect(!LocationTrackingPolicy.shouldRequestFrequentBackgroundOneShotLocation(
            isTracking: true,
            authorizationStatus: .authorizedAlways,
            frequentUpdatesEnabled: effectiveFrequentAfterDeactivation,
            frequentBackgroundStandardUpdatesActive: false,
            delegateReady: false
        ))
    }
}

@Suite("Location authorization status coordinator tests")
struct LocationAuthorizationStatusCoordinatorTests {
    @Test("Unresolved status stays nonblocking and a newer denial supersedes an old read")
    @MainActor
    func unresolvedStatusCoalescesReadsAndKeepsNewestStatus() async {
        let source = BlockingLocationAuthorizationStatusSource()
        defer { source.releaseAll(with: .denied) }
        let coordinator = LocationAuthorizationStatusCoordinator(source: source)
        coordinator.start()

        // The source's worker remains blocked until explicitly released. The caller
        // continues on the main thread and further refreshes coalesce behind that read.
        let mainThreadContinued = await MainActor.run { Thread.isMainThread }
        coordinator.requestRefresh()
        #expect(mainThreadContinued)
        #expect(coordinator.snapshot == LocationAuthorizationStatusSnapshot(status: .notDetermined, isResolved: false))
        #expect(source.readCount == 1)
        #expect(source.maximumConcurrentReads == 1)

        source.emit(.denied)
        source.releaseNext(with: .authorizedAlways)
        let didStartFollowUpRead = await waitUntil { source.readCount == 2 }
        #expect(didStartFollowUpRead)
        #expect(source.readCount == 2)
        #expect(coordinator.snapshot == LocationAuthorizationStatusSnapshot(status: .denied, isResolved: true))
        #expect(source.maximumConcurrentReads == 1)

        source.releaseNext(with: .denied)
        let didCompleteLatestRead = await waitUntil { source.outstandingReadCount == 0 }
        #expect(didCompleteLatestRead)
        #expect(coordinator.snapshot == LocationAuthorizationStatusSnapshot(status: .denied, isResolved: true))
    }

    @Test("Authorization waits time out without blocking or resolving an unknown status")
    @MainActor
    func unresolvedAuthorizationWaitIsBounded() async {
        let source = BlockingLocationAuthorizationStatusSource()
        defer { source.releaseAll(with: .denied) }
        let coordinator = LocationAuthorizationStatusCoordinator(source: source)
        let result = await coordinator.resolvedStatus(timeout: .milliseconds(50))
        #expect(result == nil)
        #expect(!coordinator.snapshot.isResolved)
        #expect(source.readCount == 1)
        #expect(source.maximumConcurrentReads == 1)
    }

    @MainActor
    private func waitUntil(_ condition: @MainActor () -> Bool) async -> Bool {
        for _ in 0..<500 {
            if condition() { return true }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        return condition()
    }
}

private final class BlockingLocationAuthorizationStatusSource: LocationAuthorizationStatusQuerying {
    private final class PendingRead {
        let gate = DispatchSemaphore(value: 0)
        let completion: (CLAuthorizationStatus) -> Void
        var status: CLAuthorizationStatus = .notDetermined
        var isReleased = false

        init(completion: @escaping (CLAuthorizationStatus) -> Void) {
            self.completion = completion
        }
    }

    private let lock = NSLock()
    private var statusChangeHandler: ((CLAuthorizationStatus) -> Void)?
    private var pendingReads: [PendingRead] = []
    private var startedReadCount = 0
    private var highestOutstandingReads = 0

    var readCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return startedReadCount
    }

    var outstandingReadCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return pendingReads.count
    }

    var maximumConcurrentReads: Int {
        lock.lock()
        defer { lock.unlock() }
        return highestOutstandingReads
    }

    func start(onStatusChange: @escaping (CLAuthorizationStatus) -> Void) {
        lock.lock()
        statusChangeHandler = onStatusChange
        lock.unlock()
    }

    func readStatus(completion: @escaping (CLAuthorizationStatus) -> Void) {
        let read = PendingRead(completion: completion)
        lock.lock()
        startedReadCount += 1
        pendingReads.append(read)
        highestOutstandingReads = max(highestOutstandingReads, pendingReads.count)
        lock.unlock()

        DispatchQueue.global(qos: .userInitiated).async {
            read.gate.wait()
            self.lock.lock()
            self.pendingReads.removeAll { $0 === read }
            let status = read.status
            self.lock.unlock()
            read.completion(status)
        }
    }

    func emit(_ status: CLAuthorizationStatus) {
        lock.lock()
        let handler = statusChangeHandler
        lock.unlock()
        handler?(status)
    }

    func releaseNext(with status: CLAuthorizationStatus) {
        lock.lock()
        let read = pendingReads.first { !$0.isReleased }
        read?.status = status
        read?.isReleased = true
        lock.unlock()
        read?.gate.signal()
    }

    func releaseAll(with status: CLAuthorizationStatus) {
        while true {
            lock.lock()
            let next = pendingReads.first { !$0.isReleased }
            next?.status = status
            next?.isReleased = true
            lock.unlock()
            guard let next else { return }
            next.gate.signal()
        }
    }
}
