# Documentation Map

This directory is the canonical project documentation root. Do not add new project documentation under `miataru/documentation/`.

The current structure favors living topic references over many small dated notes. Older notes that covered the same topic have been coalesced into the topic documents below, with their source filenames retained inside each consolidated document for traceability.

## Canonical Living Documents

- `../README.md` - project overview, current app state, architecture, build/test entry points
- `../miataru/PROJECT_OVERVIEW.md` - architecture and domain overview for development context
- `../miataru/APP_FEATURES.md` - user/developer feature guide
- `../miataru/DEVELOPMENT.md` - local development, testing, debugging, and implementation rules
- [App Store copy source and screenshot guidance](../miataru/APP_STORE_DESCRIPTION.md)
- [Copy-ready English App Store fields](app-store/en.md) with links to the other nine locale files
- `../miataru/CHANGELOG.md` - release notes by marketing version
- `../3rd party licenses.md` - dependency license summary
- `../miataru/Libraries/MiataruClientSwift/README.md` - local Miataru API client usage

## Consolidated Topic References

- `app-intents-current-shortcuts-and-manual-validation.md` - current Siri/Shortcuts implementation, service boundaries, privacy rules, App Intents test coverage, and manual validation.
- `Intent-Sprint/` - separate iOS 26 schema-readiness roadmap for App Intents, Entity/Intent Schemas, IndexedEntity/Spotlight, IntentValueQuery, View Annotations, and AppIntentsTesting.
- `Places-Sprint/` - future Places UI/UX concept, requirements, privacy rules, and watch-planning notes.
- `location-tracking-smart-frequent-background.md` - tracking resolver, foreground/background modes, manual frequent updates, Smart frequent runtime, diagnostics, retry/outbox behavior, notification sounds, and LocationManager modularization.
- `navigation-routing-and-mutual-navigation.md` - route camera behavior, heading refresh, mutual navigation UI, live ETA, compact arrival state, route ghost stabilization, and focused navigation.
- `device-history-cache-map-and-analysis.md` - history loading, cache refresh, user camera priority, and compact speed/altitude analysis.
- `device-security-devicekey-and-allowed-list.md` - DeviceKey recovery, emergency reset, security status, Allowed Device List read/sync behavior, onboarding DeviceKey flow, and location-permission touchpoints.
- `unknown-visitors-alerts-and-history.md` - unknown visitor alerts, filtering, enrichment, allowed-list handoff, add-device locking, case preservation, visitor-history refresh, and slogan display.
- `known-device-access-history-storage-limits.md` - per-device known VisitorHistory access logging limits, 60-minute summary windows, storage bounds, and cleanup triggers.
- `device-list-cache-slogans-and-settings.md` - device-list refresh behavior, central location/slogan cache ingest, DeviceID/name ambiguity, slogan cleansing, and settings refactor.
- `persistent-data-cleanup-and-widgets.md` - app-owned cache cleanup, widget device selection, widget/app cache synchronization, and related validation.

## Process and Graph

- [Repository agent rules](../AGENTS.md) and [Miataru rules](../miataru/AGENTS.md) define scoped work, opt-in team routing, build increments, and release evidence.
- [Verification map](../miataru/scripts/verification-map.json), [verification runner](../miataru/scripts/verify.py), and [metadata preflight](../miataru/scripts/verify-metadata.py) define the executable gates.
- [Release workflow](release-workflow.md) defines the checked-commit, optional physical-iPhone, archive, signing/dSYM, upload, and Apple-processing evidence boundaries.
- [SwiftProjectGraph](../tools/SwiftProjectGraph/README.md) is the local source/document navigation index; [installation and refresh](../tools/SwiftProjectGraph/INSTALL.md) explain its lifecycle.

## Test Documentation

- `test-katalog.md` - active unit/UI/screenshot test inventory.
- `test-gap-matrix.md` - risk-based coverage and backlog matrix.
- `screenshot-test-workflow.md` - deterministic screenshot capture workflow.
- `test-build-repair-report-2026-02-27.md` - historical report for test wiring repair.

When tests change, update `test-katalog.md` and `test-gap-matrix.md` together.

## Standalone Historical Notes And Audits

These records are still useful but are not broad enough to merge into a topic reference yet:

- `audits/documentation-audit-2026-05-22.md` - audit of previous documentation placement and maintenance risks.
- `rotation-lock-deprecation-fix-2026-03-03.md` - rotation lock deprecation fix note.
- `settings-advanced-options-hitbox-2026-06-11.md` - Advanced Options hitbox bug fix note.
- `audits/ipad-iphone-audit-2026-03-04.md` - iPad/iPhone parity audit.

## Complete Inventory and Historical Plans

[Documentation inventory](DOCUMENTATION_INVENTORY.md) explains the status and review boundaries. The [file-by-file TSV](DOCUMENTATION_INVENTORY.tsv) records every versioned or newly added document, including third-party documents and historical `.specstory` records. Historical records are retained as evidence; active requirements and flows do not require creating chat histories.

The following 30 Cursor plans are historical proposals. Their headings describe the original plan, while Current behavior is determined by app code and the living topic references above.

| Plan | Status |
|---|---|
| [Test-Neustrukturierung mit dedizierten Schemes und Screenshot-Suite (seriell, 1 Simulator)](<../miataru/.cursor/plans/2026-03-01 Test Screenshot Automation Plan.md>) | historisch |
| [Miataru API Retry/Resilience Plan (ohne Änderungen an MiataruClientSwift)](<../miataru/.cursor/plans/2026-03-04_miataru_api_retry_strategy_no_client_changes.plan.md>) | historisch |
| [Allowed Device List Feature — Implementation Plan](<../miataru/.cursor/plans/Allowed Device List Feature-concept.md>) | historisch |
| [allowed device list feature 032669d5.plan](<../miataru/.cursor/plans/allowed_device_list_feature_032669d5.plan.md>) | historisch |
| [Animated polyline on navigation route (full route)](<../miataru/.cursor/plans/animated_route_in_navigate_mode_71f7d07a.plan.md>) | historisch |
| [Deduplicate Device Location Refresh Pipeline](<../miataru/.cursor/plans/deduplicate_device_location_refresh_c34cc28a.plan.md>) | historisch |
| [DeviceKey Authentication Plan](<../miataru/.cursor/plans/devicekey_auth_flow_aec977ce.plan.md>) | historisch |
| [devicekey usage audit 5be4fa9c.plan](<../miataru/.cursor/plans/devicekey_usage_audit_5be4fa9c.plan.md>) | historisch |
| [Device Tap Nearby Sheet Analysis](<../miataru/.cursor/plans/devicetapnearbysheetdiagnosis_a66a9859.plan.md>) | historisch |
| [Fix DeviceHistoryMapView Zoom and Data Retrieval](<../miataru/.cursor/plans/fix_devicehistorymapview_zoom_and_data_retrieval_a5ed1d34.plan.md>) | historisch |
| [Incorporate](<../miataru/.cursor/plans/ghostspeedincorporation_5201c16a.plan.md>) | historisch |
| [history map refactor 9ad9659b.plan](<../miataru/.cursor/plans/history-map-refactor_9ad9659b.plan.md>) | historisch |
| [implement getvisitorhistory api 6b929d34.plan](<../miataru/.cursor/plans/implement_getvisitorhistory_api_6b929d34.plan.md>) | historisch |
| [improve map tapability d170647b.plan](<../miataru/.cursor/plans/improve_map_tapability_d170647b.plan.md>) | historisch |
| [Low Power Mode Gating Plan](<../miataru/.cursor/plans/low-power-gate-effects_980105a3.plan.md>) | historisch |
| [macos native support 2a05c700.plan](<../miataru/.cursor/plans/macos_native_support_2a05c700.plan.md>) | historisch |
| [Merge Groups Into Devices](<../miataru/.cursor/plans/merge_groups_into_devices_5173d21e.plan.md>) | historisch |
| [miataru ios widgets be2ab38b.plan](<../miataru/.cursor/plans/miataru_ios_widgets_be2ab38b.plan.md>) | historisch |
| [mutual navigation and visitor history 0bbbadc5.plan](<../miataru/.cursor/plans/mutual_navigation_and_visitor_history_0bbbadc5.plan.md>) | historisch |
| [Mutual Navigation Sound Cues](<../miataru/.cursor/plans/mutual_navigation_sounds_7835d78c.plan.md>) | historisch |
| [navigation overlay mode a06f0fbb.plan](<../miataru/.cursor/plans/navigation_overlay_mode_a06f0fbb.plan.md>) | historisch |
| [Implementation Plan: Periodic Location Updates](<../miataru/.cursor/plans/periodic_location_updates_fa95e72d.plan.md>) | historisch |
| [Playback respects manual zoom (history map)](<../miataru/.cursor/plans/playback_respects_manual_zoom_7fac64f4.plan.md>) | historisch |
| [Post-Update Onboarding Replay](<../miataru/.cursor/plans/post_update_onboarding_15483174.plan.md>) | historisch |
| [reverse navigation double tap mode 241b4efc.plan](<../miataru/.cursor/plans/reverse_navigation_double-tap_mode_241b4efc.plan.md>) | historisch |
| [route request optimization 8e204d1a.plan](<../miataru/.cursor/plans/route_request_optimization_8e204d1a.plan.md>) | historisch |
| [Improve Timeline Scrub Performance](<../miataru/.cursor/plans/timeline_scrub_performance_2824e1c0.plan.md>) | historisch |
| [Turn Feedback Cues Plan](<../miataru/.cursor/plans/turn_feedback_cues_5fce8e08.plan.md>) | historisch |
| [visitor log inline b90777eb.plan](<../miataru/.cursor/plans/visitor-log-inline_b90777eb.plan.md>) | historisch |
| [Visitor History Auto-Refresh Plan](<../miataru/.cursor/plans/visitorhistoryautorefresh_9a355328.plan.md>) | historisch |

## Maintenance Rules

- Keep `documentation/` as the single documentation root for project topic references; root and `miataru/` retain their living overview and development entry points.
- Keep `Intent-Sprint/` separate from the current App Intents implementation reference.
- Prefer updating a consolidated topic reference when a change extends an existing topic.
- Add a new dated note only for one-off investigations or fixes that do not clearly belong to an existing topic.
- When a dated note becomes part of a broader topic, merge its information into the relevant topic document, retain the source filename in "Source Notes Consolidated", then remove the superseded note.

## Current Project Facts

- Current development checkout: `3.6.3` build `3` (app and widget). Pending location updates are delivered in FIFO requests of up to ten points. [Location tracking and outbox](location-tracking-smart-frequent-background.md#retry-and-outbox)
- App Store Connect accepted Miataru 3.6.3 build 3 for TestFlight on 2026-11-23 at 15:22:11 CET. Commit `364f1fbb` passed the clean release gate with 429 tests (417 Unit and 12 serial UI), with no failures or skips. Archive and export verification checked app and widget metadata, arm64, distribution signing, matching dSYMs, and all 242 LocationTracking entries in ten languages. Apple processing had started at acknowledgement. TestFlight availability remains unconfirmed. Local release record is `miataru/artifacts/releases/release-3.6.3-3-state.json`.
- App Store Connect accepted Miataru 3.6.3 build 2 for TestFlight on 2026-11-23 05:35:04 CET. Commit `5c42473c` passed the clean release gate with 429 tests (417 Unit and 12 serial UI), with no failures or skips. Archive and export verification checked matching app and widget metadata, arm64, signing, and dSYMs. Apple processing had started at acknowledgement. TestFlight availability remains unconfirmed. Local release record is `miataru/artifacts/releases/release-3.6.3-2-state.json`.
- App Store Connect accepted the 3.6.3 build 1 upload for TestFlight on 2026-11-23 05:00:44 CET. Source commit `c29356f7` passed the full release gate from a clean checkout (416 Unit, 12 serial UI, 0 skipped). Archive and export checks verified matching app and widget versions, arm64, signing, and dSYMs. Apple processing had started at acknowledgement. TestFlight availability remains unconfirmed. Local release record is `miataru/artifacts/releases/release-3.6.3-1-state.json`.
- Historical 3.6.2 Build 4. Full `release` gate: 426 tests passed (414 Unit + 12 UI; 0 skipped or failed). Only documentation verification text was updated after the gate. Archive and App Store distribution export verified for app/widget 3.6.2/4: arm64, signing, get-task-allow=false in the export, and matching dSYMs. App Store Connect accepted the upload on 2026-11-15 00:48:51 CET. Apple processing started; completion and TestFlight availability remain unconfirmed. No App Review submission was requested. Release evidence: `miataru/artifacts/releases/release-3.6.2-4-state.json`. Evidence: `miataru/artifacts/verification/build-3.6.2-4-release-status.json`.
- Historical 3.6.2 Build 3: Tested source commit `cfb7f1db25667508b5304f9e68264408b14d3c93` passed the full release lane with 424 tests (412 Unit + 12 UI; 0 skipped or failed); the committed tree matches the tested input. The archive and App Store distribution export passed app/widget metadata, arm64, signing, entitlement, and matching dSYM checks. App Store Connect accepted the upload on 2026-11-13 18:57:32 CET. Apple processing completion and TestFlight availability remain unconfirmed. No App Review submission was requested. The local App Store copy is not confirmed as live. Retained local evidence: `miataru/artifacts/releases/release-3.6.2-3-state.json`.
- Historical 3.6.2 Build 2: Tested source commit `71d4de7a23b60c76fc12d2fae09fbacb9f8d459b` passed the full release lane with 421 tests (409 Unit + 12 UI; 0 skipped or failed); the committed tree matches the tested input. The archive and App Store distribution export passed app/widget metadata, arm64, signing, entitlement, and matching dSYM checks. App Store Connect accepted the upload on 2026-11-13 03:37:23 CET. Apple processing completion and TestFlight availability remain unconfirmed. No App Review submission was requested. The local App Store copy is not confirmed as live. Retained local evidence: `miataru/artifacts/releases/release-3.6.2-2-state.json`.
- Historical 3.6 Build 19 tested distribution source commit: `670dd30625fbf2b5b16a3fc0da28927c11b39d26`; implementation commit: `d746e963`.
- Build 19 verification: full post-commit release lane passed with 417 tests (405 Unit + 12 UI), 0 skipped and 0 failures. Status fingerprint: `982ec9e9adb809ff`. Result bundles: `miataru/artifacts/verification/unit-20261004T114529Z-39448.xcresult` and `miataru/artifacts/verification/ui-20261004T114652Z-39448.xcresult`.
- Build 19 archive: `miataru/artifacts/releases/miataru-3.6-19.xcarchive`; app and widget are 3.6/19 for arm64 with valid signatures and matching dSYMs. App dSYM UUID: `10DC580D-DBB8-36E1-9A37-338FFA79D37D`; widget dSYM UUID: `3262A5B1-157B-35D1-BCAB-921C84C94B27`. The exported IPA, `miataru/artifacts/releases/export-3.6-19/miataru.ipa`, is Apple Distribution-signed with `get-task-allow=false` for app and widget. Logs: `miataru/artifacts/releases/archive-3.6-19.log`, `export-3.6-19.log`, and `upload-3.6-19.log`.
- App Store Connect accepted Build 19 on 2026-10-04 13:55:45 CEST; upload log reports `Upload succeeded` / `Uploaded miataru`, and the archive distribution record has `uploadedBuildNumber=19`. Xcode reported that processing had started; completion, TestFlight availability, App Review, and store availability remain unconfirmed. Local What's New copy is updated in all ten locales; live transfer is unconfirmed. Retained release evidence: `miataru/artifacts/releases/release-3.6-19-state.json`.
- Previous Build 18 verification: the full release lane passed with 413 tests (401 Unit + 12 UI), 0 skipped and 0 failures. Status fingerprint: `b84bf83c606b03d0`. Result bundles: `miataru/artifacts/verification/unit-20260930T184434Z-25004.xcresult` and `miataru/artifacts/verification/ui-20260930T184548Z-25004.xcresult`.
- Previous tested input: Build 17 commit `8d54f3e0` passed the release lane with 409 tests (397 Unit + 12 UI), 0 skipped and 0 failures. Result bundles: `miataru/artifacts/verification/unit-20260930T170900Z-79381.xcresult` and `miataru/artifacts/verification/ui-20260930T172010Z-79381.xcresult`.
- Historical Build 17 archive (2026-09-30 19:28 CEST): `miataru/artifacts/releases/miataru-3.6-17.xcarchive`, with log `miataru/artifacts/releases/archive-3.6-17.log`; app and widget metadata are 3.6/17 for arm64, and their dSYM UUIDs match. Its IPA was exported at 19:30 CEST and distribution-signed: `miataru/artifacts/releases/export-3.6-17/miataru.ipa`, with log `miataru/artifacts/releases/export-3.6-17.log`.
- Previous Build 18 archive: `miataru/artifacts/releases/miataru-3.6-18.xcarchive`; app and widget metadata are 3.6/18 for arm64. App dSYM UUID: `8CEDC277-33E0-3334-9012-4C32A4875C6A`; widget dSYM UUID: `84637DF7-0F03-38BE-8A26-086676A86225`. The exported, Apple Distribution-signed IPA is `miataru/artifacts/releases/export-3.6-18/miataru.ipa`. Archive and export logs are `miataru/artifacts/releases/archive-3.6-18.log` and `miataru/artifacts/releases/export-3.6-18.log`.
- App Store Connect accepted Build 18 on 2026-09-30 at 20:59:29 CEST. `miataru/artifacts/releases/upload-3.6-18.log` reports `Upload succeeded` / `Uploaded miataru`, and the archive distribution record shows `uploadedBuildNumber=18`. Apple processing, TestFlight availability, App Review, and store availability are separate and unconfirmed. The local App Store copy is not evidence that its fields were transferred live. Build 17's 19:34 CEST accepted upload remains historical evidence.
- iOS deployment target: `18.6`
- Platforms: iPhone and iPad app target plus WidgetKit extension
- Locales: `da`, `de`, `en`, `es`, `fi`, `fr`, `it`, `ja`, `nl`, `zh-Hans`
- Primary current domains: DeviceKey, allowed-device list, unknown visitors, widgets, App Intents/Siri/Shortcuts, navigation, device history analytics, Smart/manual frequent background tracking, string-catalog QA, update outbox, cache cleanup, and active test automation
