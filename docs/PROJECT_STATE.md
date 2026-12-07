# RVGL Split-Screen Championship — Project Status & Roadmap

> Compact engineering handoff and development status tracker. See [ARCHITECTURE.md](ARCHITECTURE.md) for the complete code reference of `mods/splitscreen_championship.lua`.

---

## 1. Current Project Snapshot

- **Target Environment:** Standalone RVGL Build `23.1030a1` (win64) + [RVGL Lua Modloader](https://www.revoltworld.net/dl/rvgl-lua-modloader/) (Lua 5.4) + mandatory external `CustomGuiUtility` (`mods/custom_gui_utility.lua` + `mods/images/spruwire_white.png`).
- **Implementation:** Single modular Lua script `mods/splitscreen_championship.lua` (~5,217 lines, 9 internal modules + `DevCalib` `-dev` helper + 11 Modloader callbacks).
- **Documentation Suite (English):**
  - `README.md` — Project overview, features, requirements, quick start, and limitations.
  - `docs/INSTALLATION.md` — Prerequisites (including Standalone RVGL requirement), deployment script, custom `point_schemes.txt`, and `-dev` workflow.
  - `docs/USAGE.md` — Complete gameplay guide, Pre-Start rules, controls, pause menu, scoring/tie-breakers, and Save/Resume.
  - `docs/ARCHITECTURE.md` — Technical documentation of `mods/splitscreen_championship.lua`.
  - `docs/PODIUM_SCENE.md` — Dedicated Finale / Podium Ceremony rework plan & technical specification.
  - `docs/PROJECT_STATE.md` — This status & roadmap tracker.
- **Deployment Helper:** `scripts/deploy.ps1 -RvglDir "<path>" [-RemoveLegacyMain]`.

---

## 2. Verified Live (`rvgl.exe -dev`)

- **Menu Integration & Navigation (PASS):** `GUI 20` native Championship button, `GUI 17` cup selection, missing-track cup locking + warning, P1/P2 name & car selection, Pre-Start Settings, and full `Esc` back-navigation across all menus with zero loops.
- **Full Championship Flow (PASS):** Multi-stage custom cup, natural all-car finish, forced unfinished-CPU finish (0 crashes), 3-phase points tally (`0.30s` tick), Reverse Championship Grid on Stages 2+, and `1.0s` stage transition fade.
- **Pause Menu & Restarts (PASS):** `Skip Track` (mid-cup & final stage, `+0` pts, advances to podium), mid-race `Restart` preserving roster & laps, and skipping a 1-track cup (0-point tie, no crash).
- **Finish-Line Accuracy (PASS — verified via `modloader.log`):** Exact finish-crossing capture (`cap_time` matches RVGL `lb_time` to `0.000s` across all 16 cars, immune to post-finish AI rank drift).

---

## 3. Known Open Issues

1. **Animated Post-Race Cup Standings UX/Visual Redesign:** Functional logic works, but the visual layout and animation polish of `POST_RACE_PRE_TALLY` / `POST_RACE_TALLYING` / `POST_RACE_FINAL` still need a dedicated UX/UI overhaul once remaining functional tests wrap up.
2. **3D Frontend Podium Ceremony Rework (see [PODIUM_SCENE.md](PODIUM_SCENE.md)):**
   - The legacy single-camera podium is scheduled for a full 12-stage rework documented in [PODIUM_SCENE.md](PODIUM_SCENE.md) (`CAMPOS` camera transitions, sequential 3rd → 2nd → 1st XZ-locked car drops, descending Cup trophy `object_id = 48`, celebratory VFX, split-screen winner messages, and full-screen final standings over the live podium).
   - Known technical items carried into that rework: stock frontend wincars spawn off-stage at identical `y = -250.0` (`(-1600, -250, -1100)`, `(-1700, -250, -1200)`, `(-1500, -250, -1000)`), and `ml.spawn_object(48, ...)` logs a non-fatal `[WARNING] Object 52 Reverse-Pointer mismatch! Using Wrapper Math.`.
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
- [ ] **Podium Visual Inspection:** Inspect 3D frontend podium framing and 2D fallback on a custom frontend.

### B. Polish, Fixes & Code Cleanup
- [ ] **Redesign Animated Real-Time Cup Standings Screen:** Overhaul layout, animations, readability, and polish for `POST_RACE_PRE_TALLY` / `POST_RACE_TALLYING` / `POST_RACE_FINAL`.
- [ ] **Calibrate & Verify Reworked Finale / Podium Ceremony (see [PODIUM_SCENE.md](PODIUM_SCENE.md)):** Core 12-stage ceremony, `PODIUM_CONFIG`, `CAMPOS` parser, 2D fallback, full-screen Stage 11 standings, and `-dev` calibration helpers (`F6`/`F7`/`F8`) are implemented; run live `-dev` calibration to lock exact stock `levels/frontend` `CAMPOS`, pedestal positions, Cup `48` tier flags, and VFX offsets.
- [x] **Add `gfx/font.bmp` Runtime Guard:** Detect missing `gfx/font.bmp` at init (and on zero-width runtime measurement), log a clear Standalone-RVGL warning to `modloader.log`, and automatically fall back to `ml.draw_text()` / `ml.measure_text()` with dynamic scale calibration.
- [ ] **Deduplicate Stage-Advance Save Call:** Remove redundant `Persistence.save()` between `finalize_tally()` and `start_current_stage()`.
