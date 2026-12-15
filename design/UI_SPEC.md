# Fast O'Clock — UI & Interaction Specification

Adaptive 3-tab shell, screen states, custom widgets, and interaction flows.

---

## 1. Brand & Theme Identity

- **App Name**: `Fast O'Clock` (`com.neurral.fast_oclock`)
- **Tagline**: *time to fast — a simple fasting tracker for beginners and pros alike*
- **Typography**: `Lexend` for display/headline/title/label styles; `IBMPlexSans` for body text.
- **Theme Policy**: Dark-first Material 3 theme (`ThemeMode.dark` by default) with `Light` and `System` options. Supports Android Material You `DynamicColorBuilder` when non-monochrome (`HSLColor.fromColor(scheme.primary).saturation >= 0.08`), otherwise falls back to the `#FF8A00` / `#121417` default palette. `SplashScreen` remains locked to `#121417`.
- **Semantic Color Tokens**:
  - **Active Fast / Progress Arc**: Warm Amber / Coral gradient (`#FF8A00` → `#FF5252`)
  - **Goal Reached / Completed**: Emerald Green (`#00C853`)
  - **Early End / Below Goal**: Warm Amber (`#FF8A00`) — unified across Timeline chart and record cards
  - **Surface (Dark)**: Deep Charcoal (`#121417`) with elevated cards (`#1C1F24`)

---

## 2. Adaptive Navigation Shell (`app.dart`)

```mermaid
flowchart LR
    BOOT["App Launch"] --> SPLASH["SplashScreen\n(animated icon, #121417)"]
    SPLASH --> ONBOARD{"isOnboarded?"}
    ONBOARD -- "false" --> OB["OnboardingScreen\n(1-screen quick setup:\npick default protocol & start)"]
    ONBOARD -- "true" --> SHELL["Adaptive 3-Tab Shell"]
    OB -->|"Continue"| SHELL
    SHELL --> T1["Tab 1: Fasting"]
    SHELL --> T2["Tab 2: Timeline"]
    SHELL --> T3["Tab 3: Settings"]
```

- **Compact Layout (`width < 600dp`)**: Bottom `NavigationBar` with 3 destinations (`Fasting`, `Timeline`, `Settings`).
- **Expanded Layout (`width >= 600dp`)**: Side `NavigationRail` + centered content container for tablet/desktop ergonomics.

---

## 3. Screen Specifications

### 3.1 Tab 1 — `FastingScreen`

```text
+---------------------------------------+
|             Fast O'Clock              |
|             time to fast              |
|                                       |
|           . - ~ ~ ~ - .               |
|       . '   Goal: 16 hours ' .        |
|     /         14:22:09        \       |
|    |    Elapsed  <->  Remaining |     |
|     \       [Ketosis 12h-18h]  /      |
|       .                       .       |
|         ' - . _ _ _ . - '             |
|                                       |
|  Started 14 hrs ago                   |
|  8:00 PM               NOV 23 • MON   |
|  Target End in 1 hr                   |
|  12:00 PM              NOV 24 • TUE   |
|                                       |
|  [16:8 Preset]   [     End Fast     ] |
+---------------------------------------+
```

#### Three Operational States
1. **Idle (No Active Fast)**:
   - Top displays `AppBrandTitle` (`Fast O'Clock` + `your time to fast`).
   - Center `TimerRing` displays `restaurant_rounded` icon and smart status:
     - **Active Eating Window** (when `lastCompletedFast != null`, selected protocol `< 24h`, and `elapsedSinceLastEnd < eatingWindow`): displays `"Your time to eat"`, remaining eating-window duration (e.g., `7h`), and `"Until: <time>"` (hiding `"Goal:"`).
     - **Ready to Fast** (when `history.isEmpty`, protocol `>= 24h`, or eating window ended): displays `"Ready to Fast?"` and `"Goal: XX hours"` (singular/plural + mins for custom).
   - Above bottom action row: tappable `"Last fast ended XX ago"` pill (jumps to `TimelineScreen` with `focusedRecordId = lastFast.id`).
   - Bottom row: `[Protocol Preset]` chip on left + **Begin Fast** primary button on right (opens `FastEditorSheet` in `startNew` mode so user can adjust start time or preset before starting).
2. **Fasting — In Progress (`elapsed < target`)**:
   - Animated circular arc (`TimerRing`) fills proportionally from `0.0` to `1.0` in Amber/Coral (or Cool Cyan/Blue in Countdown mode).
   - Center displays `Goal: XX hours`, tabular `HH:MM:SS`, tappable `Elapsed <-> Remaining` toggle, and current **Metabolic Stage badge** (tappable to view all 6 stages).
   - Below ring: tappable **Started** and **Target End** card (`HH:MM PM` left, `MMM DD • WKDAY` all-caps right, pencil icon / flag icon) opening `Edit Ongoing Fast` sheet.
   - Bottom row: `[Protocol Preset]` chip + **End Fast** CTA (opens `FastEditorSheet` in `completeActive` mode).
3. **Fasting — Goal Reached (`elapsed >= target`)**:
   - Ring arc turns **Emerald Green** at 100% with `+Xh Ym past goal` pill and green flag icon on Target End.
   - Primary CTA highlighted in green: **Fast Complete?**.

---

### 3.2 Tab 2 — `TimelineScreen`

```text
+---------------------------------------------+
| Timeline                      [+ Log Fast]  |
+---------------------------------------------+
|                  ALL-TIME                   |
|  1d Streak      | 13h 39m Avg  | 73% Met    |
|  Best 12d       | 30 fasts     | 22/30      |
+---------------------------------------------+
|  <           November 2026               >  |
|   S   M   T   W   T   F   S                 |
|  ... (22) (23) [24] ...                     |
+---------------------------------------------+
|  NOVEMBER 2026      24 fasts · 75% · avg 14h|
|  ●  +-------------------------------------+ |
|  │  | NOV 25 • WED       [16:8] [Goal Met]| |
|  │  | 16h 00m +26m                        | |
|  │  | 12:11 PM – 4:37 AM  [Modified]      | |
|  ▼  +-------------------------------------+ |
+---------------------------------------------+
```

1. **Compact Header**: `Timeline` title left + `+ Log Fast` `FilledButton.tonalIcon` right (no floating action button overlapping bottom cards).
2. **All-Time 3-Stat KPI Strip**: Compact card labeled `ALL-TIME` displaying global `Streak` (`Best Xd`), `Avg Duration` (`N fasts`), and `Goal Met` (`%` + `met/total`).
3. **Month Calendar (`TimelineCalendar`)**:
   - `< Month YYYY >` navigation with 7-column Sun–Sat grid (`S M T W T F S`).
   - Emerald (`#00C853`) = Goal Met, Amber (`#FF8A00`) = Ended Early, Blank = No record, Ring = Today/Active.
   - Tapping a day displays a tooltip chip (`16h 00m · Goal Met`, `Ended Early`, `Active`, or `No fast`).
4. **Month-Scoped Vertical Spine & Neutral History Cards (`SliverList.builder`)**:
   - Filters completed fasts to the selected `visibleMonth`, grouped under a month header (`NOVEMBER 2026` + `count · % · avg`), with an empty-month state (`"No fasts in <Month YYYY>"`).
   - Left vertical spine (`●──│...▼`) alongside neutral 3-line cards (green/amber reserved strictly for `Goal Met` / `Ended Early` badge and delta):
     - **Line 1**: `NOV 25 • WED` + neutral `[Pattern]` chip + `Goal Met` / `Ended Early` badge.
     - **Line 2**: Base duration + optional green excess (`+26m`) or red strikeout shortfall (`-3h 17m`).
     - **Line 3**: Plain `timeWindowLabel` (`12:11 PM – 4:37 AM`) + optional neutral chips (`Modified`, `Late-night`, or `End Reason`), plus optional 2-line note preview.
   - Scroll offset preserved via `PageStorageKey('timeline_scroll')`.
   - `focusedRecordId` (from `FastingScreen` `"Last fast ended"` pill) auto-switches `visibleMonth` if needed, scrolls to the target card, pulses a brief highlight border, and clears via `onFocusedRecordHandled`.
   - **Tap Card**: Opens `FastEditorSheet` (`editPast`) to edit or delete record (with confirmation dialog).

---

### 3.3 Tab 3 — `SettingsScreen`

Grouped into clean list sections:
1. **Fasting Preferences**:
   - `Fasting Patterns` selector (`ProtocolPicker`)
   - `Typical Bedtime` (`TumblerDateTimePicker` time-only modal + clear action) for late-night fast tagging
2. **Notifications**:
   - `Fasting Goal Reached` switch (`fast_oclock_goal_met` channel)
   - `Eating Window Ending` switch (`fast_oclock_eating_ending` channel; `"Reminds you to start your next fast for protocols under 24h"`)
   - *(Sprint 3)* Enabling either notification switch requests `POST_NOTIFICATIONS` and opens Android's exact-alarm permission screen directly when missing (no custom in-app banner); **Notification Diagnostics** + `Send Test (+10s)` stays hidden behind long-pressing the `Settings` title.
3. **Appearance**:
   - Theme segmented control (`Dark` / `Light` / `System`)
4. **Data & Family Backup**:
   - `Export Backup to your Files` — triggers OS share/save sheet
   - `Import Backup from your Files` — picks `.json` file, prompts **Merge (Recommended)** vs. **Replace All**, displays result snackbar
   - `Export Sample Month (Debug)` — visible only when `kDebugMode == true`
5. **About**:
   - `Fast O'Clock` version (`v1.0.0`), slogan (*time to fast — a simple fasting tracker for beginners and pros alike.*), privacy statement (*"100% offline. Your data never leaves your device."*), dynamic copyright (`© YEAR. neurral and pinoy.dev`).

---

## 4. Modal Bottom Sheets & Validation UX

### `FastEditorSheet` (`startNew`, `editActiveStart`, `completeActive`, `editPast`, `addPast`)
- **`startNew` (`Begin your fast:`)**: Tappable protocol preset chip (`ProtocolPicker`), compact Start Time (tappable -> `TumblerDateTimePicker`, defaults to now) + read-only computed Estimated End Time panel, live future/overlap validation, and **Start Fast** CTA.
- **`editActiveStart` (`Edit Ongoing Fast`)**: Displays inline `TumblerDateTimePicker` for start time, live overlap/future validation, and bottom `[Delete | Save]` row.
- **`completeActive` (`Break your fast:`)**: Protocol chip, compact Start/End panels (End Time opens `TumblerDateTimePicker`), goal-met encouragement banner, mood chips (`Great!`, `Okay`, `Challenging`, `Bad`), `Clean` | `Modified` fast-quality toggle with calorie-deficit helper copy, conditional `Early-End Reason` chips (`Hungry`, `Social`, `Dizzy / Unwell`, `Other` shown when `< target`), collapsed `+ Add note` trigger (max 280 chars), and bottom `[Delete | Save to Timeline]` row.
- **`editPast` / `addPast`**: Compact `Target Hours` chip row (with `Custom` opening `ProtocolPicker`), Start/End time panels opening `TumblerDateTimePicker`, mood chips, `Clean` | `Modified` toggle, conditional `Early-End Reason` chips, collapsed `+ Add note`, live validation banner (including 4-hour minimum duration and SQLite overlap check), and **Save** CTA (with header trash icon in `editPast`).

> **Planned (Sprint 4)**: Pattern selection and timer UX will distinguish **Time-Restricted Eating (TRE)** (`<24h` daily cycles) vs **Full-Day Fasting** (`>=24h` / full-day / recurring schedules).
