# Fast O'Clock — Development Plan

## Completed Milestones
- [x] **MVP & UI/UX Foundations** — SQLite + SharedPreferences storage, `FastingScreen`, `SettingsScreen`, `FastEditorSheet`, local JSON backup/restore, dynamic color, `Lexend`/`IBMPlexSans` typography, `design/PRIVACY_POLICY.md`.
- [x] **Timeline & Performance Redesign (Phase 1 + Round 2)** — Isolated 1 Hz `clockTick` notifier + local midnight rollover, `Selector`-scoped `MaterialApp`, memoized `TimelineSnapshot` stats, unit/widget tests.
- [x] **Phase 2 — Timeline Calendar, Spine, Editor Declutter & Bedtime** (`b1beff5`..`5ffb4e8`) — DB `v1→v2` (`isClean`, `endReason`), `Typical Bedtime` setting, Backup schema `v2` (backward-compatible `v1` import), month `TimelineCalendar` (Sun–Sat, all-time KPIs) + spine timeline (removed `timeline_chart.dart`), decluttered `FastEditorSheet`, idle eating-window ring fix, Android notification manifest receivers, `TumblerDateTimePicker` alignment, and test suite updates.
- [x] **Sprint 3 — Android 17 Stability, Notifications, Picker Fixes & Begin-Fast Sheet** (`40fba3b`..`e5c5c08`) — `TimerRing` lifecycle/RepaintBoundary + Android 17 edge-to-edge styles audit, `flutter_local_notifications` upgrade + R8/ProGuard + monochrome status icon (`ic_stat_fast_oclock`) + dedicated high-importance channels (`fast_oclock_goal_met`, `fast_oclock_eating_ending`) + exact-alarm permission flow & hidden diagnostics, `FastingController` post-reload scheduling, `ProtocolPicker` 72h slider clamp, `TumblerDateTimePicker` day-wheel resync & minute normalization, `Begin Fast` opening `FastEditorSheet` (`startNew`), and unit/widget test suite updates.

---

## Up Next — UI Polish: Picker Layout & Duration Overlay Pill

- [ ] **`TumblerDateTimePicker` Column Layout (`lib/widgets/tumbler_date_time_picker.dart`)**
  - Move the `AM/PM` wheel to the right column (after hour/minute), sized cleanly to match the DATE row's right column width without clipping at `1.16x` magnification or larger system text scales.
  - When `showDate == true`, keep the left column blank (`flex: 3`) aligned with the `Year` column above.
  - When `showDate == false` (e.g., `Typical Bedtime` in `SettingsScreen`), drop the blank left spacer so Hour / Minute / AM-PM stay centered.
  - Update widget tests in `test/widgets/tumbler_date_time_picker_test.dart` (including both `showDate: true` and `showDate: false`).
- [ ] **Shared Start / End Time Pair Card & Duration Overlay Pill (`lib/widgets/time_pair_card.dart`, `lib/screens/fasting_screen.dart`, `lib/widgets/fast_editor_sheet.dart`)**
  - Extract a shared `TimePairCard` widget + pure `formatDurationPill(Duration)` helper, replacing all 4 duplicated inline Start/End pair cards:
    - `Started` / `Target End` card on `FastingScreen`
    - `Start Time` / `Estimated End Time` pair in `Begin your fast` (`FastEditorMode.startNew`)
    - `Start Time` / `End Time` pair in `Break your fast` ("End your fast", `FastEditorMode.completeActive`)
    - `Start Time` / `End Time` pair in `Edit Fast Record` (`FastEditorMode.editPast`) and `Add Past Fast` (`FastEditorMode.addPast`)
  - Overlay the duration pill across the divider between Start and End rows (using `Stack` — does **not** displace the End row), wrapped in `IgnorePointer` so row taps near the divider still pass through, horizontally centered in the gap between the left time and right date, and verified at `textScaler > 1.0` to avoid obscuring row labels.
  - Duration formatting rules: hide the pill when either timestamp is `null` or `end <= start`; format positive durations with `D`, `H`, `Min` units omitting zero leading `D` (and zero leading `H` when `days == 0`), e.g., `1 D, 04 H, 30 Min`, `16 H, 00 Min`, `45 Min`.
  - Add/update unit and widget tests covering `formatDurationPill`, null/zero/negative hiding, `IgnorePointer` tap passthrough, and all 4 card contexts.
- [ ] **Sprint 3 On-Device Release Verification (Android 17)**
  - Run release APK check on Android 17 hardware confirming Recents resume stability (`TimerRing`) and `Send Test (+10s)` + real fasting alert delivery under R8/ProGuard.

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
