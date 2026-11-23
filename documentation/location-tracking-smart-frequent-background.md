# Location Tracking, Smart Frequent, And Background Updates

## Summary

This document is the consolidated reference for Miataru's location tracking modes, background recovery, manual frequent updates, Smart frequent runtime, diagnostics, upload/outbox behavior, and the LocationManager modularization boundary.

The current model is:

- Foreground tracking uses high accuracy while the app is active.
- Standard background tracking uses significant-change monitoring and remains the battery-saving default.
- Manual frequent background tracking is an explicit user override with distance, duration, delayed delivery, visitor-check cadence, reminders, expiry, and low-battery safeguards.
- Smart frequent background tracking is a policy layer that waits in standard mode, activates frequent runtime when movement evidence is strong enough, confirms only after accepted frequent movement, and deactivates or recovers based on inactivity and callback watchdogs.
- The location tracking health reminder is an enabled-by-default local notification guardrail for users with normal location tracking enabled. It asks the user to reopen Miataru only after no app foreground activity and no successfully sent own-location update occurred within the configured interval.

## Source Notes Consolidated

This document consolidates:

- `location-tracking-mode-resolver-2026-05-05.md`
- `frequent-background-location-updates-2026-04-26.md`
- `frequent-background-device-list-notice-2026-04-27.md`
- `frequent-background-low-battery-auto-disable-2026-04-28.md`
- `background-location-recovery-anchor-2026-05-26.md`
- `background-location-reboot-hardening-2026-05-27.md`
- `frequent-background-session-hardening-2026-05-29.md`
- `smart-frequent-background-updates-2026-06-04.md`
- `smart-frequent-updatewertung-hardening-2026-06-05.md`
- `smart-frequent-exit-fence-and-quality-gate-2026-06-06.md`
- `location-diagnostics-and-significant-change-rearm-2026-06-05.md`
- `location-tracking-state-machines-2026-06-07.md`
- `smart-frequent-accuracy-recovery-2026-06-08.md`
- `smart-frequent-inactivity-timer-recursion-fix-2026-06-09.md`
- `location-tracking-health-reminder-2026-06-14.md`
- `location-manager-modularization-2026-06-08.md`
- `miataru-retry-outbox-implementation-2026-03-04.md`
- `notification-sounds-2026-06-07.md`

## Service-Level Resolver

`LocationManager` resolves one of four Core Location service modes:

- `stopped`
- `foregroundHighAccuracy`
- `backgroundSignificantChange`
- `backgroundFrequent`

User-facing states are:

- foreground/live
- standard background mode
- Smart waiting
- Smart frequent active
- manual frequent active

Shared preconditions:

- Tracking is eligible only when location tracking is enabled and DeviceKey/auth is not blocked.
- If DeviceKey auth is blocked, stop all Core Location services and do not resolve another active mode until cleared.
- `authorizedAlways` can run background tracking.
- `authorizedWhenInUse` can run foreground tracking while active, but background tracking resolves to stopped.
- Denied, restricted, or not determined authorization resolves to stopped.
- A missing authorization suspends the active services without changing the user's saved tracking preference. When authorization returns, reconciliation restarts eligible monitoring.

At cold launch, the primary manager's `authorizationStatus` is not synchronously read on the main thread. A query-only manager owned by a dedicated thread with an active run loop resolves and refreshes cached status; it never requests permission, location updates, or service sessions. Until the first result, `notDetermined` is explicitly marked unresolved. Restore and fresh-launch re-arm wait without clearing the saved tracking preference or Smart runtime marker. Disabling tracking still stops services immediately, and a query result is ignored if a newer authorization callback arrived while it was in flight. Permission prompts wait for a resolved status and an active app state. Cold Siri/Shortcuts state acquisition waits asynchronously for the first resolved status for up to five seconds; timeout or cancellation keeps the start ineligible instead of blocking the app or assuming permission.

Resolver logic:

```text
if DeviceKey auth is blocked:
    stop all location services
else if tracking is not active:
    mode = stopped
else if authorization is authorizedWhenInUse:
    if app is active:
        mode = foregroundHighAccuracy
    else:
        mode = stopped
else if authorization is not authorizedAlways:
    mode = stopped
else if app is active:
    mode = foregroundHighAccuracy
else if effective frequent background updates are enabled:
    if Smart 100 m accuracy recovery is active:
        mode = backgroundFrequent(10 m, nearest-ten-meters)
    else:
        mode = backgroundFrequent(distanceFilter, desiredAccuracy)
else:
    mode = backgroundSignificantChange
```

Effective frequent background updates are:

```text
manual frequent enabled OR (Smart enabled AND Smart runtime phase is probing/confirmedActive)
```

Lifecycle contexts can be forced when needed. During background transitions the resolver evaluates the background policy immediately even if UIKit briefly still reports the previous active state.

Focused turn-by-turn navigation registers UUID-backed navigation location sessions. Sessions do not override background policy: foreground resolves to high accuracy; background resolves to significant-change or frequent background mode.

While a Navigation Live Activity is running and effective Smart/manual frequent updates are inactive, Miataru may schedule a separate best-effort `BGAppRefreshTask` no earlier than 15 minutes later. The task fetches only the navigation target, recalculates the route from cached own-location data when possible, updates the Activity, and resubmits itself while still eligible. As soon as Smart or manual frequent updates become effective, the pending fallback task is cancelled. This scheduler never starts, stops, or changes Core Location services and iOS does not guarantee its execution time.

## Stopped Mode

Enter `stopped` when tracking is off, DeviceKey/auth is blocked, authorization is missing/denied/restricted, or the app is backgrounded with only When In Use authorization.

Actions:

- Stop primary standard updates.
- Stop primary significant-change monitoring unless a higher-level recovery path is explicitly maintaining it.
- Stop the secondary frequent manager.
- Stop heading and foreground timers.
- Stop frequent background activity sessions.
- Stop Smart frequent runtime state. Keep a confirmed Smart marker while tracking remains configured so a temporary authorization gap can recover within the inactivity window; explicit tracking, Smart, or DeviceKey shutdown clears it.

No uploads are expected. Stale callbacks after service shutdown still flow through duplicate and stale-callback cleanup.

## Foreground High Accuracy

Enter foreground high accuracy when tracking is active, the app is active, and authorization is Always or When In Use.

Actions:

- Run high-accuracy standard updates on the primary manager.
- Use `kCLLocationAccuracyBestForNavigation`.
- Use `kCLDistanceFilterNone`.
- Keep foreground live timer active.
- Start heading updates when available.
- Keep the background indicator off.
- Stop the secondary frequent manager.
- If authorization is Always, keep the significant-change recovery anchor registered where useful for relaunch/background continuity.

Smart/manual frequent preferences can remain set, but foreground resolver still uses foreground high accuracy. Smart activation, confirmation, inactivity, and watchdog decisions are background-only.

## Standard Background Mode

Enter `backgroundSignificantChange` when tracking is active, authorization is Always, the app is not active, and effective frequent background updates are false.

Actions:

- Stop primary standard updates.
- Start significant-change monitoring.
- Stop the secondary frequent manager.
- Keep background indicator off.
- Keep the Always service session while eligible.
- Maintain the significant-change recovery anchor.

This is the default battery-saving mode and the Smart waiting service mode.

If Smart frequent is enabled and manual frequent is off, standard background also maintains a hidden Smart exit fence when eligible:

```text
tracking enabled
and authorization is Always
and DeviceKey/auth is not blocked
and Smart enabled
and manual frequent off
and Smart runtime waiting
and region monitoring available
and app not active
```

The Smart exit-fence radius is configured independently from the frequent-update distance filter:

```text
min(configuredSmartExitFenceRadius, maximumRegionMonitoringDistance)
```

## Manual Frequent Background Updates

Manual frequent background mode is the explicit user override. It is available after Smart frequent is enabled, and while manual mode is active it ignores Smart activation/deactivation criteria.

Settings:

- Toggle defaults to off.
- Distance filter choices: 100 m default, 50 m, 25 m, 10 m, 5 m.
- Duration choices: 1h, 2h, 3h, 4h default, 12h, 24h, Never.
- Server delivery delay choices: immediately default, every 30 seconds, every minute, every 5 minutes, every 10 minutes.
- Visitor-history check cadence after successful frequent uploads: every update, every minute, every 5 minutes, every 10 minutes default, every 30 minutes, every hour.
- Low-battery auto-disable threshold: 10%, 20%, 30% default, 40%, 50%.

Runtime:

- Starts regular background location updates with the selected distance filter.
- Finite durations store an expiry date and automatically disable frequent mode when due.
- Never-expiring mode schedules a repeating 24-hour reminder while normal tracking is also enabled.
- Finite durations schedule a one-shot expiration notification.
- Expiration is checked on startup, app lifecycle transitions, tracking-mode updates, setting changes, timer expiry, and incoming background locations.
- Manual disable cancels future reminder/expiry notifications. Automatic expiry does not swallow a notification that is already due.
- The DeviceKey recovery/reset snapshot preserves frequent settings.

Core Location actions:

- Keep the primary manager registered for significant-change recovery.
- Run standard background updates on the secondary frequent manager.
- Use nearest-ten-meters accuracy for 50 m or lower distance filters and hundred-meters accuracy for larger filters.
- Enable background updates, disable automatic pausing, show background indicator, and maintain a `CLBackgroundActivitySession`.
- Apply delivery delay and visitor-check cadence settings.

Low-battery behavior:

- Check battery before starting frequent mode and when background updates arrive.
- If battery is at or below threshold, turn off frequent mode, invalidate expiry timer, return to significant-change monitoring, cancel reminder/expiry notifications, and send a low-battery notification explaining current battery, threshold, and fallback to standard mode.
- Smart frequent runtime is also deactivated by the same low-battery check. Any watchdog, restart-recovery, recovery-fence, or accuracy-recovery path that wants an immediate secondary `requestLocation()` must re-check the post-resolution state first, and skips the one-shot if frequent mode is no longer active or the secondary manager delegate is not ready.

UI:

- Advanced Options show localized explanations for threshold, auto-disable duration, delivery mode, and visitor-check interval.
- A red warning explains higher battery use while manual frequent mode is enabled.
- Device lists show a notice when tracking is enabled and frequent background updates are active. The notice opens Advanced Options and shows expiry when finite.

## Smart Frequent Runtime

Smart frequent updates are off by default. They keep standard background mode as the normal state, then temporarily start frequent background updates when movement evidence is strong enough.

Smart settings:

- Smart frequent updates: default off.
- Speed threshold: 2, 5, 10, 15, 20, 30 km/h; default 10 km/h.
- Speed detection: Hybrid or GPS-only; default Hybrid.
- Smart inactivity window: 5, 10, 15, 30 minutes; default 10 minutes.
- Smart exit-fence radius: 300 m, 200 m, 150 m, 100 m, 75 m, 50 m; default 150 m.
- Smart frequent mode-change notifications: default off.

The Smart exit-fence radius intentionally does not offer 25 m or 10 m. Those values are still available for the manual/frequent movement-distance filter, but they are too precise-looking for iOS region monitoring and could set the wrong expectation for Smart wake behavior.

When a moving anchor drifts at least 25 m from the current Smart exit fence, the app asks Core Location to monitor the new region with the same identifier. Core Location replaces the previous region; the app no longer explicitly stops monitoring between those calls. Radius, recenter threshold, and location reporting rules are unchanged. An explicit stop still occurs when Smart tracking becomes ineligible or the fence fires.

Hybrid speed detection uses valid `CLLocation.speed` first and derived speed when GPS speed is invalid. GPS-only ignores derived speed. Activation speeds above 200 km/h are rejected as implausible.

Smart runtime state is primarily in memory. After relaunch, a fresh persisted confirmedActive marker resumes Smart frequent mode if normal tracking is still eligible; stale or ineligible markers fall back to waiting and may emit the restart-recovery deactivation notification. A fresh persisted Smart seed may become the speed reference only if it is newer than the configured inactivity window and passes plausibility checks. Each valid location callback now saves that seed as one complete preferences value instead of eight separate values; previous-build values remain readable, and a malformed new value falls back to a valid previous representation. This changes neither location acceptance nor upload frequency.

The runtime phases are:

```text
waiting -> probing -> confirmedActive -> waiting
```

### Waiting

Waiting uses standard significant-change background tracking and, when eligible, maintains the hidden Smart exit fence. It does not run frequent updates or send active/deactive notifications.

### Activation Evidence

Waiting can switch to probing in background only from:

- Smart exit-fence exit.
- Trusted GPS speed.
- Trusted derived movement in Hybrid mode.

GPS speed evidence requires finite non-negative speed, configured threshold, <= 200 km/h, trusted speed accuracy <= 2 m/s, and no startup guard blocking GPS-only evidence.

Derived movement requires usable current/previous locations, both accuracies <= 300 m, elapsed time between 5 seconds and 30 minutes, derived speed within threshold and <= 200 km/h, and distance at least:

```text
max(frequentDistanceFilter, (currentAccuracy + previousAccuracy) * 1.25)
```

The cold/background startup batch is stricter: GPS speed alone cannot activate Smart unless displacement or region-exit evidence confirms movement.

### Probing

Probing starts frequent background tracking immediately, shows the background indicator, seeds movement anchor, schedules inactivity timer and watchdog, and logs activation diagnostics. It does not send the Smart activation notification yet.

Frequent-background callbacks during probing are upload-preserved but must pass shared accuracy quality gates before updating current location or Smart anchors.

### Confirmation

Probing switches to confirmedActive only when an accepted secondary frequent-background point arrives in background and movement from the Smart anchor reaches:

```text
max(frequentDistanceFilter, max(anchorHorizontalAccuracy, currentHorizontalAccuracy))
```

Confirmation sends exactly one Smart activation notification when mode-change notifications are enabled.

### Confirmed Active

Confirmed active stays in frequent background mode while relevant movement continues within the inactivity window. Relevant movement updates the anchor using the same threshold formula. The inactivity timeout is:

```text
lastRelevantMovementAt + configured inactivity window
```

If frequent callbacks stop, the runtime watchdog treats it as a recovery gap, not proof of stillness.

### Runtime Watchdog

After entering probing, the watchdog checks after 75 seconds and continues after confirmation.

If a processable frequent-background sample arrived within the window, reschedule and reset recovery attempts. If not:

```text
if recovery attempts < 2:
    log smartFrequentRecovery
    reapply background frequent tracking
    reassert CLBackgroundActivitySession
    requestLocation() on secondary manager only if frequent mode is still active
        and the secondary manager delegate can receive update/failure callbacks
    schedule watchdog again
else:
    deactivate to waiting
    reapply standard background tracking
    send deactivation notification only if runtime was confirmed active and notifications are enabled
```

The guarded one-shot request is important because `applyTrackingMode(...)` can legitimately deactivate Smart frequent first, for example when the battery has fallen to the auto-disable threshold. In that case the secondary frequent manager may already have been stopped and detached from its delegate; the recovery path must stay in significant-change mode instead of calling Core Location in an invalid `requestLocation()` state.

Because a normal timer cannot wake an iOS app after suspension, confirmedActive also maintains a Smart recovery exit fence around the latest usable movement anchor and refreshes the persisted runtime marker as relevant movement advances.

### Accuracy Recovery

Smart frequent has an internal accuracy-recovery layer only when the configured frequent distance filter is 100 m.

Eligible when:

- App is in background.
- Smart is enabled.
- Manual frequent is off.
- Smart runtime is probing or confirmedActive.
- Frequent distance filter is 100 m.

Recovery starts when:

```text
horizontalAccuracy >= 1000 m
or two consecutive frequent-background fixes have horizontalAccuracy > 300 m
```

While active:

```text
distanceFilter = 10 m
desiredAccuracy = kCLLocationAccuracyNearestTenMeters
```

Recovery ends after a frequent-background fix with `horizontalAccuracy <= 100 m` or after 120 seconds, then enters a 10-minute cooldown. Coarse fixes can inform diagnostics and recovery but cannot update current location, upload path, Smart seed, speed reference, movement anchor, or exit-fence center.

### Inactivity Timer Recursion Fix

`SmartFrequentBackgroundPolicy` exposes `InactivityTimerAction`:

- `.schedule(Date)` when callback data is fresh and timeout is future.
- `.expired` when callback data is fresh and movement has aged out.
- `.none` when timestamps are missing, window is invalid, or callback gap is stale.

The scheduler no longer calls the handler synchronously for a past date. Stale callback gaps clear `smartFrequentBackgroundNextInactivityTimeoutAt` and leave recovery to the watchdog. This prevents recursion when `lastRelevantMovementAt + inactivityWindow` is in the past but callback data is stale.

For 25 m frequent mode, accuracy acceptance remains:

```text
horizontalAccuracy <= max(configuredFrequentDistanceFilter, 50 m)
```

So 25 m mode accepts up to 50 m accuracy and rejects, for example, a 69.4 m fix.

### Deactivation

Smart returns to waiting when no relevant movement is confirmed within the inactivity window, Smart is turned off, tracking is turned off, manual frequent is turned on, DeviceKey/auth blocks tracking, low battery disables effective frequent mode, or the watchdog exhausts recovery attempts.

Deactivation clears runtime state, stops frequent updates on the next mode application, restores significant-change background tracking where eligible, and recreates the Smart exit fence where eligible.

## Location Acceptance And Upload

Core Location batches are filtered for valid coordinates/timestamps and processed chronologically. Implausibly future-dated, too old, or older-than-current samples are rejected before updating cache, Smart seeds, fence anchors, diagnostics counters, or uploads.

The filters are intentionally layered because not every bad-looking sample should have the same blast radius:

| Stage | Filter | Applies To | If Rejected |
|---|---|---|---|
| Tracking eligibility | Tracking disabled, missing required authorization, or DeviceKey/auth blocked | Core Location service mode | Location services stop or resolve to `stopped`; no upload path is expected. |
| Batch processability | Coordinate latitude/longitude must be finite and valid; timestamp must be finite | Every `didUpdateLocations` batch | Invalid entries are removed before chronological processing; an all-invalid batch is ignored. |
| Sample freshness/order | Timestamp must not be more than 60s in the future, older than 10 minutes, or older than the newest raw/current/Smart reference timestamp | Every processable sample | Sample is skipped before raw state, Smart state, counters, cache, or upload can change. |
| Smart/Frequent state gates | Smart startup guard, activation evidence, accuracy recovery, stale frequent-callback cleanup | Background policy and diagnostics | May change Smart/frequent runtime or suppress stale callbacks, but does not itself make a sample uploadable. |
| Frequent-background accuracy | Background secondary-manager samples require `horizontalAccuracy <= max(configuredFrequentDistanceFilter, 50 m)` | Secondary frequent background callbacks only | Raw diagnostics/recovery can still observe the sample, but `currentLocation`, cache, Smart confirmation, and upload do not update. |
| Shared upload/cache plausibility | Valid horizontal accuracy, max 300m accuracy, short speed-spike rejection, and large-jump confirmation | All accepted-location candidates before cache/upload | Raw state can remain visible, but `currentLocation`, local cache, and server history are not updated until accepted/confirmed. |
| Location Sensitivity | Movement distance or accuracy improvement must meet the selected sensitivity level | Normal accepted-location candidates | Sample is kept out of `currentLocation`, cache, and upload. |
| Frequent sensitivity bypass | Manual frequent or Smart probing/confirmed background callbacks bypass only Location Sensitivity | Secondary frequent background callbacks while frequent runtime is effective | Preserves frequent uploads after earlier quality gates have passed. |
| Upload deduplication | Same timestamp-second and coordinate microdegrees as last submitted sample | Accepted samples only | `currentLocation` and local cache update, but no duplicate `UpdateLocation` payload is queued/sent. |
| Payload validation | Latitude, longitude, accuracy, and timestamp must be finite; accuracy must be non-negative | Final `UpdateLocation` payload build | Upload is skipped as invalid payload; this is a final safety net and should normally be unreachable after earlier filters. |

Raw sample handling and upload/cache acceptance are intentionally separate. `latestRawLocation`, Smart/Frequent recovery, and diagnostics can still observe processable Core Location samples, while `currentLocation`, `DeviceLocationCacheStore`, and `UpdateLocation` require the stricter acceptance path.

Shared upload/cache plausibility rejects:

- invalid, negative, or non-finite horizontal accuracy
- horizontal accuracy above 300 m
- short speed spikes with at least 50 m movement inside 5 seconds and derived speed above 180 km/h, unless trusted GPS speed (`speed <= 220 km/h`, `speedAccuracy <= 2 m/s`) can also support the coordinate displacement

For a short spike to use the trusted-GPS exception, measured distance must be no greater than:

```text
reported speed * elapsed time
+ previous horizontal accuracy
+ current horizontal accuracy
+ speed accuracy * elapsed time
```

Both horizontal accuracy values and speed accuracy must be finite and non-negative. If GPS speed is accurate but the coordinate jump exceeds this combined movement-and-measurement allowance, the spike is rejected. This consistency bound applies only to the existing short-spike window; trusted-GPS handling for long callback-gap jumps is unchanged.

Large jumps after long callback gaps are deferred instead of immediately accepted:

```text
distance from last accepted location >= 500 m
and elapsed time since last accepted location >= 120 s
and GPS speed is not trusted
```

The deferred candidate is not cached or uploaded. A sample with a strictly newer, finite measurement timestamp within 150 m of that candidate confirms the new position and can proceed through the normal acceptance path; a later sample within 150 m of the previous accepted location discards the pending jump as a likely reception anomaly. An equal-timestamp replay cannot confirm the pending candidate. A new unconfirmed large jump replaces the previous pending candidate.

Location Sensitivity normally rejects candidates that moved too little and did not improve accuracy enough. Exception:

```text
if app is not active
and callback source is secondary frequent manager
and (manual frequent enabled OR Smart phase is probing/confirmedActive):
    accept for upload path even when Location Sensitivity thresholds are not met
```

This exception does not bypass invalid-coordinate filtering, stale callback suppression, shared plausibility filtering, large-jump confirmation, frequent-background accuracy quality checks, upload deduplication, delivery delay, visitor cadence, or outbox retry policy.

Location Sensitivity levels map to:

```text
1 -> distance >= 3 m  OR accuracy improvement >= 2 m
2 -> distance >= 5 m  OR accuracy improvement >= 5 m
3 -> distance >= 10 m OR accuracy improvement >= 10 m
4 -> distance >= 25 m OR accuracy improvement >= 20 m
5 -> distance >= 50 m OR accuracy improvement >= 40 m
```

Frequent-background callbacks in background require:

```text
horizontalAccuracy <= max(configuredFrequentDistanceFilter, 50 m)
```

At the default 100 m filter, 28.6 m is accepted and 1414 m is rejected as `locationAcceptance|rejected|accuracyQuality`. The 1414 m value is an example, not a threshold.

Upload deduplication uses:

```text
timestamp seconds + latitude microdegrees + longitude microdegrees
```

Background uploads are wrapped in a short background-task token.

## Bounded Smart Follow-up Fix

While Smart is waiting in background significant-change mode, a fresh primary fix may suggest movement without sufficient activation evidence, or be deferred as an unconfirmed large jump. An eligible trigger can request one extra GPS fix from a dedicated short-lived manager; it does not stop or reconfigure the primary or frequent-background manager, alter the recovery anchor, or start continuous updates.

The request requires enabled and unpaused tracking, Smart enabled, manual Frequent disabled, resolved Always authorization, an unblocked DeviceKey, and battery above the Frequent threshold. It is limited to one in-flight request, a 20-second deadline, and a 60-second cooldown. The trigger must be at most 60 seconds old. Insufficient-evidence triggers additionally require meaningful displacement (at least 25 m and 1.5 times the reported horizontal accuracy), at most 100 m horizontal accuracy, and plausible available speed. Large-jump triggers still pass the existing shared acceptance policy.

Only fixes with a strictly newer measurement timestamp and bounded age are handed to the normal callback pipeline with the distinct `smartFollowUpProbe` source. They do not bypass sample ordering, plausibility, large-jump confirmation, sensitivity, upload deduplication, or Smart activation evidence. They cannot directly confirm Smart runtime; accepted subsequent frequent movement remains required. Timeout, failure, foreground activation, or loss of eligibility cleans up only the extra request and its background-task token. Existing significant-change, region-exit, and frequent recovery paths remain available. iOS delivery of this extra fix is best effort; no route reconstruction or wake-time guarantee is implied. No Core Motion API or additional motion permission is used.

The opt-in `smartFrequentFollowUpProbe` diagnostic event records request and end/failure reasons, deadline and cooldown. It is separate from the requested/configured state snapshots for the two regular managers.

## Retry And Outbox

The app-level retry/outbox architecture is:

- `MiataruRequestExecutor` centralizes retry behavior.
- Reads, writes, and `updateLocation` each retry once with short jittered backoff for transient failures.
- Uncertain `updateLocation` failures are queued in a persistent FIFO outbox rather than dropped.
- The queue sends up to ten consecutive eligible points per request, in FIFO order with their original timestamps. Each request shares the same server, device credentials, effective history setting, and retention. A request ACK removes the matching prefix in one durable write. A missing ACK retains it for retry, which can repeat points if the server already wrote them. Direct sends still send a single point immediately.
- A direct update is written to that same outbox before the network request starts. Its head remains available after process termination and is removed after a successful acknowledgement; later updates stay behind it in FIFO order. On relaunch, an eligible persisted head gets an immediate flush attempt instead of waiting for the one-minute periodic timer.
- Direct submissions and outbox drains share an exclusive send reservation. A new submission arriving while a drain is suspended after removing its last acknowledged head is queued behind that drain; it cannot start an overlapping direct request.
- When one Core Location callback contains several accepted points, the complete chronological batch is persisted in one outbox write before its first network request. A blocked or failed head leaves the newer points durably queued behind it, and a relaunch retries them in order. A single-point callback retains the direct-send path; user-selected delivery delay and current history preference still apply to the batch.
- When an immediate-delivery background location joins an existing outbox and no direct send is already in flight, its protected submission attempts a FIFO flush before returning. The submitted point reports sent only if its own queued item was acknowledged; a failed or delayed head remains in the outbox. Foreground submissions retain the deferred drain, and user-selected delivery delays remain in force.
- If the outbox is temporarily unreadable, the existing file is preserved and submissions report a storage failure instead of claiming that a location was durably queued. Later access reloads the original FIFO. If its bytes can be read but cannot be decoded, the file is retained under a separate name in App Support and a fresh active outbox allows new updates to continue.
- Location diagnostic contexts include the measurement timestamp as finite epoch seconds beside the existing rounded ISO timestamp. Outbox acknowledgement records include enqueue-to-acknowledgement age and measurement-to-acknowledgement age when the payload timestamp parses as finite epoch seconds; the payload timestamp itself is whole-second precision.
- Clear auth/DeviceKey failures remain non-retryable and keep existing auth blocking behavior.

Outbox cases include transient network failures, retryable HTTP status responses, decoding errors, and invalid responses without a clear 401/403 auth context.

Outbox items preserve original location metadata. Delayed frequent delivery stores an `availableAfter` timestamp. Periodic, network-recovery, and app-activation flushes respect that timestamp; explicit manual/server-change flushes may drain immediately. Flushed items preserve the stored visitor-check interval.

User behavior:

- Upload errors that are probably transient are not shown as immediate destructive failures.
- Updates can be retried later without rewriting their original metadata.
- DeviceKey/auth failures still require user recovery.
- Only direct or flushed own-location updates that were accepted by the server post `.didSendOwnLocationUpdate` and count as confirmed health-reminder activity. Queued and failed sends do not reset the health-reminder clock.

## Background Recovery And Reboot Hardening

The recovery architecture separates concerns:

- The primary manager handles foreground high-accuracy updates and keeps significant-change monitoring registered for background relaunch.
- A secondary manager runs frequent background `startUpdatingLocation()` while the primary significant-change monitor remains registered.

Launch hardening:

- `AppDelegate` restores tracking in `application(_:willFinishLaunchingWithOptions:)` for location launches.
- The same recovery check remains in `didFinishLaunchingWithOptions`, deduped per launch.
- A background location launch retains its forced background tracking mode until the app really enters the foreground. Location callbacks, Smart fences and watchdogs, and upload delivery use that same effective state even if UIKit briefly reports active.
- Authorization callbacks reconcile against the primary manager's current status. A transient denied/restricted status stops services while preserving the saved tracking choice; restored authorization restarts monitoring.
- Location permission prompts wait for an actual active foreground session. A background location relaunch leaves a missing or When In Use authorization request pending for the next foreground activation instead of spending its one-time Always request in the background.
- A confirmed Smart runtime marker is read without removing it. If Always authorization is temporarily unavailable, the marker remains recoverable until its inactivity window expires.
- If a primary background callback contains stale cached or excessively coarse locations and no fresh location within the shared 300 m accuracy limit, the app keeps the Smart startup guard and requests a fresh primary fix. Both triggers share a 60-second retry throttle and a background execution window of up to 20 seconds. Each fix still passes the existing plausibility and upload rules.
- A Smart fence exit delivered before saved settings or authorization are ready is retained in memory and handled once after startup reconciliation if it is still at most 60 seconds old. Replay passes the normal Smart eligibility checks, including tracking pause, Always authorization and battery state.
- A background Core Location callback starts its background task before asynchronous processing begins and holds it through the resulting upload submissions. Uploads also keep their own background-task protection.
- `authorizedWhenInUse` is foreground-only; background recovery requires Always authorization.
- The persisted own Device ID is never replaced merely because its file cannot be read during a cold launch. The app keeps location monitoring armed, defers uploads and own-device cache writes while the identity is unavailable, and retries the same identity on a later callback. A newly generated ID becomes active only after its file write succeeds.
- A launch before the first unlock leaves already registered Core Location services and Smart recovery state untouched while saved preferences may be unreadable. It does not mark settings migrations complete from temporary defaults, stop the significant-change recovery anchor, or process a location callback against an unknown tracking choice. The first protected-data-available callback loads saved tracking and DeviceKey block state, restores the original manual Frequent expiry, applies deferred migrations, reconciles monitoring and timers according to the saved choice, and retries pending outbox delivery. Queued preference events are checked against the latest value before changing tracking state. Known-device and widget data are not rewritten from an unavailable identity, and startup cleanup does not prune stores during that protected launch.

Session hardening:

- Active Always-authorized tracking holds an Always `CLServiceSession`.
- Frequent background mode additionally holds a `CLBackgroundActivitySession`.
- Sessions stop when tracking stops, authorization is lost, DeviceKey blocks tracking, frequent mode is disabled/expired, or low battery disables it.
- An eligible primary significant-change callback reasserts frequent standard updates when manual frequent or Smart runtime is active, including after a cold background relaunch.
- In standard significant-change mode, a background primary callback reasserts significant-change monitoring again.
- The secondary frequent manager is stopped defensively when frequent mode is inactive.

iOS boundaries:

- User force-quit still prevents background relaunch until the user opens the app.
- When In Use authorization is not reboot-capable background tracking.
- Simulator reboot is not a reliable proof of significant-change relaunch.
- iOS may defer or coalesce significant-change delivery based on movement, radio state, power, and scheduling.
- Files with the default until-first-unlock protection cannot be read before the first unlock after reboot. Location callbacks received before that unlock may not be durably reportable from protected storage. Reconciliation after unlock improves recovery, but does not make iOS deliver a location event on a fixed schedule.

## Diagnostics And Re-Arm

`LocationDiagnosticsLogStore` owns an opt-in persisted diagnostics buffer:

- Setting key: `location_diagnostics_logging_enabled`, default false.
- JSON in Application Support.
- Ring buffer capped at 2500 entries, with up to 250 coalesced event summaries.
- UI shows newest 20 entries.
- Export includes the full buffer, metadata, and whether logging is enabled at export time.
- Export metadata adds the runtime OS version and, when available, the SDK name. Both fields are optional when decoding older exports.
- Disabling logging keeps old entries until the user clears them.
- A cold launch before protected storage is available does not replace an unreadable prior log with an empty one or create a replacement diagnostics source ID. New events wait in memory and merge with the prior entries and coalesced counts after protected data becomes available. Export fails while that earlier history is still unreadable, instead of presenting an incomplete diagnostic record. After the first unlock, until-first-unlock files remain writable during later screen locks, so diagnostics can persist during normal locked background tracking.

### Smart fence-exit consistency diagnostics

When the existing opt-in diagnostics log is enabled, each accepted Smart activation or recovery fence exit captures the exited region's center, actual radius, trigger time, and trigger reason in memory. The first processable real fix from either location manager with finite horizontal accuracy from 0 through 25 m and a timestamp between the trigger and evaluation time decides the check. Invalid, old, future, and coarse fixes leave it pending. Batches retain their chronological processing order; the synthetic activation location is excluded.

Within 120 seconds, a fix at most 30 m from the captured center produces one `smartFrequentExitFenceConsistency|inconsistent` warning only if distance plus horizontal accuracy is strictly smaller than the actual radius. This uses the triggered radius rather than assuming 75 m. The first qualifying fix consumes the check even if there is no contradiction. After more than 120 seconds, existing events discard the check silently; no timer or additional location request is scheduled. A new accepted exit replaces the check. Recentering does not change its captured center; tracking stop, lost Smart eligibility, or disabled diagnostics discard it. Pending checks do not survive relaunch.

The warning includes reason, trigger/fix timestamps, evaluation delay, radius, distance, accuracy, and sample source, with no added coordinates or DeviceKeys. It requests immediate log persistence under the existing protected-storage rules; unavailable storage can still leave evidence only in memory. It is a separate log event, not an addition to persisted forensic state or later gap-event context. A return to the region can also explain the contradiction. No warning on timeout means no conclusion, and this check cannot prove GPS failure or process termination.

Authority: this check only observes and records diagnostics. It never starts, stops, delays, or repairs tracking, changes location acceptance, or submits uploads. V1 uses no Core Motion APIs and requests no additional permission.

Entries include ID, timestamp, level, event, summary, result, reason, checks, and context. The log records location/tracking decisions only, not generic UI/map/device-cache logs.

### Core Location service-state snapshots

When diagnostics are enabled, a post-application `locationServiceState` snapshot records the requested primary/secondary update and recovery-anchor state, manager property readbacks, controller-held service-session objects, process-local session transition IDs/counts, and expected-versus-observed consistency. The inactive secondary manager’s automatic-pause readback remains informational because Core Location can normalize it after stop; active-mode pause configuration still participates in consistency checks. Consistent snapshots are coalesced and sampled; a mismatch is written immediately. These fields describe app requests and observable manager configuration, not proof that iOS is actively receiving GPS callbacks or showing the system location indicator. A full tracking stop explicitly clears the primary manager's background-update permission and records the resulting state; this cleanup is not a confirmed fix for a system location arrow that remains visible.

When diagnostics are enabled, `locationPowerSample` records the expected tracking mode, app state, battery-monitoring state, battery percentage when available, charging state, Low Power Mode, and counts of location callbacks, accepted locations, and acknowledged uploads (including delayed/outbox delivery) since the previous sample. Switching diagnostics on in the triple-tap settings panel applies synchronously, enables battery monitoring, and writes an immediate baseline. Further samples are written on background restoration, foreground opening, mode changes, and at most once per 30 minutes when existing location callbacks arrive. The location manager already enables battery monitoring for upload data and the frequent-tracking battery threshold; turning diagnostics off leaves that monitoring in place. Readings that iOS cannot provide remain `unknown`. Samples are persisted immediately when storage is available; before the first unlock, they remain in memory and can be lost if iOS terminates the process before storage becomes available. Sampling schedules no timer, requests no extra location, and never wakes the app on its own. A quiet suspended period is observable only at the next launch, foreground opening, or location callback. Activity counters restart after process relaunch. Battery percentages are device-wide and cannot attribute drain to Miataru alone; charging and Low Power Mode must be considered when comparing intervals. The legacy `directUploadAcknowledgementsSincePreviousSample` field now counts all acknowledgements, including later outbox delivery, through one notification path. The persisted last-background-upload time advances when an acknowledgement arrives in the background; `locationUpload|flushed` remains the separate coalesced replay count.

`frequentBackgroundAutoDisable` is written immediately when the manual Frequent duration expires, including during settings restoration after a cold launch, or the effective Frequent mode is disabled at the configured battery threshold. Duration entries include the configured expiry and evaluation time. Battery entries include the observed percentage, threshold, and whether manual Frequent or Smart runtime was active just before deactivation. These entries identify an intentional mode change; they do not assert that iOS delivered subsequent significant-change callbacks.

`locationIdentity` and `locationUpload` with result `deferred` identify accepted callbacks that could not be attributed to a readable, durable own Device ID. They record protected-data availability without logging the ID. A later callback can retry the original identity; these entries alone do not prove that an upload was eventually accepted.

Privacy:

- Latitude/longitude rounded to four decimal places.
- Accuracy, speed, distance stored numerically.
- DeviceKey and exact coordinates are not logged.
- Power samples add no coordinates, DeviceKey, or server URL.
- Disabled logging exits cheaply through autoclosure-based context construction.

Significant-change re-arm:

- Runs once per app version/build after normal launch restore.
- Requires tracking enabled, Always authorization, no DeviceKey block, and no previous attempt for the current build.
- On success, enables background updates, stop/starts significant-change monitoring, resets the recovery-anchor flag, and persists attempted status.
- On failure, stores skipped status with reason.

## UI, Notifications, And Sounds

Location Tracking Details distinguishes foreground/live, significant-change, Smart waiting, Smart frequent active, and manual frequent active. It shows Smart diagnostics such as activation reason, last relevant movement, and next inactivity timeout.

Mode counters persist separately for foreground/live, standard background, Smart frequent, and manual frequent updates, and reset together after 24 hours.

Frequent-background notifications:

- 24-hour reminder for never-expiring manual frequent mode.
- One-shot expiration notification for finite manual duration.
- Low-battery auto-disable notification.
- Optional Smart frequent mode-change notifications.
- Location tracking health reminder when normal location tracking is enabled but Miataru has not been foregrounded and no own-location update has been successfully sent within the configured interval.

Location tracking health reminder:

- Notification type: `location_tracking_health_reminder`.
- Settings key: `location_tracking_health_reminder_interval_days`.
- Interval choices: 5 days default, 7 days, 14 days, 30 days.
- Confirmed activity is either app launch/foreground activation while tracking is enabled or `.didSendOwnLocationUpdate`.
- Confirmed activity stores `lastConfirmedActivityDate` and schedules one non-repeating notification for `lastConfirmedActivityDate + interval`.
- Changing the interval refreshes the pending notification from the persisted confirmed activity date rather than treating the settings change as new activity.
- Tracking disabled cancels pending and delivered health reminders and does not request notification permission.
- Notification permission is checked only when tracking is enabled and the service is about to schedule the reminder. If permission is `.notDetermined`, Miataru requests alert/sound permission; if denied, it cancels pending and delivered health reminders.
- Tapping the notification uses default iOS behavior and only opens Miataru; it is intentionally not routed to Advanced Options.

Smart mode-change notifications are sent only when enabled by the user and notification permission is granted. They fire when Smart activates after detected movement, deactivates after inactivity, or returns to standard after watchdog exhaustion. Manual overrides, disabling Smart, and low-battery auto-disable do not send Smart mode-change notifications.

Frequent-background reminder, expiration, low-battery, and Smart mode-change notification taps route to Advanced Options. The location tracking health reminder does not.

Custom notification sounds:

- Smart frequent activated: `confirm.caf`
- Smart frequent deactivated/paused: `cancel.caf`
- Unknown visitor alert: `confirm.caf`
- Frequent reminder, expiry, low-battery, and location tracking health reminder notifications keep the default iOS sound.

`MiataruNotificationSounds` centralizes the sound names. The CAF files are copied to the app bundle root so iOS can resolve them by file name.

## LocationManager Boundaries

`LocationManager.swift` remains the ObservableObject facade for published state, lifecycle hooks, permission entry points, tracking start/stop methods, navigation sessions, and delegate glue.

Extracted or supporting components:

- `LocationManager+Types.swift`: UI-facing nested names, constants, and typealiases.
- `LocationManager+PolicyCompatibility.swift`: stable static wrappers for existing tests/call sites.
- `LocationTrackingPolicy`: service mode decisions.
- `SmartFrequentBackgroundPolicy`: Smart runtime decisions.
- `LocationSamplePolicy`: sample acceptance and ordering.
- `LocationBackgroundForensics`: deterministic background gap decisions.
- `LocationBackgroundForensicsRecorder`: persisted forensics, significant-change re-arm status, background-gap and recovery-burst logs, Smart activation/deactivation timestamps, and related defaults.
- `CoreLocationServiceController`: primary/frequent managers, activity type, indicators, sessions, recovery-anchor state, frequent update state, and stale frequent-callback cleanup.
- `LocationUpdateUploadService`: upload payload and background-task handling.
- `LocationUpdateMetricsStore`: 24-hour counter persistence.
- `HeadingSmoother`: heading/course smoothing.

Preserved compatibility:

- `LocationManager.shared`
- Published properties used by SwiftUI
- nested names such as `LocationManager.ServerUpdateStatus`
- static policy wrapper methods
- existing `UserDefaults` keys
- notification names and lifecycle entry points

Deferred extraction: `SmartFrequentRuntimeController` remains a good future split but touches published diagnostics, timers, notifications, anchors, frequent callbacks, and tracking-mode application.

## Validation History

Validation across the consolidated work included:

- `./miataru/scripts/test-unit.sh`
- `./miataru/scripts/test-unit.sh -only-testing:miataruTests/SettingsConfigurationTests`
- `./miataru/scripts/test-unit.sh -only-testing:miataruTests/FrequentBackgroundTrackingReminderServiceTests`
- `xcodebuild` builds for app and simulator destinations
- focused `SettingsConfigurationTests`
- focused `LocationTrackingPolicyTests`
- focused `SmartFrequentBackgroundPolicyTests`
- focused `LocationSamplePolicyTests`
- focused `LocationBackgroundForensicsTests`
- focused `LocationUpdateMetricsStoreTests`
- `python3 -m json.tool miataru/miataru/Assets/Localization/LocationTracking.xcstrings`
- `plutil -lint "miataru/miataru/SettingsManagers/App Settings/Settings.bundle/Root.plist"`
- `git diff --check`

Coverage included defaults, Settings.bundle parity, migration, Smart prerequisite normalization, localization completeness, stale/new string-catalog detection, Hybrid/GPS-only speed detection, startup gating, implausible-speed rejection, activation/deactivation policy, manual override behavior, shared frequent interval behavior, persisted counters, Smart notifications, location tracking health-reminder scheduling and permission timing, threshold normalization, persisted seeds, chronological batch processing, exit-fence behavior, accuracy recovery, inactivity timer action behavior, diagnostics export privacy, re-arm eligibility, same-build suppression, and outbox defaults.

Manual real-device validation remains required for exact background cadence and reboot relaunch behavior.
