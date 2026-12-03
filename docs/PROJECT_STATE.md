# RVGL Split-Screen Championship — Project State & Handoff

> Compact starting point for future development sessions. Reflects repo branch `master` at commit `21e6613`.

---

## 1. Current Project State & Architecture

### Target Environment
- **Game:** RVGL Build `23.1030a1` (win64), **standalone installation** (not RVGL Launcher).
- **Runtime:** [RVGL Lua Modloader](https://www.revoltworld.net/dl/rvgl-lua-modloader/) (`SDL2.dll` proxy, Lua 5.4).
- **Mandatory External Utility:** `CustomGuiUtility` (`mods/custom_gui_utility.lua` + `mods/images/spruwire_white.png`), consumed strictly via `--@require custom_gui_utility.lua` and `ml.get_shared_function(...)` — **never** vendored into this repo.

### Repository Layout (`RVGL-Split-Screen-Championship/`)
- `mods/splitscreen_championship.lua` (~2,900 lines) — single-file modular Lua script implementing the entire mod.
- `scripts/deploy.ps1` — parameterized PowerShell deployer (`-RvglDir "<path>" [-RemoveLegacyMain]`); verifies Modloader + `CustomGuiUtility` before copying.
- `docs/MODIFICATION_PLAN.md` — full specification & design reference.
- `docs/INSTALLATION.md`, `docs/USAGE.md`, `README.md` — end-user docs (Polish/English).
- `docs/PROJECT_STATE.md` — this handoff summary.

### Script Architecture (`mods/splitscreen_championship.lua`)
Organized into 9 logical modules + Modloader callbacks (`init`, `update`, `on_level_start`, `on_race_start`, `on_car_lap_complete`, `on_car_track_zone_change`, `on_gui_response`, `on_key_pressed`, `on_profile_change`, `on_quit`, `shutdown`):

1. **Constants & Compatibility Wrappers:** SDL keycodes, SFX IDs, theme colors, `sprite_safe()` (strips Polish diacritics for `gfx/font.bmp`), `safe_atan2()` (Lua 5.4), `get_gui_button_str_id()` wrapper, `ensure_gui_utility()`.
2. **Module 1 — `Locale`:** Dynamic EN (`English`) & PL (`Polski`) strings (67 keys each) selected via `ml.get_game_language()`.
3. **Module 2 — `CupParser`:** Reads RVGL cup metadata + parses `cups/<folder>.txt` (`NUMCARS`, `POINTS`, `CLASSES`, `PICKUPS`, `STAGE`). Validates every stage against loaded RVGL levels; flags missing-track cups before unlock.
4. **Module 3 — `PointSchemes`:** Built-in presets (`Cup Default`, `Classic Re-Volt`, `Extended 12-Car`, `F1-Style`) + optional user file `mods/splitscreen_championship_data/point_schemes.txt`.
5. **Module 4 — `SettingsBackup`:** Snapshots & safely restores RVGL user settings (`laps`, `cars`, `pickups`, `multiplayer_cpu`, `random_cars`, `random_tracks`, `screensaver`), temporary cup unlocks, Pause menu string/override, standings override, track SFX mute, and podium scene on exit/profile switch/shutdown.
6. **Module 5 — `RosterManager`:** Builds fixed Human (`car_id = 0..P-1`) + CPU (`car_id = P..N-1`) roster once per cup using Cup `CLASSES` / Match Players / Wildcard / forced specific rating (`Rookie`–`Pro`, conditional `Super Pro` when `Stock + Custom` + CPU-selectable `Super Pro` cars exist, and conditional `Clockwork Carnage` when `Rating -221` cars exist — using `wincar`–`wincar4` on `Stock Only` and all `-221` + `wincar`–`wincar4` on `Stock + Custom`, ignoring `CPUSelectable`) + Stock-only or Stock+Custom pool; enforces models/skins on every race start & restart; applies **Reverse Championship Grid** (cup leader starts last) on Stage 2+.
7. **Module 6 — `Persistence`:** Per-profile save/load (`SAVE_VERSION = 2`) in `mods/splitscreen_championship_data/save_state_<profile>.txt`. Supports Resume prompt (`GUI 21`) with player-count mismatch guard (`GUI 23`), mid-race Quit checkpoint preservation, and auto-clear on completion.
8. **Module 7 — `Podium`:** Returns to `levels/frontend`; swaps frontend wincars (`car_id 0..2`) to Top 3, rotates them with live camera framing + optional trophy (`spawn_object(48)`), and falls back to 2D Gold/Silver/Bronze cards on custom frontends.
9. **Module 8 — `MenuFlow`:** Injects native Championship button (borrowed from `GUI 2 btn[1]`, `string_id = 20`) onto `GUI 20`; routes `GUI 20 -> 17 -> 3 -> 4 -> 5/24 -> intercept GUI 6 -> PRE_START_SETTINGS`; manages Pause Menu (`GUI 1 btn[2]`, `string_id = 124`) `Skip Track` replacement + `GUI 21` confirmation.
10. **Module 9 — `UI`:** 100% `CustomGuiUtility`-based rendering for Pre-Start Settings, Wait-for-Confirm banner, 3-phase Post-Race Standings (`PRE_TALLY` -> `TALLYING` -> `FINAL`), `1.0s` Stage Transition Fade, and Podium Overlay.

### State Machine
`IDLE` → `RESUME_PROMPT` / `SELECT_CUP` → `SELECT_DIFFICULTY` → `SELECT_NAMES` → `SELECT_CARS` → `PRE_START_SETTINGS` → `LOADING_RACE` → `RACING` → `WAITING_FOR_CONFIRM` → `POST_RACE_PRE_TALLY` → `POST_RACE_TALLYING` → `POST_RACE_FINAL` → `STAGE_TRANSITION_FADE` → *(loop `LOADING_RACE` or `RETURNING_TO_PODIUM` → `PODIUM_CEREMONY` → `IDLE`)*.  
*(Transient guard state: `TRANSITIONING` for 60ms deferred `ml.open_gui()` transitions.)*

### Verified Live So Far (`rvgl.exe -dev`)
- **Test 1 (PASS):** `GUI 20` Championship button, `GUI 17` cup selection, missing-track cup locking + warning, P1/P2 name & car selection, Pre-Start Settings, full `Esc` back-navigation across all menus with zero loops.
- **Test 2 (PASS):** Full 3-stage custom cup, natural all-car finish, forced unfinished-CPU finish (0 crashes), 3-phase points tally, Reverse Championship Grid on Stages 2–3, `1.0s` fade transition.
- **Test 3 (PASS):** Pause Menu `Skip Track` (mid-cup & final stage, +0 pts, advances to podium), mid-race `Restart`, skipping a 1-track cup (0-point tie, no crash).
- **Leaderboard/Position Fix (PASS — verified via `modloader.log`):** Exact finish-crossing capture (`cap_time` matches RVGL `lb_time` to `0.000s` across all 16 cars, completely immune to post-finish live rank drift).

---

## 2. Key Design & Engineering Decisions (with Reasons)

| Decision | Reason |
|---|---|
| **Implement Split-Screen Cup as chained Split-Screen Single Races (`game_mode = 15`)** | RVGL has no native split-screen championship mode; `game_mode = 15` natively supports 2–4 local players + AI opponents. |
| **Consume `CustomGuiUtility` via `--@require` & shared functions** | Repo/ecosystem rule (`ExistingMods/Utils/DESCRIPTION.md`): avoids duplicating shared UI code and preserves compatibility with other Lua mods. |
| **Hardcode primary RVGL string IDs (`GUI 2 btn[1] sid=20`, `GUI 1 btn[2] sid=124`) with keyword fallback** | Multilingual reliability (verified on both EN & PL builds) and coexistence with mods like `CargameMode` that also inject onto `GUI 20`. |
| **Deferred `60ms` `ml.open_gui()` transitions (`TRANSITIONING`) + `App.menu_stack_dirty` repair chain (`20->19->18->2->0`)** | `ml.open_gui(target)` overwrites RVGL's internal `Menu[target].PrevMenu = current_gui`, which caused multi-node `Esc` loops when called synchronously inside `on_gui_response`. |
| **`Esc` from `PRE_START_SETTINGS` returns to `GUI 3` (Difficulty) instead of `GUI 5`** | Calling `ml.open_gui(5)` directly after dismissing `GUI 6` desyncs RVGL's split-screen `CurrentPlayer` counter, causing a `GUI 4 <-> GUI 5` loop. Returning to `GUI 3` cleanly resets `CurrentPlayer = 0` while preserving entered names/cars. |
| **Never call `ml.set_car_controller(cid, 0)` on active cars at race end** | Stripping controllers mid-finish while RVGL's split-screen finish routine was running caused a C++ engine crash 1–2s after forcing unfinished CPUs to finish. Replaced with full-screen dim overlay + `ml.enable_hud(false)` + `ml.start_gui_override()`. |
| **Freeze car finish order & time at the exact crossing instant (`on_car_lap_complete` + `update()` poll)** | RVGL AI keeps driving finished cars after the finish line, so live `ml.get_car_ranking_position(cid)` drifts wildly (e.g., 1st place drifting to 16th within seconds on short tracks). Sorting strictly by crossing sequence `seq` and querying `ml.get_leaderboard_time(final_rank)` *after* sorting guarantees 100% accurate positions & times. |
| **Wait for `Enter`/`FIRE` on RVGL's native end-of-race results before Cup Standings** | Lets players read native race lap/split stats for both natural finishes and forced CPU finishes before transitioning to Cup Standings (`0.60s` input debounce prevents accidental skips). |
| **Keep `scripts/deploy.ps1` parameterized (`-RvglDir`) with zero hardcoded machine paths in Git** | Keeps repo portable across machines/contributors while streamlining `-dev` + `Ctrl + M` testing. |
| **Tally pacing: `TALLY_TICK_SECONDS = 0.30s` and `FADE_SECONDS = 1.00s`** | Tuned from live testing feedback (`0.08s` too fast, `0.70s` too slow; instant stage jump too abrupt). |

---

## 3. Known Issues, Limits & Restrictions

### RVGL / Lua Modloader / Lua 5.4 Restrictions
1. **No `mirrored` / `reversed` flags in `ml.start_race()`:** Verified across the full Modloader API. Mirrored/Reversed cup stages run in Normal direction and display a `[NORMAL DIR]` badge + notice in Pre-Start Settings.
2. **Incompatible with RVGL Launcher (`packs/` split installs):** Modloader's `ml.draw_game_sprite_text()`, `ml.draw_image()`, and `ml.read_file()` resolve paths strictly relative to `rvgl.exe`'s directory, **not** RVGL Launcher's virtual pack filesystem. Installing inside `packs/rvgl_win64/` causes missing `gfx/font.bmp` (invisible text), missing carboxes, and missed `cups/*.txt` files. **Standalone RVGL Build `23.1030a1` (win64) is required.**
3. **Bitmap font (`gfx/font.bmp`) glyph limitations:** Polish diacritics (`ą ć ę ł ń ó ś ź ż`) and Unicode symbols may render blank in `ml.draw_game_sprite_text()`; handled via ASCII `sprite_safe()` sanitization.
4. **Lua 5.4 runtime:** `math.atan2` is removed (wrapped via `safe_atan2`); `ml.get_gui_button_string_id` vs documented `ml.get_gui_button_text` wrapped defensively.
5. **Frontend-only API guards:** `ml.set_frontend_selected_carbox` / `ml.set_frontend_selected_skin` error if called while `ml.is_in_race() == true` (guarded with `if not in_race`).
6. **File I/O sandbox:** `ml.write_file` / `ml.create_dir` can only write inside `mods/`.

### Known Issues Still Open
1. **Animated Real-Time Cup Standings Screen needs UX/visual redesign:** User noted the current post-race animated standings screen *"is not done well"* — deliberately deferred until functional testing completes.
2. **3D Frontend Podium wincar coordinates & trophy warning:**
   - Logs from `levels/frontend` show all 3 wincars spawn off-stage at identical `y = -250.0` (`(-1600, -250, -1100)`, `(-1700, -250, -1200)`, `(-1500, -250, -1000)`), meaning sorting by `y` does not distinguish 1st/2nd/3rd pedestals and cars are not placed onto the physical toyshop podium steps yet.
   - `ml.spawn_object(48, ...)` (Cup trophy) logs non-fatal `[WARNING] Object 52 Reverse-Pointer mismatch! Using Wrapper Math.`.
3. **No fallback when `gfx/font.bmp` is missing:** Currently `ml.draw_game_sprite_text()` silently draws nothing on broken/Launcher installs instead of logging a clear warning or falling back to `ml.draw_text()`.
4. **Duplicate save log on Stage advance:** `modloader.log` shows two `Saved championship progress` lines per stage transition (once in `finalize_tally()`, once in `start_current_stage()`); harmless but redundant.

---

## 4. Known Tasks Left to Do

### A. Remaining Functional Tests (User Live Verification)
- [ ] **Save & Resume:** Quit mid-cup (and full RVGL restart), confirm `GUI 21` Resume prompt restores exact cup, stage, roster, and points; verify mid-race Quit preserves last checkpoint without scoring.
- [ ] **Player-Count Mismatch Guard:** Attempt resuming a 2P save while in 3P/4P split-screen (`GUI 23` warning box).
- [ ] **3–4 Player Split-Screen & Profile Switch:** Verify 3P/4P setup, HUD/controls, and `on_profile_change()` state reset/save isolation.
- [ ] **Custom `point_schemes.txt` & Polish UI:** Verify custom point file loading and PL strings across all screens.
- [ ] **Mod Coexistence:** Verify side-by-side operation with `cargame_mode.lua` and `additional_unlocks.lua`.
- [ ] **Podium Visual Inspection:** Inspect 3D frontend podium framing & 2D fallback on a custom frontend.

### B. Polish, Fixes & Refinements
- [ ] **Redesign Animated Real-Time Cup Standings Screen:** Overhaul layout, animations, readability, and polish for `POST_RACE_PRE_TALLY` / `POST_RACE_TALLYING` / `POST_RACE_FINAL` (based on user feedback after functional tests).
- [ ] **Fix/Calibrate 3D Frontend Podium:** Place Top 3 wincars on actual `levels/frontend` podium pedestals with calibrated camera pose, and resolve/remove the `spawn_object(48)` reverse-pointer warning.
- [ ] **Add `gfx/font.bmp` missing-file guard + doc warning:** Detect missing `gfx/font.bmp` (log clear RVGL Launcher warning, optional `ml.draw_text()` fallback) and document *"Standalone RVGL only — incompatible with RVGL Launcher"* in `docs/INSTALLATION.md` & `README.md`.
- [ ] **Minor cleanup:** Deduplicate the double `Persistence.save()` call between `finalize_tally()` and `start_current_stage()`; keep `docs/MODIFICATION_PLAN.md` and `docs/USAGE.md` synced with finalized UI/podium behavior.
