# Fast O'Clock — Development Plan

## Completed Milestones
- [x] **MVP & UI/UX Foundations** — SQLite + SharedPreferences storage, `FastingScreen`, `SettingsScreen`, `FastEditorSheet`, local JSON backup/restore, dynamic color, `Lexend`/`IBMPlexSans` typography, `design/PRIVACY_POLICY.md`.
- [x] **Timeline & Performance Redesign (Phase 1 + Round 2)** — Isolated 1 Hz `clockTick` notifier + local midnight rollover, `Selector`-scoped `MaterialApp`, memoized `TimelineSnapshot` stats, unit/widget tests.
- [x] **Phase 2 — Timeline Calendar, Spine, Editor Declutter & Bedtime** (`b1beff5`..`5ffb4e8`) — DB `v1→v2` (`isClean`, `endReason`), `Typical Bedtime` setting, Backup schema `v2` (backward-compatible `v1` import), month `TimelineCalendar` (Sun–Sat, all-time KPIs) + spine timeline (removed `timeline_chart.dart`), decluttered `FastEditorSheet`, idle eating-window ring fix, Android notification manifest receivers, `TumblerDateTimePicker` alignment, and test suite updates.

---

## Sprint 3 — Android 17 Stability, Notifications & Picker Fixes (Ready for Approval)

> Status: Plan finalized & `/design` docs synced — awaiting explicit approval and implementation command.

### Stage 1 — Android 17 Resume Stability (`TimerRing` + Platform Audit)
- **`lib/widgets/timer_ring.dart`**:
  - Mix `WidgetsBindingObserver` into `_TimerRingState` to pause `_emberTimer` on `paused` / `inactive` / `hidden` and resume on `resumed`.
  - Do not run `_emberTimer` when `MediaQuery.disableAnimationsOf(context)` is true.
  - Wrap `CustomPaint` in `RepaintBoundary` to isolate 65ms ember repaints from surrounding layout/surface layers.
- **Impeller vs Skia Decision**: Hold `io.flutter.embedding.android.EnableImpeller=false` — fix `TimerRing` lifecycle/blur behavior first; only add Skia fallback if the resume crash still reproduces on device (`adb shell dumpsys activity exit-info com.neurral.fast_oclock` / `adb logcat -b crash`).
- **Android 17 Platform & Plugin Audit**:
  - Audit `android/app/src/main/res/values-v31/styles.xml` and `values-night-v31/styles.xml` (`windowDrawsSystemBarBackgrounds`) against Android 17 edge-to-edge enforcement.
  - Audit Android native plugins (`dynamic_color`, `sqflite`, `file_picker`, `share_plus`) for Android 17 (API 37) compatibility.

### Stage 2 — Release Notifications Fix & Android 17 Delivery
- **Plugin Upgrade**: Upgrade `flutter_local_notifications` in `pubspec.yaml` to the latest release compatible with the installed Flutter/Dart SDK (v21.x for Dart `3.10`, or v23.x if Flutter `>=3.44` / Dart `>=3.12`) and migrate `lib/services/notification_service.dart` to named-parameter APIs.
- **R8 / ProGuard & Resource Keep**:
  - Create `android/app/proguard-rules.pro` (keep `com.dexterous.**`, `androidx.core.app.NotificationCompat**`, Gson `TypeToken`/`TypeAdapter`/annotations/signatures) and wire `proguardFiles` in `android/app/build.gradle.kts` `release` buildType.
  - Add a 24dp monochrome vector drawable at `android/app/src/main/res/drawable/ic_stat_fast_oclock.xml`, reference `tools:keep="@drawable/ic_stat_fast_oclock"` in `android/app/src/main/res/raw/keep.xml`, and pass `'ic_stat_fast_oclock'` (no `@drawable/` prefix) to `AndroidInitializationSettings` in `lib/services/notification_service.dart`.
- **Dedicated High-Importance Channels**:
  - Split into 2 dedicated `Importance.high` Android channels:
    - `fast_oclock_goal_met` (`"Fasting Goal Met"`)
    - `fast_oclock_eating_ending` (`"Eating Window Ending"`)
- **`lib/services/notification_service.dart`**:
  - Stop calling `requestPermissions()` inside every schedule call; return the actual Android grant `bool` from `requestPermissions()` instead of ignoring `requestNotificationsPermission()`'s result.
  - Add `areNotificationsEnabled()`, `requestExactAlarmsPermission()`, `canScheduleExactNotifications()`, and `pendingNotificationRequests()` helpers.
  - Report scheduling errors cleanly for diagnostics instead of silent swallowing (while still avoiding crashing DB mutations).
  - Reserve dedicated test notification IDs (`testImmediateNotificationId = 1003`, `testScheduledNotificationId = 1004`) on channel `fast_oclock_goal_met` so test alerts never overwrite live fasting alarms (`1001`/`1002`); check/request notification permission when triggering test alerts if denied.
- **`lib/screens/settings_screen.dart`**:
  - Add release-visible **Notification Diagnostics** as a small stateful widget under `Notifications` observing `WidgetsBindingObserver.didChangeAppLifecycleState(resumed)` so notification and exact-alarm status auto-refresh when returning from Android's system "Alarms & reminders" screen, with an action to grant exact alarms and a `Send Test (+10s)` button to verify delivery on release APKs.
- **`lib/state/fasting_controller.dart`**:
  - Run `_scheduleEatingWindowIfNeeded()` **after** `await _reloadRecords()` in `endActiveFast`, `addPastFast`, `updateCompletedFast`, `deleteFastRecord`, and `importBackupJson` (so `_activeFast` is cleared and `lastCompletedFast` reflects the latest write).
  - Update `_scheduleEatingWindowIfNeeded()` to call `cancelEatingWindowEnding()` when `!_settings.notifyEatingWindow`.
  - In `deleteFastRecord`, cancel `1001` when `wasActive`, call `await _reloadRecords()`, then unconditionally call `await _scheduleEatingWindowIfNeeded()` (covers both active-fast discard and past-fast delete, matching `design/ARCHITECTURE.md`).

### Stage 3 — Picker Correctness Fixes
- **`lib/widgets/protocol_picker.dart`**:
  - Change only `_ProtocolPickerState._customHours` clamp from `168` to `72` to match `Slider(min: 1, max: 72)` so `>72h` custom durations cannot crash `Slider` (keep `FastProtocol.custom` at `60..10080` min so `>72h` records and Sprint 4's 5-day fasts are unaffected).
- **`lib/widgets/tumbler_date_time_picker.dart`**:
  - Re-sync `_dayCtrl` index when switching months even when `_day <= maxDays` (fixing looping day-wheel UI/state desync).
  - Normalize `showModal` initial `selected` value to clamped minute precision.

### Stage 4 — Tests & Verification
- **New & Updated Tests**:
  - `test/services/notification_service_test.dart`: extract pure reminder-timestamp helper (e.g., `computeEatingWindowReminderUtcMs`) / injectable scheduler hook and test `eatingWindowMin > 15` vs `<= 15` offset math, `>= 1440` guard, past-timestamp guard, dedicated test IDs (`1003`/`1004`), and error capture.
  - `test/state/fasting_controller_test.dart` (with fake/injectable `NotificationService`): verify goal & eating-window scheduling/cancelling on `startFast`, `updateActiveFast`, `endActiveFast`, `addPastFast`, `updateCompletedFast`, `deleteFastRecord`, and `importBackupJson`.
  - `test/widgets/timer_ring_test.dart`: verify `_emberTimer` pauses on background lifecycle and stays idle when `disableAnimations` is true.
  - `test/widgets/protocol_picker_test.dart`: verify `>72h` initial custom duration clamps cleanly without crashing `Slider`.
  - `test/widgets/tumbler_date_time_picker_test.dart`: verify switching month after looping the day wheel keeps displayed and emitted day aligned.
- **Verification Gates** (run on explicit command after implementation):
  - `flutter analyze`
  - `flutter test`
  - On-device release APK verification on Android 17 (Nothing Phone 4a) confirming Recents resume stability and `Send Test (+10s)` + real alert delivery.

---

## Sprint 4 — Fasting Types (Full-Day vs TRE) & Tech Debt (Planned)
- **Two Fasting Types**: Separate **Time-Restricted Eating (TRE)** (`<24h` daily fast/eat split with eating-window countdown & `fast_oclock_eating_ending` alert) from **Full-Day Fasting** (`>=24h` / full-day / recurring schedules such as 24h, 36h, ADF, 1d/wk, 5-day — no eating-window alert, dedicated streak/calendar rules). See `design/DATA_MODEL.md` & `design/ARCHITECTURE.md`.
- **Tech Debt & Release Hardening**:
  - Remove dead legacy stats cache (`DayFastSummary`, `DayFastStatus`, `lastSevenDaysSummary`, `averageFastDuration`, `_ensureStatsCache`) from `lib/state/fasting_controller.dart` and break circular import with `lib/models/timeline_summary.dart`.
  - Configure real Android release signing keystore in `android/app/build.gradle.kts` (replace `debug` signing fallback).
  - Decide `FastRecord.mood` fate (either surface on `TimelineScreen` or remove from `FastEditorSheet`).

---

## Deferred (Future)
- **Midnight-Crossover Visualization** — visual component showing connection across midnight (start day 1 PM → end day 2 AM).
- **Optional Health Connect Sleep Sync (`READ_SLEEP`)** — automatic bedtime with manual fallback (see `design/PRIVACY_POLICY.md`).
- **Google Drive Backup** — deferred; focus on local file backup improvements first.
