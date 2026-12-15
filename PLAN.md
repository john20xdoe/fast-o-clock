# Fast O'Clock — Development Plan

## Completed Milestones
- [x] **MVP & UI/UX Foundations** — SQLite + SharedPreferences storage, `FastingScreen`, `SettingsScreen`, `FastEditorSheet`, local JSON backup/restore, dynamic color, `Lexend`/`IBMPlexSans` typography, `design/PRIVACY_POLICY.md`.
- [x] **Timeline & Performance Redesign (Phase 1 + Round 2)** — Isolated 1 Hz `clockTick` notifier + local midnight rollover, `Selector`-scoped `MaterialApp`, memoized `TimelineSnapshot` stats, unit/widget tests.
- [x] **Phase 2 — Timeline Calendar, Spine, Editor Declutter & Bedtime** (`b1beff5`..`5ffb4e8`) — DB `v1→v2` (`isClean`, `endReason`), `Typical Bedtime` setting, Backup schema `v2` (backward-compatible `v1` import), month `TimelineCalendar` (Sun–Sat, all-time KPIs) + spine timeline (removed `timeline_chart.dart`), decluttered `FastEditorSheet`, idle eating-window ring fix, Android notification manifest receivers, `TumblerDateTimePicker` alignment, and test suite updates.

---

## Sprint 3 — Android 17 Stability & Notifications (Draft — Collecting Feedback)

> Status: Collecting feedback — **do not implement yet**. Sync Phase 2 completion and finalized Sprint 3 decisions into `/design` docs once feedback collection wraps.

### Item 1 — Crash on Resume from Recents (Android 17 / Nothing Phone 4a, Nothing OS 5)
- **Feedback**: Clicking the app from Recents or reopening it while backgrounded (not force-quit) crashes; second tap on app icon opens cleanly (cold start works).
- **Suspected Root Causes**:
  - Primary: Impeller Vulkan surface/fence recreation crash on Adreno 810 (Snapdragon 7s Gen 4) / Android 17 when resuming an existing Activity/surface.
  - Secondary: Outdated native plugin (`flutter_local_notifications: ^18.0.1`) under AGP `9.3.1` / Android 17; `LaunchTheme` `windowDrawsSystemBarBackgrounds=false` in `android/app/src/main/res/values-v31/styles.xml` and `values-night-v31/styles.xml` vs Android 17 edge-to-edge enforcement.
- **Proposed Fix**:
  - [ ] Capture on-device crash trace (`adb shell dumpsys activity exit-info com.neurral.fast_oclock` / `adb logcat -b crash`) to confirm native Impeller/Vulkan crash vs JVM exception.
  - [ ] If native Vulkan/Impeller crash on resume: verify with Impeller opt-out (`io.flutter.embedding.android.EnableImpeller=false` in `AndroidManifest.xml`) or Flutter engine upgrade on device.
  - [ ] Upgrade outdated Android plugins (`flutter_local_notifications`, audit `dynamic_color`/`sqflite`/`file_picker`/`share_plus`) for Android 17 (API 37) compatibility and audit `LaunchTheme` window flags in `values-v31`/`values-night-v31/styles.xml`.

### Item 2 — Notifications Not Arriving on Android 17 (Fresh Install)
- **Feedback**: Even on a fresh install where notification permission is prompted and granted, zero notifications arrive across days of use.
- **Confirmed Root Causes**:
  - Release build (`flutter.buildMode=release`) runs R8/ProGuard without `android/app/proguard-rules.pro` or `res/raw/keep.xml`; R8 breaks `flutter_local_notifications` + Gson `TypeToken` serialization during `zonedSchedule`, and `catch (e)` in `lib/services/notification_service.dart` silently swallows failures.
  - `pubspec.yaml` pins `flutter_local_notifications: ^18.0.1` on Android 17 / AGP `9.3.1`.
  - `SCHEDULE_EXACT_ALARM` is denied by default on Android 14–17 and `requestExactAlarmsPermission()` is never requested, forcing fallback to `inexactAllowWhileIdle` (heavily deferred/suppressed under Nothing OS Doze).
  - Adaptive icon `@mipmap/ic_launcher` (`mipmap-anydpi-v26/ic_launcher.xml`) is used as notification small icon instead of a monochrome alpha drawable protected by `keep.xml`.
  - `scheduleGoalReached` (`Importance.high`) and `scheduleEatingWindowEnding` (`Importance.defaultImportance`) collide on the same `_channelId = 'fast_oclock_alerts'`; no in-app diagnostic/test notification exists to verify delivery.
- **Proposed Fix**:
  - [ ] Create `android/app/proguard-rules.pro` (keep `com.dexterous.**`, `androidx.core.app.NotificationCompat**`, Gson `TypeToken`/`TypeAdapter`/annotations/signatures) and wire `proguardFiles` in `android/app/build.gradle.kts` `release` buildType.
  - [ ] Add monochrome notification small-icon drawable (e.g., `@drawable/ic_stat_fast_oclock`) + `android/app/src/main/res/raw/keep.xml`, and update `AndroidInitializationSettings` in `lib/services/notification_service.dart`.
  - [ ] Upgrade `flutter_local_notifications` to an Android 17 / API 37-compatible release and adapt `NotificationService` call sites.
  - [ ] Add exact-alarm permission request / Settings status row (exact alarm + battery optimization guidance) while keeping safe fallback and non-silent diagnostic error reporting.
  - [ ] Separate notification channels (or standardize importance on `Importance.high`) and add a Settings diagnostic action (`Test Notification` immediate + `+10s` scheduled, displaying exact-alarm status and pending notification count) to verify release APK delivery on Android 17.

### Doc Sync (Queued)
- [ ] Sync Phase 2 completion and finalized Sprint 3 decisions into `design/ARCHITECTURE.md`, `design/DATA_MODEL.md`, and `design/UI_SPEC.md`.

---

## Deferred (Future)
- **Midnight-Crossover Visualization** — visual component showing connection across midnight (start day 1 PM → end day 2 AM).
- **Optional Health Connect Sleep Sync (`READ_SLEEP`)** — automatic bedtime with manual fallback (see `design/PRIVACY_POLICY.md`).
- **Day-Based / Recurring Fasting Patterns** (ADF, 1 day/week, 5-day) — deferred pending streak calculation analysis.
- **Google Drive Backup** — deferred; focus on local file backup improvements first.
