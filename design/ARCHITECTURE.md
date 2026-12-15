# Fast O'Clock — System Architecture

Offline-first, local-only intermittent fasting tracker built with Flutter.

---

## 1. Architectural Invariants

1. **Zero-Network / Local-Only**: No remote APIs, accounts, telemetry, or ads. All state lives on-device in SQLite (`sqflite`) and `SharedPreferences`.
2. **Timestamp-Driven Timer**: No background isolates or foreground services for timekeeping. Elapsed and remaining durations are pure functions of `nowUtc - startTimeUtc` evaluated on UI ticks (`Timer.periodic(1s)` while foregrounded) and lifecycle resume (`AppLifecycleState.resumed`).
3. **UTC Storage, Local Presentation**: Every persisted timestamp is stored in UTC epoch milliseconds (`INTEGER`). Conversion to local time occurs strictly at UI formatting, calendar-day streak grouping, and local notification scheduling boundaries.
4. **Single Source of Truth for Fasts**: Active and completed fasts reside in the same SQLite `fast_records` table. At most one row may have `end_time_ms IS NULL` at any point in time.

---

## 2. Workspace & Directory Structure

The Flutter project lives at the repository root (`/Volumes/Dev/lab/fast-o-clock/`).

```text
/Volumes/Dev/lab/fast-o-clock/
├── design/                           # Architecture & design specifications
│   ├── ARCHITECTURE.md
│   ├── DATA_MODEL.md
│   ├── PRIVACY_POLICY.md
│   └── UI_SPEC.md
├── PLAN.md
├── pubspec.yaml
├── android/
│   └── app/
│       ├── proguard-rules.pro        # (Sprint 3) R8 keep rules for notifications & Gson
│       └── src/main/res/raw/keep.xml # (Sprint 3) Preserve monochrome notification small icon
├── lib/
│   ├── main.dart                     # App bootstrap, DB/Prefs/Notification init
│   ├── app.dart                      # MaterialApp, dynamic_color/theme binding, adaptive shell
│   ├── models/
│   │   ├── fast_record.dart          # FastRecord entity + computed duration/goal helpers
│   │   ├── fast_protocol.dart        # Presets (14:10..36h) + Custom protocol definition
│   │   ├── metabolic_stage.dart      # 6 elapsed-hour metabolic thresholds & copy
│   │   ├── timeline_summary.dart     # Pure single-pass TimelineSnapshot, KPIs, calendar & rows
│   │   └── app_settings.dart         # Typed settings model (incl. bedtimeMinutesOfDay)
│   ├── services/
│   │   ├── database_service.dart     # sqflite setup, migrations (v1→v2), CRUD, overlap & 4h min validation
│   │   ├── preferences_service.dart  # shared_preferences wrapper for AppSettings
│   │   ├── notification_service.dart # flutter_local_notifications + timezone scheduling
│   │   └── backup_service.dart       # Versioned JSON export (v2), debug sample month & import (v1..v2)
│   ├── state/
│   │   └── fasting_controller.dart   # ChangeNotifier + decoupled clockTick ValueNotifier
│   ├── screens/
│   │   ├── splash_screen.dart        # Animated launch splash locked to #121417
│   │   ├── onboarding_screen.dart    # Optional first-run intro (gated by isOnboarded)
│   │   ├── fasting_screen.dart       # Tab 1: Timer ring, protocol badge, start/end CTA
│   │   ├── timeline_screen.dart      # Tab 2: All-time KPIs, month calendar & spine history
│   │   └── settings_screen.dart      # Tab 3: Patterns, bedtime, notifications, theme, backup, about
│   └── widgets/
│       ├── app_brand_title.dart      # "Fast O'Clock" + "your time to fast" header component
│       ├── timer_ring.dart           # CustomPainter circular progress gauge (lifecycle-aware ember)
│       ├── metabolic_badge.dart      # Current stage pill + detail bottom sheet
│       ├── protocol_picker.dart      # Preset & custom duration selector sheet
│       ├── tumbler_date_time_picker.dart # Custom wheel date/time picker
│       ├── timeline_calendar.dart    # Sun–Sat month calendar grid + day tap tooltip
│       └── fast_editor_sheet.dart    # Start/End/Quality/Reason/Mood/Note editor with live validation
└── test/
    ├── models/
    │   ├── metabolic_stage_test.dart
    │   └── timeline_summary_test.dart
    ├── screens/
    │   ├── fasting_screen_test.dart
    │   ├── splash_screen_test.dart
    │   └── timeline_screen_test.dart
    ├── services/
    │   ├── database_service_test.dart
    │   └── backup_service_test.dart
    ├── state/
    │   └── fasting_controller_test.dart
    └── widgets/
        └── fast_editor_sheet_test.dart
```

---

## 3. Component & State Flow

```mermaid
flowchart TD
    UI["Screens & Widgets\n(Fasting / Timeline / Settings)"]
    CTRL["FastingController\n(ChangeNotifier + clockTick)"]
    DB["DatabaseService\n(sqflite: fast_records)"]
    PREF["PreferencesService\n(shared_preferences)"]
    NOTIF["NotificationService\n(flutter_local_notifications)"]
    BKUP["BackupService\n(JSON Export / Import)"]

    UI -->|"User Actions"| CTRL
    CTRL -->|"notifyListeners() on mutations/day rollover"| UI
    CTRL -->|"clockTick (1Hz)"| UI
    CTRL --> DB
    CTRL --> PREF
    CTRL --> NOTIF
    CTRL --> BKUP
    BKUP --> DB
    BKUP --> PREF
```

### `FastingController` Responsibilities
- Holds in-memory cache of:
  - `FastRecord? activeFast`
  - `List<FastRecord> history` (completed fasts ordered by `start_time_ms DESC`)
  - `AppSettings settings`
  - Monotonic `int historyVersion` (incremented on `_reloadRecords()`)
  - `ValueListenable<DateTime> clockTick` (decoupled 1 Hz clock notifier)
- Runs a `1s` periodic ticker **only** while `activeFast != null` and app is in foreground, updating `clockTick` (consumed solely by `FastingScreen`) without calling `notifyListeners()` every second. Calls `notifyListeners()` on ticker or `AppLifecycleState.resumed` **only** when `localDayKey` rolls over at local midnight.
- `FastOClockApp` and `TimelineScreen` use `Selector` on primitive/versioned slices (`isInitialized`, `isOnboarded`, `flutterThemeMode`, `historyVersion`, `activeFast?.id`, `localDayKey`, `bedtimeMinutesOfDay`) so they perform zero rebuilds/second during active fasts.
- `TimelineSnapshot` is computed in one $O(N)$ pass and memoized in `TimelineScreen` against version, active ID, local day, visible month, and bedtime.
- Listens to `WidgetsBindingObserver.didChangeAppLifecycleState`: pauses UI ticker when backgrounded, immediately refreshes `clockTick` on resume, and triggers `notifyListeners()` if the local calendar day changed.
- `TimerRing` (Sprint 3) also observes `WidgetsBindingObserver` + `MediaQuery.disableAnimationsOf(context)` and isolates `CustomPaint` inside `RepaintBoundary` so background ember ticks cannot fire against a paused surface.

---

## 4. Notification Lifecycle

Notification IDs and Android channels (Sprint 3 split):
- `1001`: **Goal Reached** (`"Fasting Goal Reached!"`) → Channel `fast_oclock_goal_met` (`"Fasting Goal Met"`, `Importance.high`)
- `1002`: **Eating Window Ending** (`"Eating Window Ending Soon"`) → Channel `fast_oclock_eating_ending` (`"Eating Window Ending"`, `Importance.high`)

OS notification permissions (`POST_NOTIFICATIONS`) are requested on onboarding completion (`completeOnboarding`) when `notifyGoalReached` or `notifyEatingWindow` is enabled, as well as when toggling either switch ON in Settings. On Android 14–17, `SCHEDULE_EXACT_ALARM` permission is checked via `canScheduleExactNotifications()` and requested via `requestExactAlarmsPermission()` from Settings diagnostics, falling back to `AndroidScheduleMode.inexactAllowWhileIdle` if ungranted. Release builds preserve `com.dexterous.**` and Gson `TypeToken` types via `android/app/proguard-rules.pro`, and protect the monochrome small icon (`@drawable/ic_stat_fast_oclock`) via `android/app/src/main/res/raw/keep.xml`. Settings also exposes a release-visible diagnostic action (`Send Test (+10s)`) and surfaces scheduling errors instead of silently ignoring them.

| User / System Event | Notification ID `1001` (Goal Reached) | Notification ID `1002` (Eating Window Ending) |
|---|---|---|
| **Start Fast** (`start + target > now`) | Cancel `1001`; schedule at `start + target` (if `notifyGoalReached` enabled). | Cancel `1002`. |
| **Edit Active Fast** (`start` or `target` changed) | Cancel `1001`; reschedule at new `start + target` if still in the future. | Cancelled. |
| **End Fast** (completed at `endTime`) | Cancel `1001`. | Delegate to `_scheduleEatingWindowIfNeeded()`: if `notifyEatingWindow` enabled **AND** `selectedProtocol.targetDurationMin < 24h` (`1440`m), schedule **15 minutes before** eating window ends (`eatingWindowMin > 15 ? eatingWindowMin - 15 : eatingWindowMin`) if in the future; otherwise cancel `1002`. |
| **Toggle Eating Window ON / Change Default Protocol (idle)** | Unchanged. | Reschedule `1002` from `lastCompletedFast.endTimeMs` if `< 24h` protocol and in the future. |
| **Add / Edit / Delete Past Fast & Backup Import (idle)** | Cancel `1001` (if no active fast). | Refresh `1002` via `_scheduleEatingWindowIfNeeded()` from updated `lastCompletedFast`. |
| **Delete / Cancel Active Fast** | Cancel `1001`. | Refresh `1002` via `_scheduleEatingWindowIfNeeded()` (or cancel if no prior fast). |
| **Toggle Notification Setting Off** | Cancel `1001` immediately if Goal toggle disabled. | Cancel `1002` immediately if Eating Window toggle disabled. |

> **Sprint 4 Direction**: Eating-window notifications (`1002` / `fast_oclock_eating_ending`) apply strictly to **Time-Restricted Eating (TRE)** protocols (`<24h`), whereas **Full-Day Fasting** protocols (`>=24h` / full-day / recurring) use goal-only notifications (`1001` / `fast_oclock_goal_met`).

---

## 5. Dependency Matrix

| Package | Purpose | Notes |
|---|---|---|
| `sqflite` | Local SQLite database for `fast_records` | Core history & active fast persistence |
| `path` | Joining database file path | Standard companion to `sqflite` |
| `shared_preferences` | Lightweight key-value settings | Theme, default protocol, onboarding, notification toggles |
| `provider` | Dependency injection & `ChangeNotifierProvider` | Exposes `FastingController` to widget tree |
| `flutter_local_notifications` | Scheduled OS notifications | Android exact/inexact alarms & iOS UNUserNotificationCenter |
| `timezone` | `TZDateTime` scheduling for local notifications | Required by `flutter_local_notifications` |
| `intl` | Date, time, and duration formatting | Locale-aware date headers & timestamps |
| `share_plus` / `file_picker` | Exporting and importing backup `.json` files | Native OS share sheet & document picker |
| `dynamic_color` | Android Material You dynamic `ColorScheme` | Applied when non-monochrome (`saturation >= 0.08`), else falls back to `#FF8A00` / `#121417` |
| `sqflite_common_ffi` (dev) | Running SQLite unit tests on host machine | `dev_dependencies` only |

- **Bundled Fonts**: `Lexend` for display/headline/title/label typography and `IBMPlexSans` for body text (`assets/fonts/`).
- **Debug Tooling**: `BackupService.exportSampleMonthBackupJson` generates a 30-day synthetic backup JSON (accessible from `SettingsScreen` only when `kDebugMode == true`).
- **Record IDs**: Generated as 128-bit random hex strings using `dart:math` `Random.secure()`—no external `uuid` package needed.
