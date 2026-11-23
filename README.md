# miataru iOS App

**miataru** is an open-source iPhone and iPad app for privacy-focused location sharing, device management, and navigation through Miataru servers chosen by the user.

Current checkout: **development version 3.6.3 (build 3)**, iOS deployment target **18.6**, SwiftUI app target plus WidgetKit extension, localized for **da, de, en, es, fi, fr, it, ja, nl, and zh-Hans**.

App Store Connect accepted Miataru 3.6.3 build 3 for TestFlight on 2026-11-23 at 15:22:11 CET. Commit `364f1fbb` passed the clean release gate with 429 tests (417 Unit and 12 serial UI), with no failures or skips. Archive and export verification checked app and widget metadata, arm64, distribution signing, matching dSYMs, and all 242 LocationTracking entries in ten languages. Apple processing had started at acknowledgement. TestFlight availability remains unconfirmed. Local release record is `miataru/artifacts/releases/release-3.6.3-3-state.json`.

App Store Connect accepted Miataru 3.6.3 build 2 for TestFlight on 2026-11-23 05:35:04 CET. Commit `5c42473c` passed the clean release gate with 429 tests (417 Unit and 12 serial UI), with no failures or skips. Archive and export verification checked matching app and widget metadata, arm64, signing, and dSYMs. Apple processing had started at acknowledgement. TestFlight availability remains unconfirmed. Local release record is `miataru/artifacts/releases/release-3.6.3-2-state.json`.

Version 3.6.3 build 1 passed the full `release` gate with 428 tests (416 Unit and 12 UI). The German App Store lists version 3.6.2. [App Store version history](https://apps.apple.com/de/app/miataru-standort-teilen/id717539389)

App Store Connect accepted the 3.6.3 build 1 upload for TestFlight on 2026-11-23 05:00:44 CET. Apple had started processing the build at acknowledgement. Local release record is `miataru/artifacts/releases/release-3.6.3-1-state.json`.

Historical 3.6.2 build 4 passed the full `release` gate with 426 tests (414 Unit + 12 UI; 0 skipped or failed). Only documentation verification text was updated after the gate. Archive and App Store distribution export verified for app/widget 3.6.2/4: arm64, signing, get-task-allow=false in the export, and matching dSYMs. App Store Connect accepted the upload on 2026-11-15 00:48:51 CET. Apple processing started; completion and TestFlight availability remain unconfirmed. No App Review submission was requested. Release evidence: `miataru/artifacts/releases/release-3.6.2-4-state.json`. Evidence: `miataru/artifacts/verification/build-3.6.2-4-release-status.json`. Historical build 3: tested source commit `cfb7f1db25667508b5304f9e68264408b14d3c93` passed the full release lane with 424 tests (412 Unit + 12 UI; 0 skipped or failed); the committed tree matches the tested input. The archive and App Store distribution export passed app/widget metadata, arm64, signing, entitlement, and matching dSYM checks. App Store Connect accepted the upload on 2026-11-13 18:57:32 CET. Apple processing completion and TestFlight availability remain unconfirmed. No App Review submission was requested. The local App Store copy is not confirmed as live. Retained local evidence: `miataru/artifacts/releases/release-3.6.2-3-state.json`.

Historical: App Store Connect accepted the upload of 3.6 build 10 on 2026-09-29.

## Overview

miataru lets users publish their own device location, follow trusted devices, organize devices into groups, share device IDs through QR codes and deep links, and navigate to another device. The app keeps user control at the center: users pick the server, decide whether history is stored, optionally protect server-side operations with a DeviceKey, and can enable an allowed-device list for stricter access control.

The app currently supports iPhone and iPad. Mac-specific view files are present only as preview/scaffolding code; there is no shipping Mac target in the project.

## Core Features

- Location sharing: foreground high-accuracy updates, a battery-saving standard background mode, Smart frequent background updates, and a manual frequent override mode.
- Smart frequent background mode: optional two-stage policy that normally waits in the battery-saving standard mode, temporarily starts frequent background updates after movement above a configurable speed threshold, ignores implausible activation speeds above 200 km/h, and returns to standard mode after a shared inactivity window.
- Manual frequent background mode: configurable distance filter, duration, delivery delay, visitor-history check interval, reminder/expiration notifications, optional Smart mode-change notifications with notification-permission gating, and low-battery auto-disable.
- Offline resilience: `updateLocation` calls retry transient failures and then persist to a FIFO outbox with configurable retention and capacity.
- DeviceKey: create, restore, reset, and recover server-side authentication for location writes, visitor history, slogans, and access-control settings.
- Allowed Device List: manage device access controls and sync changes immediately from edit flows.
- Unknown visitor alerts: optional local notifications for new unknown devices that look up this device, filtered against own, known, allowed, and ignored IDs.
- Device info: display and edit short device slogans, show security status, and cache location/slogan metadata centrally.
- Settings search: localized search opens individual root and Advanced Options controls, with prerequisite guidance for unavailable controls.
- Navigation HUD: full-screen guidance with three palettes, optional mirror mode, accessible controls, and a live own-speed display.
- Navigation Live Activity: background navigation status on the Lock Screen and Dynamic Island when the system permits it.
- Maps and navigation: device/group maps with smooth nearby pin movement and subtle movement trails, accuracy circles, off-screen arrows, route planning, live ETA, route-progress ghost rendering in standard navigation, focused double-tap navigation, turn-by-turn overlay, haptics, and sound cues.
- QR and deep links: show the current device QR code, scan Miataru URLs, share IDs, and open `miataru://<DEVICE_ID>` links.
- Siri and Shortcuts: App Intents expose configured, current-location-authorized devices as privacy-friendly choices for finding the last known location, opening Apple Maps or Miataru navigation, managing manual frequent tracking, and using device-scoped saved places/proximity checks without exposing raw DeviceIDs or coordinates in dialogs.
- Widgets: text and map widgets use AppIntent device selection, shared App Group configuration, cached map snapshots, and live fallback fetches where configured.
- Tests: unit, functional UI, and screenshot suites are split into dedicated schemes and scripts.

## Architecture

```text
miataru/
├── miataruApp.swift                 # App entry, global state, deep links, lifecycle
├── views/
│   ├── Common/                      # Shared UI, map components, route helpers
│   ├── iPhone/                      # iPhone tabs, devices, QR, settings, onboarding
│   ├── iPad/                        # iPad split views, groups, device windows
│   └── Mac/                         # Preview/scaffolding only
├── LocationManagers/                # Location facade, tracking policies, upload, metrics, route cache
├── Networking/                      # MiataruAppAPI, retry policy, request executor, update outbox
├── Notifications/                   # Unknown visitor alerts, frequent-background reminders
├── SettingsManagers/                # Settings, device/group stores, caches, widget sync, cleanup
├── AppIntents/                      # Siri/Shortcuts entities, queries, intents, shortcuts, services
├── Assets/                          # String catalogs, icons, onboarding assets, sounds
├── miataruWidgets/                  # WidgetKit extension sources
├── miataruTests/                    # Unit tests
├── miataruUITests/                  # Functional UI tests
└── miataruScreenshotUITests/        # Screenshot capture UI tests
```

## Data Flow

Location updates are coordinated by `LocationManager`, which now acts as the ObservableObject facade for permission state, app lifecycle hooks, Core Location delegates, and UI-facing published state. Pure decision logic lives in focused internal policy types under `LocationManagers/`: `LocationTrackingPolicy`, `SmartFrequentBackgroundPolicy`, `LocationSamplePolicy`, and `LocationBackgroundForensics`. Stateful helpers such as `LocationUpdateUploadService`, `LocationUpdateMetricsStore`, and `HeadingSmoother` keep upload, counters, and heading behavior out of the facade.

The facade is split across small implementation files without changing app-facing names: `LocationManager+Types.swift` preserves nested status types and typealiases, and `LocationManager+PolicyCompatibility.swift` keeps the existing static policy entry points available for tests and call sites. `LocationBackgroundForensicsRecorder` owns persisted background-forensics state, significant-change re-arm status, and foreground-recovery logging. `CoreLocationServiceController` owns the primary/frequent `CLLocationManager` instances, Core Location service/activity sessions, recovery-anchor state, and stale frequent-callback cleanup.

Location upload still uses the same delivery path: direct sends use `MiataruAppAPI.updateLocation`; transient failures are retried and then queued by `LocationUpdateDeliveryCoordinator` / `LocationUpdateOutboxStore`. Queued updates retain their original event payload and are flushed on app activation, network recovery, periodic timer, manual flush, delayed frequent-background delivery, or server-URL retargeting.

Successful `GetLocation` and `GetLocationHistory` responses are centrally ingested into `DeviceLocationCacheStore`, `DeviceSloganCacheStore`, recent-visitor state, and widget payloads. This avoids per-view cache drift and preserves newer samples when data is written by the widget extension.

Siri and Shortcuts use `IntentLocationService` as a narrow adapter over `KnownDeviceStore`, `MiataruAppAPI.getLocation`, cached placemark data, and the device-scoped `MiataruPlaceStore`. App Intents offer only configured devices with current-location access, speak display names and coarse location context, and use Apple Maps coordinates for route opening rather than leaking DeviceIDs. Device selection uses dynamic string options for Shortcuts reliability, while saved places can be queried by entity ID or name. `IntentFrequentTrackingService` exposes start/stop actions for the manual frequent background tracking override; start requires normal tracking, an unblocked DeviceKey state, and Always location authorization, while stop leaves standard tracking unchanged.

App-owned persistent data lives under Application Support and the shared App Group. `PersistentDataCleanup` prunes orphaned unknown-device location/slogan cache entries and stale widget snapshots on startup and after relevant device-list changes.

## User Flows

### Onboarding

Full onboarding includes the base welcome, permission, server, QR, and done pages. When tracking is enabled, additional pages are inserted for history, unknown visitor alerts, DeviceKey setup, and allowed-device-list setup. Existing users with tracking enabled can see a shorter post-update flow focused on DeviceKey setup.

The Location Tracking Details screen can restart the full authorization flow, including the `When In Use -> Always` escalation when iOS still allows it.

### Devices and Groups

iPhone uses Devices, QR, and Settings tabs, with groups integrated into the Devices flow. iPad uses Devices, Groups, QR, and Settings tabs with split navigation and device detail windows. Device rows show known metadata such as last update, distance, battery, altitude, speed, approximate place, slogan, and recent-visitor status when available.

### Navigation

Navigation supports walking, car, and transit routes. Standard `device -> user` navigation can show progress segmentation and a moving route ghost after enough progress. Reverse `user -> device` navigation uses focused camera behavior and turn-by-turn instructions. Focused double-tap mode intentionally keeps the base route stable and suppresses ghost/progress segmentation.

Live speed labels on map markers are hidden once their location sample is older than five minutes; historical speed displays remain independent of that freshness rule.

Live device and group overview maps animate marker movement for nearby updates up to 500 meters and show a short movement trail. Larger jumps update immediately so distant server updates do not imply continuous travel. Device history maps also glide the selected playback marker between nearby history samples while scrubbing or playing back a route.

### Settings

Root settings cover the most common tracking, DeviceKey, privacy, app behavior, map, navigation, and server options. Advanced Options contain high-detail controls for Smart frequent and manual frequent background updates, tracking accuracy/sensitivity, map refresh intervals, reverse geocoding, route progress, route auto-update, marker animation, outbox retention, and outbox capacity. When manual frequent background updates are currently active, the Smart frequent toggle is locked with explanatory copy because manual mode is the effective override.

## Development

Open `miataru/miataru.xcodeproj` in Xcode. The app target currently uses:

- Xcode 27.0 (validated local toolchain)
- iOS 18.6 deployment target
- Swift language version 5.0 in project settings
- Target device family: iPhone and iPad
- App Group: `group.com.miataru.ios`

Useful scripts:

```bash
cd miataru
./scripts/test-unit.sh
./scripts/test-functional-ui-serial.sh
./scripts/test-screenshots.sh --languages en --device "iPhone 16 Pro Max"
./scripts/test-all.sh
```

Run `./scripts/verify.sh affected --dry-run --explain` from `miataru/` to inspect selection, `./scripts/verify.sh affected` for normal changes, and `./scripts/verify.sh release` for the full Unit and serial UI gate. The SwiftProjectGraph lives under `tools/SwiftProjectGraph/`. See `miataru/DEVELOPMENT.md`, `documentation/test-katalog.md`, `documentation/test-gap-matrix.md`, and `documentation/screenshot-test-workflow.md` for the detailed workflow.

## Dependencies

- `CodeScanner`: QR code scanning
- `QRCode` and `swift-qrcode-generator`: QR code generation
- `MiataruAPIClient`: local Swift package for Miataru API payloads and requests
- `SwiftImageReadWrite`: image utilities
- `NavigationOverlayKit`: route instruction overlay

Third-party license notes are tracked in `3rd party licenses.md`.

## Privacy and Security

- The app talks to the Miataru server configured by the user.
- DeviceKey protects server-side writes and sensitive reads when configured.
- Allowed Device List can restrict which devices may access this device.
- Siri and Shortcuts actions only suggest configured devices with current-location access and avoid raw DeviceIDs, DeviceKeys, full server responses, and saved-place coordinates in spoken/dialog output. Frequent tracking shortcuts are parameterless and only report tracking state, expiration, and prerequisite errors.
- Unknown visitor alerts are opt-in and start from activation time, avoiding retroactive notifications.
- Local caches are app-owned and pruned; widget data is shared only through the configured App Group.
- No analytics or third-party tracking SDK is part of the app codebase.

## Documentation

The living documentation is maintained in this README, `miataru/PROJECT_OVERVIEW.md`, `miataru/APP_FEATURES.md`, `miataru/DEVELOPMENT.md`, `miataru/CHANGELOG.md`, `miataru/APP_STORE_DESCRIPTION.md`, and the topic/test documentation under `documentation/`. `documentation/README.md` is the canonical map for consolidated topic references and remaining standalone historical notes.

## License

This project is licensed under the 2-clause BSD License. See `LICENSE` for details.

**miataru** - Your location, your rules.
