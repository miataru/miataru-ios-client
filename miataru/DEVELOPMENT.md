# Development Guide - miataru iOS App

## Quick Start

### Prerequisites

- Xcode 27.0 (validated local toolchain)
- iOS 18.6 device or simulator
- macOS 14+ development host
- Swift language version 5.0 in project settings

### Setup

1. Clone the repository.
2. Open `miataru/miataru.xcodeproj` in Xcode.
3. Select a development team if signing needs to be changed locally.
4. Build and run the `miataru` scheme on an iPhone or iPad simulator/device.

The current checkout has main app and widget metadata **3.6.2 (build 3)**. Tested source commit `cfb7f1db25667508b5304f9e68264408b14d3c93` passed the full release lane with 424 tests (412 Unit + 12 UI; 0 skipped or failed); the committed tree matches the tested input. The archive and App Store distribution export passed app/widget metadata, arm64, signing, entitlement, and matching dSYM checks. App Store Connect accepted the upload on 2026-11-13 18:57:32 CET. Apple processing completion and TestFlight availability remain unconfirmed. No App Review submission was requested. The local App Store copy is not confirmed as live. Retained local evidence: `miataru/artifacts/releases/release-3.6.2-3-state.json`. This source setting identifies the development build. The project targets iPhone and iPad; Mac files are preview/scaffolding only.

## Project Structure

```text
miataru/
├── miataruApp.swift                 # App entry, lifecycle, deep links, test launch state
├── views/
│   ├── Common/                      # Shared UI, map components, route helpers
│   ├── iPhone/                      # iPhone tabs and flows
│   ├── iPad/                        # iPad tabs, split views, device windows
│   └── Mac/                         # Preview/scaffolding only
├── LocationManagers/                # Location facade, policies, upload, metrics, refresh, route cache
├── Networking/                      # API wrappers, retry, outbox
├── Notifications/                   # Unknown visitor and frequent-background notifications
├── SettingsManagers/                # Settings, stores, caches, widget sync, cleanup
├── Assets/                          # Localization catalogs, sounds, icons, onboarding assets
│   └── Localization/                # Themed .xcstrings catalogs
├── miataruWidgets/                  # WidgetKit extension
├── miataruTests/                    # Unit tests
├── miataruUITests/                  # Functional UI tests
└── miataruScreenshotUITests/        # Screenshot UI tests
```

## Verification and graph workflow

From `miataru/`, use `./scripts/verify.sh affected --dry-run --explain` to inspect the affected selection and `./scripts/verify.sh affected` for ordinary changes. `unit` and `ui` run full respective lanes; `release` runs complete Unit and serial functional UI coverage in sequence with separate result bundles; `tooling` tests selectors, metadata and graph tooling. `./scripts/verify.sh status --lane release` reads the retained aggregate status and both bundle paths. A zero-test or incomplete result is a failure. Screenshot capture runs only on explicit request.

Install [simslim](https://github.com/MobAI-App/simslim) 0.17.0 or newer with `brew install mobai-app/tap/simslim`. The scripts also use `jq` for CoreSimulator inventory and require an iOS runtime supported by the app (18.6 or newer). Set `SIMSLIM` to an executable path if it is outside `PATH`.

Unit, functional UI, combined, release, and screenshot scripts apply and verify the checked-in [simslim profile](scripts/simslim-profile.json) before starting Xcode on a dedicated Miataru simulator. The profile keeps the system services for Maps, widgets and Live Activities, account and Keychain features, web links, Shortcuts, Spotlight, and photo import. Serial runs use the configured device directly. The shared `miataru/artifacts/xcode-test.lock` covers simulator preparation and the test, including screenshot locale changes. Builds use isolated DerivedData and logs and result bundles stay under `miataru/artifacts/`.

For manual use from `miataru/`, run `./scripts/simulator.sh boot` before selecting the dedicated device in Xcode. Use `status`, `measure`, or `shutdown` with the same script. Append `screenshot-iphone` or `screenshot-ipad` to select a screenshot device. The test scripts use the normal dedicated iPhone by default. To choose another instance of that named device, set `TEST_DESTINATION='platform=iOS Simulator,id=<UDID>'`.

The repository-local [SwiftProjectGraph](../tools/SwiftProjectGraph/README.md) narrows ambiguous source/API/dependency searches. Start with a focused graph context query before broad source inspection. Its generated SQLite data is ignored; source and Xcode project settings remain authoritative. After the successful build/test lane and before commit, run `tools/SwiftProjectGraph/run.sh enrich` and `doctor` from the repository root.

`AGENTS.md` defines the repository-wide commit and release rules. Team delegation is opt-in; the Codex roles and hooks live under `.codex/` and `scripts/`. A completed app code/project/asset commit advances the app build exactly once and adds a changelog entry. Push, archive, and upload require a separate user request.

The [release workflow](../documentation/release-workflow.md) records the tested commit, optional user-requested physical iPhone checks, archive signing and dSYMs, upload acceptance, and later Apple processing as separate evidence.

## Localization

App string catalogs live in `miataru/miataru/Assets/Localization/` and are split by feature area (`AppIntents`, `Devices`, `LocationTracking`, `MapNavigationHistory`, `SettingsDiagnostics`, and related catalogs). New or changed app strings should go into the existing themed catalog that owns the feature and Swift call sites should use the matching explicit table name. Create a new themed `.xcstrings` catalog in that folder when a new feature area does not fit an existing catalog.

`AppShortcuts.xcstrings` is reserved for App Shortcut trigger phrases with `${applicationName}`. App Intent titles, descriptions, parameters, summaries, dialogs, entity text, errors, and shortcut tile titles belong in `AppIntents.xcstrings`. System Settings strings remain under `SettingsManagers/App Settings/Settings.bundle/*.lproj/Root.strings` and should stay synchronized with matching in-app strings.

## Core Components

### App Bootstrap

- `miataruApp` applies UI-test launch configuration, settings migration, settings default registration, widget import/sync, persistent cleanup, app lifecycle tracking, deep links, and device detail windows.
- `AppState` controls full and post-update onboarding.
- `AppDelegate` manages notification presentation and routes frequent-background reminder, expiration, low-battery, and Smart mode-change notification taps to Advanced Options.
- Rotation lock is controlled by `RotationLockController` and the `prevent_screen_rotation` setting.

### Settings

- `SettingsManager` owns runtime preferences and side effects.
- `SettingsConfiguration` / `SettingsDefaultValues` centralize defaults, normalization, and one-time existing-install migrations.
- Defaults are registered from `Settings.bundle/Root.plist`.
- Settings parity with `Settings.bundle` and localization catalogs is covered by unit tests.

### Location Tracking

- `LocationManager` remains the app-facing ObservableObject facade for permission state, app lifecycle hooks, `startTracking` / `stopTracking`, Core Location delegate glue, and published UI state.
- Pure location decisions are split into internal policy types:
  - `LocationTrackingPolicy` covers service modes, background configuration, command plans, restore/reconcile decisions, delivery intervals, and battery-disable policy.
  - `SmartFrequentBackgroundPolicy` covers Smart runtime phases, activation evidence, speed/derived movement checks, exit-fence radius, inactivity, and watchdog recovery.
  - `LocationSamplePolicy` covers batch ordering, stale/future/out-of-order rejection, upload/cache plausibility filtering, large-jump confirmation, sensitivity bypass, and upload deduplication.
  - `LocationBackgroundForensics` covers gap assessment, foreground-recovery bursts, and significant-change re-arm decisions.
- Stateful location helpers are kept small: `LocationUpdateUploadService` builds payloads and protects background uploads, `LocationUpdateMetricsStore` owns the 24-hour counter persistence, and `HeadingSmoother` owns heading/course smoothing.
- `LocationManager+Types.swift` keeps nested UI/status names and typealiases stable, while `LocationManager+PolicyCompatibility.swift` keeps old static policy wrapper entry points available during the refactor.
- `LocationBackgroundForensicsRecorder` owns persisted background forensic state, significant-change re-arm status, gap/recovery-burst recording, and related `UserDefaults` keys.
- `CoreLocationServiceController` owns the primary/frequent `CLLocationManager` instances, `CLServiceSession`, `CLBackgroundActivitySession`, recovery-anchor state, background-indicator sync, and stale frequent-callback cleanup. `LocationManager` still chooses the policy mode and remains the delegate glue.
- The facade resolves tracking mode centrally:
  - stopped
  - foreground high accuracy
  - background significant-change monitoring
  - frequent background updates
- Smart frequent background updates are a policy layer over the background resolver: Smart waits in significant-change mode, starts a probing frequent-runtime phase from exit-fence, trusted GPS-speed, or trusted derived-movement evidence, sends the activation notification only after accepted frequent-background movement confirms the runtime, and stops runtime after the shared inactivity window when recent callbacks prove inactivity.
- Smart frequent inactivity handling is split from callback-gap recovery: inactivity timers are scheduled only while recent location callbacks prove continued evaluation; stale callback gaps clear the next inactivity timeout, emit a coalesced diagnostic, and stay under watchdog recovery instead of synchronously re-evaluating inactivity.
- Smart frequent accuracy recovery is internal to the default 100 m frequent filter: very coarse frequent-background fixes are rejected from upload/state, can temporarily boost Core Location to 10 m / nearest-ten-meters, and then return to the configured 100 m mode after a good fix or timeout.
- Shared upload/cache plausibility filtering rejects invalid/coarse fixes, short implausible speed spikes, and unconfirmed large jumps before they can update `currentLocation`, local cache, or server history. `latestRawLocation`, Smart/Frequent recovery, and diagnostics still see raw samples.
- Frequent-background accuracy acceptance remains `horizontalAccuracy <= max(configuredFrequentDistanceFilter, 50 m)`, so 25 m mode rejects fixes worse than 50 m while 100 m mode keeps its 100 m gate/recovery behavior.
- The full filter chain is documented in `documentation/location-tracking-smart-frequent-background.md`: service eligibility, batch validity, sample age/order, Smart/Frequent state gates, frequent-background accuracy, upload/cache plausibility, Location Sensitivity, frequent sensitivity bypass, upload dedupe, and final payload validation.
- Manual frequent background mode is still available as the Stage 2 override after Smart frequent updates are enabled. Manual mode ignores Smart activation/deactivation criteria and uses its configured duration.
- Frequent background settings include Smart speed threshold/detection/inactivity, optional Smart mode-change notifications, manual distance/duration, delivery delay, visitor-check cadence, reminder/expiry notifications, and low-battery auto-disable.
- Existing installs with manual frequent mode enabled are normalized/migrated so the Smart prerequisite is also enabled.
- `documentation/location-tracking-smart-frequent-background.md` is the canonical if-then reference for stopped, foreground, standard background, manual frequent, Smart waiting/probing/confirmedActive, watchdog recovery, and upload/outbox behavior.
- Navigation views call `beginNavigationLocationSession()` / `endNavigationLocationSession(_:)` so focused navigation gets immediate local location updates without bypassing lifecycle background policy.
- `latestRawLocation` exists for UI that needs immediate local movement; `currentLocation` remains sensitivity- and plausibility-filtered.

### API and Retry

- `MiataruAPIClient` is the local Swift package that encodes/decodes Miataru API requests.
- `MiataruAppAPI` is the app-facing wrapper. Use it for app target calls so retry behavior, DeviceKey handling, counters, and cache ingestion remain centralized.
- `MiataruRetryPolicy` retries reads, writes, and `updateLocation` once with short jittered backoff.
- Retryable failures: transient `URLError` values, HTTP `408`, `429`, `5xx`, decoding errors, and invalid responses without clear 401/403 auth context.
- Non-retryable failures: invalid URL, encoding errors, auth/ACL failures, and clear 401/403 invalid responses.

### Location Update Outbox

- `LocationUpdateDeliveryCoordinator` serializes `updateLocation` delivery.
- `LocationUpdateOutboxStore` persists queued payloads in Application Support.
- Defaults: max 500 items, TTL 24 hours.
- User-configurable policy: 24h, 7d, 30d, unlimited; max 500, 1000, 2500, 5000, 10000.
- Dedupe key: `Device+Timestamp+Latitude+Longitude`.
- Queued payloads preserve original event timestamp and metadata.
- Flush triggers: app activation, network recovery, submit behind pending queue, periodic timer, delayed frequent-background release, manual flush, and server URL retargeting.
- If server URL changes while items are pending, Settings asks whether to retarget pending items or discard them.

### Caches and Cleanup

- `DeviceLocationCacheStore` owns latest device locations, reverse geocoding, history promotion, recent visitors, and timestamp-ordering.
- `DeviceSloganCacheStore` owns slogan cache/freshness and cleanup.
- `WidgetDataSyncCoordinator` writes App Group payload/config and imports newer widget-written locations into the app cache.
- `PersistentDataCleanup` removes stale unknown-device location/slogan cache entries and stale widget snapshots.

### Widgets

- Widget target sources live in `miataruWidgets/`.
- Text and map widgets use `AppIntentConfiguration` with `DeviceSelectionIntent`.
- Shared App Group: `group.com.miataru.ios`.
- Main app writes `WidgetSharedPayload` and `SharedWidgetConfig`.
- Widget selections are separate from cached location entries so devices remain selectable before first widget location data exists.
- Map snapshots are stored under `Library/Caches/WidgetSnapshots` in the App Group container.
- Widget extension calls the API client directly and intentionally does not use the app retry/outbox actor.

### Unknown Visitor Alerts

- `UnknownVisitorAlertService` is an actor that processes current-device visitor history after successful location delivery.
- It starts at enable time, filters own/known/ignored devices, applies a 24-hour per-device cooldown, and coalesces in-flight runs.
- Supplemental notification details are best-effort and only fetched for true unknown candidates.
- `UnknownVisitorFilter` keeps unknown visitor list filtering shared between iPhone and iPad.
- Known-device visitor notifications reuse the frequent visitor-history check path. The Edit Device toggle is per known device, hidden for the current device, and visible only when Smart frequent or manual frequent background updates are enabled in settings.
- Known-device alerts use the same 90-second recent-visitor window as the device-list eye indicator and a configurable cooldown, so normal app opens and manual visitor-history refreshes do not create notifications.

### Navigation

- `NavigationRouteRefreshPolicy` centralizes route refresh decisions.
- `RouteCacheStore` caches `MKRoute` values by device, transport, and direction with endpoint/off-route validation.
- `RouteGhostCalculator` computes progress and route splits using polyline geometry.
- `RouteGhostPresentationPolicy` controls ghost visibility with fresh route seed time.
- Focused double-tap navigation intentionally suppresses route-progress ghost/segmentation and periodically re-establishes the base overlay without extra `MKDirections` calls.
- `NavigationOverlayKit` renders turn-by-turn instruction UI when routing from current device to target device.

## Testing

### Scripts

```bash
cd miataru
./scripts/test-unit.sh
./scripts/test-ui.sh
./scripts/test-functional-ui-serial.sh
./scripts/restore-test-simulators.sh
./scripts/test-screenshots.sh --list
./scripts/test-screenshots.sh --test root-qr --device "iPhone 16 Pro Max" --languages en
./scripts/test-all.sh
```

### Schemes and Plans

- `miataru-FunctionalUI` uses `FunctionalSerial.xctestplan` for unit + functional UI tests.
- `miataru-Screenshots` uses `Screenshots.xctestplan` for explicit screenshot captures.
- Screenshot output goes to `miataru/artifacts/screenshots/<version-build-tag>/`.

### Test Documentation Rule

Whenever tests are added, removed, renamed, moved, or materially changed:

1. Update `documentation/test-katalog.md`.
2. Update `documentation/test-gap-matrix.md`.
3. Locate the relevant test ID, suite, component, or backlog row first and update only the affected lines.
4. Keep counters, coverage notes, and prioritized gaps consistent.

For a single focused regression test, keep the documentation change local to the matching catalog row and gap/backlog entry unless the change materially alters broader coverage counts or priorities.

## Development Workflow

- Keep UI logic thin and move business behavior into managers, actors, stores, and helpers.
- Use `SettingsManager` for user preferences and side effects.
- Use `MiataruAppAPI` for app API calls.
- Use cache/store APIs instead of ad hoc file or `UserDefaults` access.
- Add localization strings for every supported locale.
- Preserve iPhone/iPad product differences intentionally; do not assume both roots should be identical.
- Update living docs when behavior changes.

## Debugging

- Deep link test:

```bash
xcrun simctl openurl booted miataru://ABCDEF
```

- Use Xcode location simulation to test tracking and navigation.
- Use Console.app and Xcode logs for location permission and background-mode issues.
- Watch Location Tracking Details for daily API counters, route requests, queued updates, and server status.
- For server URL changes with pending outbox items, verify the confirmation dialog and retarget/discard behavior.
- For screenshot issues, inspect `miataru/artifacts/xcresult/`.

## Troubleshooting

### Location not updating

- Confirm `track_and_report_location` is enabled.
- Confirm iOS permission state in Location Tracking Details.
- Use "Request Location Permission Again" if the user selected a limited permission path.
- Check DeviceKey auth banner if writes are blocked by server authentication.

### Background updates not frequent enough

- Standard background mode uses significant-change monitoring by design.
- Enable Smart frequent updates when the app should automatically switch to frequent runtime only after detected movement.
- Enable manual frequent background updates only when the higher battery cost is acceptable and Smart criteria should be bypassed.
- After a cold app start/update/reset, the first background location only seeds Smart's movement reference; the next qualifying background movement can activate Smart frequent runtime.
- For Smart frequent with the default 100 m distance filter, very coarse frequent-background fixes are rejected from upload/state and can trigger a temporary 10 m accuracy recovery. Check diagnostics for `frequentBackgroundAccuracyRecovery` and `locationAcceptance|rejected|accuracyQuality` entries.
- Check Smart threshold/detection mode, Smart inactivity window, manual expiration duration, low-battery threshold, and whether the app returned to standard background mode.
- Location Tracking Details shows the current background mode, Smart activation reason, last relevant Smart movement, next inactivity timeout, and mode-specific update counters.

### Queued location updates remain pending

- Check network availability.
- Check server URL validity.
- Use the manual flush button if more than one update is queued.
- Retryable head errors intentionally stop a flush cycle to preserve FIFO ordering.

### Unexpected "encoding" errors

- `MiataruAPIClient.performPostRequest<T: Encodable>` should rethrow existing `APIError` values unchanged.
- Encoding failures are technical diagnostics and should not be shown as large user-facing map/history overlays unless actionable.

### Widget displays the wrong device

- Verify `DeviceSelectionIntent` uses the selected AppIntent entity ID.
- Verify `WidgetSharedPayload.deviceSelections` includes all known devices.
- Verify app/widget payloads are written into the same App Group container.
- Check that stale root-level map snapshots were cleaned up and current snapshots are in `Library/Caches/WidgetSnapshots`.

## Dependencies

- `CodeScanner`: QR scanning
- `QRCode` and `swift-qrcode-generator`: QR generation
- `MiataruAPIClient`: Miataru protocol client
- `SwiftImageReadWrite`: image utilities
- `NavigationOverlayKit`: turn-by-turn navigation overlay

Third-party license details are tracked in `../3rd party licenses.md`.

## Resources

- `README.md`: project-level overview
- `miataru/PROJECT_OVERVIEW.md`: architecture overview
- `miataru/APP_FEATURES.md`: user/developer feature guide
- `documentation/README.md`: documentation map and audit scope
- `documentation/test-katalog.md`: active test catalog
- `documentation/test-gap-matrix.md`: prioritized test gaps
- `documentation/screenshot-test-workflow.md`: screenshot capture workflow
