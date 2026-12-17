# RVGL Split-Screen Championship — Project Status & Roadmap

> Compact engineering handoff and development status tracker. See [ARCHITECTURE.md](ARCHITECTURE.md) for the complete code reference of `mods/splitscreen_championship.lua`.

---

## 1. Current Project Snapshot

- **Target Environment:** Standalone RVGL Build `23.1030a1` (win64) + [RVGL Lua Modloader](https://www.revoltworld.net/dl/rvgl-lua-modloader/) (Lua 5.4) + mandatory external `CustomGuiUtility` (`mods/custom_gui_utility.lua` + `mods/images/spruwire_white.png`).
- **Implementation:** Single modular Lua script `mods/splitscreen_championship.lua` (~10,406 lines, 162/200 top-level locals, 9 internal modules + `DevCalib` `-dev` helper + 11 Modloader callbacks).
- **Documentation Suite (English):**
  - `README.md` — Project overview, features, requirements, quick start, and limitations.
  - `docs/INSTALLATION.md` — Prerequisites (including Standalone RVGL requirement), deployment script, custom `point_schemes.txt`, and `-dev` workflow.
  - `docs/USAGE.md` — Complete gameplay guide, Pre-Start rules, controls, pause menu, scoring/tie-breakers, and Save/Resume.
  - `docs/ARCHITECTURE.md` — Technical documentation of `mods/splitscreen_championship.lua`.
  - `docs/PODIUM_SCENE.md` — Dedicated Finale / Podium Ceremony technical specification, `PODIUM_CONFIG` reference, and `-dev` calibration guide.
  - `docs/PROJECT_STATE.md` — This status & roadmap tracker.
- **Deployment Helper:** `scripts/deploy.ps1 -RvglDir "<path>" [-RemoveLegacyMain]`.

---

## 2. Verified Live (`rvgl.exe -dev`)

- **Menu Integration, Unified Cup Selection & Camera Pulse (PASS):** `GUI 20` native Championship button (targeted `gui20_override`), unified `SELECT_CUP` browser (Vanilla `[STOCK]` + Game `[cups/]` + Mod `[mod cups/]`), `GUI 17` custom-cup frontend camera glide with preserved frame color and restored Single-Player cup cursor, rapid entry/back-navigation softlock-free (`is_frontend_setup_state()` bypass + cancellable transitions/watchdogs), P1–P4 setup, Pre-Start Track Management & Save the Cup, and full `Esc` back-navigation across all menus with zero loops.
- **Full Championship Flow (PASS):** Multi-stage custom cup, natural all-car finish, forced unfinished-CPU finish (0 crashes), 3-phase points tally (`0.30s` tick), Reverse Championship Grid on Stages 2+, and `1.0s` stage transition fade.
- **Pause Menu & Restarts (PASS):** `Skip Track` (mid-cup & final stage, `+0` pts, advances to podium), mid-race `Restart` preserving roster & laps, and skipping a 1-track cup (0-point tie, no crash).
- **Finish-Line Accuracy (PASS — verified via `modloader.log`):** Exact finish-crossing capture (`cap_time` matches RVGL `lb_time` to `0.000s` across all 16 cars, immune to post-finish AI rank drift).
- **Reworked 12-Stage Finale / Podium Ceremony (PASS on stock `levels/frontend`):** Verified `CAMPOS` camera glides, calibrated `stock_campos` / `stock_pedestals` / `trophy` coordinates, native `gfx/font.bmo` big red `3rd`/`2nd`/`1st` badges + borderless names, flicker-free native-gravity drops with AI disabled (`controller = 0`), `PODIUM`-aimed Cup trophy (`48`), Sparks (`16`) & Fireworks (`19`) VFX, 4-step sequential 2-line translucent-strip victory messages, Stage 11 full-screen Final Standings, smooth `EXIT_CAM_GLIDE` return to `GUI 0`, and 2-car real Cup completion (skipping 3rd place cleanly).

---

## 3. Known Open Issues

1. **Animated Post-Race Cup Standings UX/Visual Redesign:** Functional logic works, but the visual layout and animation polish of `POST_RACE_PRE_TALLY` / `POST_RACE_TALLYING` / `POST_RACE_FINAL` still need a dedicated UX/UI overhaul once remaining functional tests wrap up.
2. **Non-Fatal Trophy Object Warning:** `ml.spawn_object(48, ...)` (Cup trophy in Stage 6.8) logs a harmless `[WARNING] Object 52 Reverse-Pointer mismatch! Using Wrapper Math.` in `modloader.log` (visual spawns and animates cleanly).
3. **Redundant Double Save on Stage Advance:** `Persistence.save()` is called in both `finalize_tally()` and `start_current_stage()`, producing two identical `Saved championship progress` log entries per stage transition (harmless, minor cleanup).

---

## 4. Remaining Tasks

### A. Live Verification Checklist (`rvgl.exe -dev`)
- [ ] **Extended 17–30 Car Grids (`ml.spawn_car`):** Verify 17–24 (4-col) and 25–30 (5-col) car championships on rotated/sloped tracks, Stage 1 back-of-grid placement, Stage 2+ Reverse Grid, Pause → Restart re-spawning, finish-line tracking for `car_id = 16..29`, `Extended 20-Car` point scheme, and scrollable Post-Race & Podium standings (`UP/DOWN`, `LEFT/RIGHT`).
- [ ] **CPU Car Class Selectors:** Verify forced ratings (`Rookie`–`Pro`), conditional `Super Pro` (`Stock + Custom` + CPU-selectable Super Pro cars, auto-clamping to `Pro` on `Stock Only`), conditional `Clockwork Carnage` (`Rating -221` detection, `wincar`–`wincar4` on `Stock Only`, `-221` + `wincar`–`wincar4` on `Stock + Custom`), and `Ufo` / `Trolley` single-model pools.
- [ ] **Save & Resume:** Quit mid-cup (and full RVGL restart), confirm `GUI 21` Resume prompt restores cup, stage, roster, and points; verify mid-race Quit preserves last checkpoint without scoring.
- [ ] **Player-Count Mismatch Guard:** Attempt resuming a 2P save while in 3P/4P split-screen (`GUI 23` warning box).
- [ ] **3–4 Player Split-Screen & Profile Switch:** Verify 3P/4P setup, HUD/controls, and `on_profile_change()` state reset and save isolation.
- [ ] **Custom `point_schemes.txt` & Polish UI:** Verify custom point file loading and Polish (`Polski`) strings across all screens.
- [ ] **Mod Coexistence:** Verify side-by-side operation with `cargame_mode.lua` and `additional_unlocks.lua`.
- [ ] **Stage 12 All-Races Summary (`FINAL_RACE_SUMMARY`):** Verify live via `F8` mock podium and a real multi-stage cup (including Save/Resume persistence of `stage_history=`, track `gfx` thumbnails, green `(+pts)` / grey `(+0)` / `SKIP` cells, 2D scrolling with frozen left/right columns, and `ENTER`/`ESC` flow).
- [ ] **CPU Custom Skins & Deleted-Skin Fallback:** Verify `CPU Custom Skins` (`Stock Only` vs `Use Custom Skins`, persisted per profile), confirm randomized CPU skins persist across stages, restarts, extended `17–30` spawns, Save/Resume, and Podium, and verify fallback to skin `0` when a saved `skin_id` exceeds `ml.get_car_model_total_skins(mid)`.
- [ ] **Per-Profile Pre-Start Settings Persistence:** Verify saving on **START CHAMPIONSHIP** and on `Esc` / `B` back-navigation, restoring across cups & restarts, profile isolation (`on_profile_change`), clamping `CPU Opponents` across player counts (e.g. 28 CPUs in 2P → 26 CPUs in 4P), custom `point_schemes.txt` name resolution & fallback, and conditional CPU class fallback (`Super Pro` → `Pro`, unavailable `Clockwork`/`Ufo`/`Trolley` → `Cup Classes`).
- [ ] **Pre-Start UI Overhaul & CUP Track Management (Full Live Pass):** Verify Blue/Red/Yellow button selection contrast, `CPU Opponents` total format & `Forced <N>` Laps, bottom-aligned 1–4 player spacing, `Left`/`Right` track scrolling on Start, native negative-UV thumbnail flip (`UI.TRACK_THUMB_USE_UV_FLIP = true`) in both Pre-Start and Podium Stage 12, full Track Management flow (`+ Add new track` Normal 3L / Sprint 1L, `Change map` with `LShift ±10` + `tvstatic.wav` + Mirror/Reverse `N/A` check, `Change laps` unlock/lock, `Move map` accept/revert, `Remove map` 1-track lock), `(CR)` / `(MOD)` suffixes across Pre-Start/Standings/Save/Podium, and `Reset to Cup defaults` Yes/No confirmation modal.
- [ ] **Unified Split-Screen Cup Selector & Save the Cup (Edge-Case Pass):** Verify `TAB`/`Y` source filtering (`All`/`Game`/`Mod`), live multi-word keyboard typing (`W/A/S/D/Space`), greyed 0-match filter + `wavs/boxslide.wav`, two-step `Esc` clear/exit, missing-track `(MISSING)` preview rows, `Save the Cup` lock/Pre-Save/overwrite/export flow, vanilla-only `GUI 7` camera fallback (`<= 4` cups), and copying exported `.txt` into `<RVGL>/cups/`.
- [ ] **Podium Edge-Case Verification:** Verify 3+ car real Cup podium (including 3rd-place pedestal height `y = -450.9` with heavy cars like Col. Moss) and custom frontend 2D Gold/Silver/Bronze cards fallback.

### B. Polish, Fixes & Code Cleanup
- [ ] **Redesign Animated Real-Time Cup Standings Screen:** Overhaul layout, animations, readability, and polish for `POST_RACE_PRE_TALLY` / `POST_RACE_TALLYING` / `POST_RACE_FINAL`.
- [x] **Rebuild & Calibrate Finale / Podium Ceremony (see [PODIUM_SCENE.md](PODIUM_SCENE.md)):** Implemented full 12-stage ceremony on stock `levels/frontend` + 2D Gold/Silver/Bronze fallback cards on custom frontends, `PODIUM_CONFIG` static tuning block, calibrated `stock_campos` / `stock_pedestals`, native `gfx/font.bmo` `3rd`/`2nd`/`1st` badges, flicker-free AI-disabled native car drops, `PODIUM`-aimed descending Cup trophy, Sparks & Fireworks VFX, 4-step sequential 2-line victory messages, full-screen scrollable Stage 11 Final Standings, smooth `EXIT_CAM_GLIDE` back to `GUI 0`, and `-dev` calibration & Object/VFX Lab tools (`F6`/`F7`/`F8`).
- [x] **Add `gfx/font.bmp` Runtime Guard:** Detect missing `gfx/font.bmp` at init (and on zero-width runtime measurement), log a clear Standalone-RVGL warning to `modloader.log`, and automatically fall back to `ml.draw_text()` / `ml.measure_text()` with dynamic scale calibration.
- [x] **Add Stage 12 2D-Scrollable All-Races Summary & Race History Persistence:** Added 2D per-race position/points recording (`App.stage_results` + `stage_history=` save lines), cached track `gfx/<folder>` thumbnail loader, new Stage 12 (`FINAL_RACE_SUMMARY`) between Stage 11 and exit glide with frozen left/right panes, 2D `ml.set_clip_rect` scrolling (`UP/DOWN` cars, `LEFT/RIGHT` tracks), English/Polish strings, and multi-track `-dev` `F8` mock history.
- [x] **Add Per-Profile Pre-Start Settings Persistence:** Added `prestart_settings_<profile>.txt` (`PRESTART_SETTINGS_VERSION = 1`), saving Pre-Start options on **START CHAMPIONSHIP** and when backing out with `Esc` / `B`, and restoring with full clamping/validation (player-count `MAX CPU`, `MAX_LAPS_OVERRIDE`, language-safe built-in & name-matched custom point schemes, and catalog/pool-validated CPU Car Class fallbacks).
- [x] **Add `CPU Custom Skins` Option & Missing-Skin Fallback:** Added Pre-Start toggle (`Stock Only` / `Use Custom Skins`, default `Use Custom Skins`, persisted per profile) randomizing CPU skins across `0..total_skins` (preferring unique skins per model), preserving them across stages, extended spawns, Save/Resume, and Podium, and falling back to skin `0` via `sanitize_car_skin_id()` whenever a saved/assigned skin is unavailable.
- [x] **Externalize & Randomize Stage 9 Podium Messages (`podium_messages.txt`):** Moved the 4 Stage 9 podium message categories (`[winner]`, `[podium]`, `[below_podium]`, `[all_below_podium]`) into a language-independent external file `mods/splitscreen_championship_data/podium_messages.txt` (reloaded fresh per podium ceremony, supporting multiple lines per category with per-cup randomization, UTF-8 BOM + Polish diacritic support, safe `%` handling, `deploy.ps1` non-destructive deployment, and clean EN/PL `Locale` fallbacks).
- [x] **Pre-Start UI Overhaul & Interactive CUP Track Management:** Overhauled Pre-Start Left/Right panels (`CPU Opponents` total count format, `Forced <N>` laps, 3-button action bar `Edit Cup Tracks` / `Save the Cup` / `Reset to Cup defaults` with border-only unselected vs filled selected scheme, bottom-aligned 1–4 player block, scrollable selectable track list with M/R/MR `gfx` thumbnails shared with Podium Stage 12 & `{96C8FF}` lap colors, dynamic `(CR)`/`(MOD)` title suffixes carried everywhere, full `LEFT_TRACKS` / `TRACK_ACTION_MENU` / `EDIT_MAP` (`tvstatic.wav` + RVGL reversed-track `N/A` detection) / `EDIT_LAPS` / `MOVE_MAP` editor with `MAX_CUP_STAGES = 50`, and `CONFIRM_RESET` Yes/No modal restoring tracks, cup defaults, and `Stock Only` Pool/Skins).
- [x] **Unified Split-Screen Cup Selector & Save the Cup (`cups/` + `mods/splitscreen_championship_data/cups/`):** Merged standard and mod-saved cups into a unified `CustomGuiUtility` Cup Selector exclusively for Split-Screen Championship (Vanilla `[STOCK]` Gold → Game `[cups/]` Cyan-Blue → Mod `[mod cups/]` Green, `TAB`/`Y` source filter, live multi-word keyboard search with greyed 0-match state + `wavs/boxslide.wav`, two-step `Esc` clear/exit, in-order missing-track rows with raw names + prominent red `(MISSING)`), alongside the full Pre-Start `Save the Cup` workflow (`SAVE_BLOCKED`, `SAVE_CUP_FORM`, `SAVE_CONFIRM_OVERWRITE`, pure RVGL `.txt` export).
- [x] **Menu Transition Softlock Fix & Cup View Frontend Camera:** Fixed disappearing GUI / softlock on rapid entry/back-navigation (`MenuFlow.is_frontend_setup_state()` bypassing stuck frontend `ml.is_in_loading_screen()`, targeted `SettingsBackup.set_gui20_override()` on `GUI 20` Championship button, preserved `App.gui20_response_id`, cancellable sequence-guarded `schedule_menu_transition()` + `0.75s` watchdog, `GUI 3` `PrevMenu == -1` recovery, and rate-limited `ml.close_gui()`), and added immediate `GUI 17` custom-cup (`total_cups - 1`, `GUI 7` fallback) frontend camera glide with preserved `ml.get_gui_color()` theme color and restored Single-Player cup selection (`162 / 200` top-level locals).
- [ ] **Deduplicate Stage-Advance Save Call:** Remove redundant `Persistence.save()` between `finalize_tally()` and `start_current_stage()`.
