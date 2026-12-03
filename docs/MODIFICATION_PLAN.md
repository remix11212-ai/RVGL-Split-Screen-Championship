# RVGL Split-Screen Championship — Code Modification Plan

> **Status:** Approved Implementation Plan  
> **Target Repository:** `RVGL-Split-Screen-Championship`  
> **Target Engine:** RVGL Build `23.1030a1` (win64) + RVGL Lua Modloader  
> **Mandatory Utility Dependency:** `CustomGuiUtility` (`custom_gui_utility.lua` + `mods/images/spruwire_white.png`)

---

## 1. Executive Summary & Root-Cause Audit

### 1.1 Legacy Prototype Defects
The legacy prototype (`mods/splitscreen_championship/main.lua`) had five structural defects requiring a clean rewrite:

1. **Two conflicting implementations concatenated in one file:** Lines 1–669 (`SSC_*`) and lines 671–1078 (`CH`) both defined global `init()`, `update()`, `on_race_start()`, and `on_key_pressed()`, silently overwriting the first half and leaving Cup discovery and Save/Resume as dead code.
2. **Raw, overlapping GUI:** Used raw `ml.draw_rect` boxes instead of `CustomGuiUtility`, rendered both `ml.draw_text` and `ml.draw_game_sprite_text` directly on top of each other, and painted an overlay box below `GUI 20` instead of injecting a native RVGL menu button.
3. **Bypasses native RVGL screens:** Replaced vanilla Cup, Difficulty, Player Name, and Car selection with an ad-hoc text menu.
4. **Cup metadata ignored & non-persistent opponents:** Hardcoded the first 6 normal tracks instead of reading cup stages/`cups/<folder>.txt`, re-randomized CPU cars every race, and tracked standings by car name (causing duplicate CPU models to collide and merge points).
5. **Broken post-race, pause, and podium logic:** Referenced an undefined `key` variable on `postScreen == 3`, scored abandoned races on mid-race quit, and left `Next Track` exposed on Pause Menu.

### 1.2 Modloader & Modpack Edge Cases Addressed
- Search-bar guards on `GUI 17` (`ml.get_championship_search()`) and `GUI 5` (`ml.get_car_search()`).
- Two-layer missing-track validation at `GUI 17` so broken custom cups are never temporarily unlocked or allowed past Cup Selection.
- `on_profile_change()` state isolation and per-profile save files (`mods/splitscreen_championship_data/save_state_<profile>.txt`).
- Exact finish times via `ml.get_leaderboard_time(rank)` + lap-crossing timestamps, with monotonic progress-based estimates for unfinished CPUs.
- RVGL `cups/<folder>.txt` 6-rating `Classes` distribution and `;` comment parsing.
- Isolated `GUI 21` confirmation flows (`active_yesno_mode`) and `No`/Esc re-pause behavior on `Skip Track`.
- Dynamic 3D frontend wincar height discovery (`car_id = 0, 1, 2`, negative-Y-up), continuous camera framing in `update(dt)`, `< 3` racers handling, and automatic 2D fallback on custom frontends.
- Model/skin refresh before Reverse Grid repositioning in `on_race_start()`, plus `ml.set_race_laps()` re-enforcement across Pause → Restart.

---

## 2. Confirmed Design Decisions

| # | Topic | Decision |
| :--- | :--- | :--- |
| 1 | **Podium Ceremony** | **3D Frontend Podium** on default frontend (`levels/frontend`) using frontend wincars (`car_id = 0, 1, 2`) + live camera framing + optional Cup trophy, with automatic **2D `CustomGuiUtility` Gold/Silver/Bronze fallback** on custom frontends, plus unobstructed full final standings overlay. |
| 2 | **Pre-Start Settings Screen** | **Always shown** after last player confirms their car; pre-filled with Cup defaults (CPU count, Laps, Point System, Pickups, CPU Car Class, Stock/Custom car pool) with **Start Championship** at the bottom. |
| 3 | **Save & Resume Persistence** | Per-profile auto-save in `mods/splitscreen_championship_data/save_state_<profile>.txt`, clean native `GUI 21` Resume prompt, and `ml.get_racing_player_count() == saved.player_count` mismatch guard. |
| 4 | **Locked Cups (`GUI 17`) & Missing Tracks** | Temporarily unlock only **valid, complete** cups on `GUI 17`; keep any cup with missing tracks locked/blocked right at `GUI 17` (plus a confirm-time check for `-dev`/`RVCHAMPION`); restore original profile unlock flags upon leaving `GUI 17`, on `on_quit()`, and in `shutdown()`. |
| 5 | **Native Menu Chain** | `GUI 20` (borrowing native **Championship** button from `GUI 2` — zero conflict with `CargameMode`, auto-localized) → `GUI 17` (Cup) → `GUI 3` (Difficulty) → `GUI 4` (Names) → `GUI 5/24` (Cars) → Pre-Start Settings (intercepting `GUI 6`). Temporarily disables `random_cars` and `random_tracks` during setup and restores them afterward. |
| 6 | **Skip Track (Pause Menu)** | Pause Menu (`GUI 1`) replaces `Next Track` with localized `Skip Track`, confirms via `GUI 21`, awards `+0` points to all racers (humans + CPUs), and displays Cup Standings marked `"TRACK SKIPPED"` before advancing. `Restart` remains unlimited. |
| 7 | **Starting Grid (Race 2+)** | **Reverse Championship Standings** (cup leader starts last, last place starts 1st), applied in `on_race_start()` by mapping initial grid slot coordinates. |
| 8 | **Debounce & Entry File** | `~0.6s` input debounce on post-race / standings / podium transitions; single top-level entry script `mods/splitscreen_championship.lua` replacing `mods/splitscreen_championship/main.lua`. |
| 9 | **Natural All-Cars Finish Flow** | When all cars finish naturally (including 0-CPU human-only races), stay on RVGL's native race results until any player presses `Enter` / `FIRE` (after debounce) before opening Cup Standings. |
| 10 | **CPU Car Pool & Custom Cars** | Default to Cup `Classes` ratings from `cups/<folder>.txt` (vanilla tier fallback), plus `Match Players`, `Any Rating (Wildcard)`, forced specific car ratings (`Rookie`, `Amateur`, `Advanced`, `Semi-Pro`, `Pro`, and `Super Pro` — hidden when `Stock Only` is selected or no CPU-selectable `Super Pro` cars exist, with automatic fallback to `Pro`), and optional `Clockwork Carnage` (shown only when at least one `Rating -221` car is installed; uses `wincar`–`wincar4` on `Stock Only` and all `-221` cars + `wincar`–`wincar4` on `Stock + Custom`, bypassing `CPUSelectable`), alongside a **Stock-only / Stock+Custom** toggle in Pre-Start Settings (defaulting to `ml.is_championship_custom_cars_enabled()`). |
| 11 | **Point System Configuration** | Built-in presets (`Cup Default`, `Classic Re-Volt`, `Extended 12-Car`, `F1-Style`) plus optional user-editable `mods/splitscreen_championship_data/point_schemes.txt`. |
| 12 | **Deployment & Testing Workflow** | Parameterized deploy helper `scripts/deploy.ps1 -RvglDir "<path>"` (no hardcoded paths in git) + `RVGL.exe -dev` `Ctrl + M` hot-reload and `modloader.log` diagnostics. |

---

## 3. RVGL Lua Modloader API Limitations & Workarounds

1. **Mirrored / Reversed Cup Stages:** `ml.start_race()` has no parameters for track direction/mirroring. Stages flagged `mirrored`/`reversed` run in **Normal** direction with an explicit badge in the Pre-Start Cup Summary.
2. **Native Podium Cutscene:** Unavailable from Lua; rebuilt in the frontend with `car_id = 0, 1, 2` wincars, continuous camera framing, optional Cup trophy (`ml.spawn_object(48, ...)`), and 2D fallback on custom frontends.
3. **Unfinished CPUs in Native Race HUD:** Lua cannot edit RVGL's built-in end-of-race table; pressing `Enter` / `FIRE` snapshots finished times (`ml.get_leaderboard_time(rank)` + lap timestamps) and monotonic estimated times for unfinished CPUs, halts cars (`controller = 0`), hides HUD, suppresses RVGL's post-race GUI, and opens Cup Standings.
4. **No `ml.set_racing_player_count()`:** Enforced via Resume player-count mismatch guard (`ml.get_racing_player_count() == saved.player_count`).
5. **Button String API Alias:** Uses `ml.get_gui_button_string_id or ml.get_gui_button_text`.
6. **Modpack Coexistence:** Borrows `GUI 2`'s native Championship button (avoiding `CargameMode`'s `{0, 0}` mutation) and restores cup unlocks immediately upon leaving `GUI 17` (preventing false unlocks in `AdditionalUnlocks`).

---

## 4. Target File Layout & Internal Architecture

### 4.1 Dependencies
```lua
--@require custom_gui_utility.lua
local draw_frame           = ml.get_shared_function("custom_gui_utility::draw_frame")
local draw_panel           = ml.get_shared_function("custom_gui_utility::draw_panel")
local draw_frame_text_box  = ml.get_shared_function("custom_gui_utility::draw_frame_text_box")
local draw_carbox_by_model = ml.get_shared_function("custom_gui_utility::draw_carbox_by_model")
```

### 4.2 Repository & Runtime Files
- `mods/splitscreen_championship.lua` — Single top-level mod script.
- `scripts/deploy.ps1` — Parameterized deploy helper for copying to an external RVGL installation and verifying prerequisites.
- `mods/splitscreen_championship_data/save_state_<profile>.txt` — Runtime per-profile auto-save.
- `mods/splitscreen_championship_data/point_schemes.txt` — Optional user-defined custom point schemes (`Name=p1,p2,...`).
- `README.md`, `docs/INSTALLATION.md`, `docs/USAGE.md`, `docs/MODIFICATION_PLAN.md` — Updated documentation.

### 4.3 Internal Modules
1. **`Locale`**: Multi-language UI text (`English` + `Polski`, safe sprite-font formatting).
2. **`CupParser`**: Stage validation (RVGL API + `cups/<folder>.txt` cross-check), `NumCars`, `Points`, 6-rating `Classes`, optional `Pickups`, vanilla fallbacks.
3. **`PointSchemes`**: `Cup Default`, built-in presets, and optional `point_schemes.txt`.
4. **`SettingsBackup`**: Clean save/restore of RVGL settings, cup unlocks, `GUI 1` string, screensaver, and wincars across completion, abort, `on_profile_change()`, `on_quit()`, and `shutdown()`.
5. **`RosterManager`**: Fixed slot-based Human + CPU roster, rating-weighted selection, tie-breakers (`Points DESC → Wins DESC → Best Place ASC → Last Place ASC`), and Race 2+ Reverse Standings grid placement.
6. **`Persistence`**: Per-profile save/load with player-count mismatch guard.
7. **`MenuFlow`**: `GUI 20` injection, `GUI 17 → 3 → 4 → 5/24` navigation & `Esc` recovery, `GUI 6` interception, `GUI 1` `Skip Track` override, and isolated `GUI 21` prompts.
8. **`UI` (`CustomGuiUtility`)**: Pre-Start Settings, Waiting-for-Confirm prompt, Animated Standings (`Pre-Tally → Tallying → Final`), and 3D Frontend Podium + 2D fallback + Final Standings overlay.

---

## 5. Verification Checklist (`RVGL.exe -dev`)

1. `GUI 20` Championship button injection & coexistence with `cargame_mode.lua` (English & Polish).
2. Full menu flow & `Esc` back-navigation (`GUI 20 → 17 → 3 → 4 → 5/24 → Pre-Start`) for 2–4 players, including missing-track blocking at `GUI 17`, search guards, and unlock/setting restoration.
3. Vanilla + custom cup parsing (`Classes`, `NumCars`, `Points`, Stock/Custom pool, `point_schemes.txt`).
4. Persistent opponent models/skins across stages and Pause → Restart, plus Race 2+ Reverse Championship Standings grid.
5. Native results hold on both natural finish and unfinished-CPU skip via `Enter`/gamepad `FIRE`, monotonic estimated times, animated `+1` tallying & live row reordering, and `~0.6s` debounce.
6. Pause Menu `Skip Track` localization, `GUI 21` `No`/Esc re-pause, `Yes` `+0` skip, unlimited `Restart`, and mid-race `Quit` checkpoint preservation.
7. 3D Frontend Podium wincar height sorting (`0, 1, 2`), continuous camera framing, `< 3` racers handling, clean exit restoration, and 2D custom-frontend fallback.
8. Save/Resume across full RVGL restart, player-count mismatch notice, and `on_profile_change()` isolation.
