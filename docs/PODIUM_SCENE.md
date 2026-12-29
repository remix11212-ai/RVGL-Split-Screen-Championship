# Finale & Podium Ceremony — Technical Specification & Reference

> **Status:** Implemented & Calibrated on stock `levels/frontend` in `mods/splitscreen_championship.lua`.
> This document owns the complete specification, 13-stage state machine, `CAMPOS` camera system, native-gravity car drop mechanics, `gfx/font.bmo` reveal graphics, Cup trophy, VFX, Stage 9–10 sequential message blocks, Stage 11 Final Standings, Stage 12 2D-scrollable All-Races Summary, Stage 13 `GUI 0` return glide, `PODIUM_CONFIG` reference, and `-dev` calibration tooling.

---

## 1. Overview & Features

After the final stage's standings screen, the mod returns to RVGL's active frontend (`levels/<active_frontend>`) and runs a 13-stage cinematic championship finale:

1. **Two-Mode Podium Resolution (Default Stock 3D vs. Custom Frontend 2D Cards):** Runs the full 3D animated ceremony (`PODIUMSTART`, `PODIUM`, `PODIUMVIEW1`–`3`) on stock `levels/frontend` using calibrated `PODIUM_CONFIG.stock_campos` and `stock_pedestals`, and cleanly uses **2D Gold/Silver/Bronze carbox podium cards** + final messages + Final Standings + All-Races Summary on any other (custom) frontend.
2. **Sequential 3rd → 2nd → 1st Reveals:** Smooth cubic `(Eye, Focus)` camera glides, native high-res big red `3rd`/`2nd`/`1st` graphics sliced directly from `gfx/font.bmo` (auto-falling back to `gfx/font.bmp` and bold text) with borderless larger racer names below, flicker-free native-gravity car drops (Clockwork AI disabled via `controller = 0` + torque cutoff), upward Spark Generators (`16`) behind each car on landing, continuous sphere-randomized Fireworks (`19`), and a descending 3D Cup trophy (`object_id = 48`) auto-aimed toward the `PODIUM` camera.
3. **Full Podium Showcase, Victory Messages & Dual Final Tables:** Pulls back to the wide `PODIUM` shot (`15s` clean view with subtle bottom skip hint), reveals up to **4 sequential centered 2-line message blocks** (wrapped in borderless translucent strips) tailored to split-screen & future single-player rosters, then presents **Stage 11 (Final Championship Standings)** followed by **Stage 12 (2D-Scrollable All-Races Summary)** with frozen left/right columns, track `gfx` thumbnails, and color-coded per-race finish/points cells (`1st (+25)`) over the live 3D podium.
4. **Smooth Exit & Full Restoration:** Glides the camera smoothly back to the exact snapshotted `GUI 0` Main Menu camera (`EXIT_CAM_GLIDE`), cleans up all spawned objects, restores all 3 wincars (models, skins, positions, angles, controllers, and drive parameters), and re-opens `GUI 0`.
5. **Consistent Skipping:** `ENTER` / `FIRE` performs two-step smart skipping across every stage and advances Stage 11 → Stage 12 → Exit; `Esc` / `PAUSE` jumps directly from Stages 1–10 into Stage 11 (Final Standings) with all podium props cleanly finalized, and exits straight to Main Menu from either Stage 11 or Stage 12.

---

## 2. Player-Facing Flow & State Machine

All podium sub-states execute while `App.state == "PODIUM_CEREMONY"` via `Podium.rt` (`phase`, `phase_timer`, `reveal_sub`, `cam_anim`, `cars`, `trophy`, `msg_blocks`, `msg_step`).

```mermaid
flowchart TD
    S1["1. INIT_POSE<br/>Settle &amp; snapshot GUI 0 camera;<br/>disable AI &amp; hide wincars 0..2"] --> S2["2. CAM_TO_START<br/>Smooth glide to PODIUMSTART"]
    S2 --> S3["3. CUP_FINISHED<br/>'&lt;Cup&gt; Cup finished!' (4s)"]
    S3 --> S4Check{"Racers &gt;= 3?"}
    S4Check -->|Yes| S4["4. REVEAL_3RD<br/>PODIUMVIEW3 -&gt; 1s -&gt; big red 3rd GFX<br/>-&gt; 1s -&gt; Borderless Name + Native Drop + Sparks -&gt; 5s"]
    S4Check -->|No (e.g. 2 racers)| S5Check{"Racers &gt;= 2?"}
    S4 --> S5Check
    S5Check -->|Yes| S5["5. REVEAL_2ND<br/>PODIUMVIEW2 -&gt; 1s -&gt; big red 2nd GFX<br/>-&gt; 1s -&gt; Borderless Name + Native Drop + Sparks -&gt; 5s"]
    S5Check -->|No (future 1P solo)| S6
    S5 --> S6["6. REVEAL_1ST<br/>PODIUMVIEW1 -&gt; 1s -&gt; big red 1st GFX<br/>-&gt; 1s -&gt; Name + Native Drop + Sparks/Fanfare<br/>-&gt; 3s -&gt; Cup Trophy Descends -&gt; 5s"]
    S6 --> S7["7. CAM_TO_PODIUM<br/>Smooth glide to PODIUM"]
    S7 --> S8["8. PODIUM_SHOWCASE<br/>Clean full podium + subtle skip hint (15s)"]
    S8 --> S9["9. FINAL_MESSAGES<br/>Option 1: Up to 4 sequential centered blocks (2s each)<br/>Option 2: CPU Won (2-line centered block)"]
    S9 --> S10["10. MESSAGES_HOLD<br/>Hold completed messages (15s)"]
    S10 --> S11["11. FINAL_STANDINGS<br/>Full-screen single-column table over live PODIUM"]
    S11 --> S12["12. FINAL_RACE_SUMMARY<br/>2D-scrollable All-Cars x All-Races grid with track gfx"]
    S12 --> S13G["13a. EXIT_CAM_GLIDE<br/>Smooth glide back to GUI 0 camera (1.2s)"]
    S13G --> S13["13b. EXIT_TO_MENU<br/>Restore wincars/VFX/camera &amp; open GUI 0"]
```

### Detailed Stage-by-Stage Behavior

| Stage | Phase (`Podium.rt.phase`) | Camera Target | Visuals, Animations & Audio | Auto-Advance Delay | Skip (`ENTER` / `FIRE`) |
| :---: | :--- | :--- | :--- | :--- | :--- |
| **1** | `INIT_POSE` | Settle on native `GUI 0` camera | Dismiss `GUI 0`, snapshot wincars `0..2` (model, skin, pos, angles, offset, `controller`, `top_speed`, `steer_rate`, `wheel_engine_ratio[0..3]`), immediately disable AI (`controller = 0` + torque cutoff) and hide wincars so they coast to a dead stop, disable screensaver, capture settled `menu_eye` / `menu_focus` / `menu_raw`. | `0.05s` settle | Advances to Stage 2 |
| **2** | `CAM_TO_START` | Smooth glide → `PODIUMSTART` | Cubic ease-in-out glide from `GUI 0` camera to `PODIUMSTART`. | `cam_glide_sec` (`1.60s`) | Snaps to `PODIUMSTART` & enters Stage 3 |
| **3** | `CUP_FINISHED` | Hold `PODIUMSTART` | Framed gold headline `"<Cup Name> Cup finished!"` (or `"<Cup Name> finished!"` if the cup name already contains `"Cup"` / `"Puchar"`) — top-anchored (`y = 92`) in 3D mode, vertically centered in 2D mode — plus subtle bottom skip hint. | `4.0s` | Advances to Stage 4 (or Stage 5 if `< 3` racers, or `FALLBACK_2D_CARDS` in 2D mode) |
| **4** | `REVEAL_3RD` *(skipped if `< 3` racers)* | Smooth glide → `PODIUMVIEW3` | 1. Arrive at `PODIUMVIEW3`<br/>2. Wait `1.0s`<br/>3. Show big red **`3rd`** sprite (`gfx/font.bmo` → `gfx/font.bmp`) at center-top<br/>4. Wait `1.0s`<br/>5. Show borderless larger racer name below + reveal 3rd-place car (`cid = 2`) above pedestal 3 for flicker-free native gravity drop + Spark Generator (`16`) + confirm SFX<br/>6. Hold `5.0s` | `cam + 1s + 1s + 5s` | **Two-step smart skip:** 1st press snaps camera, text, sparks & marks 3rd car landed in `HOLD`; 2nd press advances to Stage 5 |
| **5** | `REVEAL_2ND` *(skipped if `< 2` racers)* | Smooth glide → `PODIUMVIEW2` | Same cadence as Stage 4 for 2nd place (big red **`2nd`** sprite, `cid = 1`, `PODIUMVIEW2`, Spark Generator `16`, confirm SFX). | `cam + 1s + 1s + 5s` | **Two-step smart skip:** 1st press completes into `HOLD`; 2nd press advances to Stage 6 |
| **6** | `REVEAL_1ST` | Smooth glide → `PODIUMVIEW1` | 1. Arrive at `PODIUMVIEW1`<br/>2. Wait `1.0s`<br/>3. Show larger big red **`1st`** sprite (`gfx_scale_1st = 5.4`) at center-top<br/>4. Wait `1.0s`<br/>5. Show larger borderless winner name + drop 1st-place car (`cid = 0`) + Spark Generator (`16`) on landing + `SFX.FANFARE`<br/>6. Wait `3.0s`<br/>7. Spawn 3D Cup trophy (`object_id = 48`, auto-aimed toward `PODIUM` camera, upright `pitch = 0, roll = 0`) and descend smoothly along Y down to resting position<br/>8. Hold `5.0s` | `cam + 1s + 1s + 3s + trophy + 5s` | **Two-step smart skip:** 1st press completes camera, 1st car, VFX & Cup trophy into `HOLD`; 2nd press advances to Stage 7 |
| **7** | `CAM_TO_PODIUM` | Smooth glide → `PODIUM` | Smooth glide to `PODIUM` (`ID 19`) showing the full podium, cars, trophy, and sparks. Always uses `PODIUM` (`PODIUMLOSE` is unused). | `cam_glide_sec` (`1.60s`) | Snaps to `PODIUM` & enters Stage 8 |
| **8** | `PODIUM_SHOWCASE` | Hold `PODIUM` | Clean unobstructed 3D podium view with only a subtle bottom skip hint (`"Press ENTER / FIRE to continue"`). | `30.0s` | Advances to Stage 9 |
| **9** | `FINAL_MESSAGES` | Hold `PODIUM` | Borderless translucent grey background strips (`bg_rgba = { 10, 12, 20, 145 }`), clustered around screen center, 2-line centered blocks. Message lines are randomly picked per cup from `mods/splitscreen_championship_data/podium_messages.txt` (language-independent, falling back to localized `Locale` defaults if missing/empty, or `PODIUM_CONFIG.text` if explicitly set):<br/>**At least one human on podium (1st, 2nd, or 3rd):**<br/>• **Block 1** (`0s`, above center): `podium_congrats` (`"Congratulations!"`, localized)<br/>• **Winner block** *(if a human won 1st)*: `<Winner Name>` / random line from `[winner]` (fallback: `podium_winner_line`)<br/>• **2nd/3rd Podium block** *(if any human placed 2nd or 3rd, even if CPU won 1st)*: `<Podium Human(s)>` / random line from `[podium]` (fallback: `podium_other_med`)<br/>• **Off-Podium block** *(if other human(s) placed 4th+)*: `<Off-Podium Human(s)>` / random line from `[below_podium]` (fallback: `podium_better_sub`)<br/><br/>**All human(s) below podium (4th+):**<br/>• **1 player only:** Single centered 2-line block (`<Player Name>` / random line from either `[below_podium]` or `[all_below_podium]`)<br/>• **2+ players:** Single centered 2-line block (`<All Human Names>` / random line from `[all_below_podium]`, fallback: `podium_better_all`) — enters `MESSAGES_HOLD` immediately. | `2.0s` per step (when ≥1 human on podium)<br/>Immediate (when all humans 4th+) | Reveals all remaining blocks immediately into Stage 10 (`MESSAGES_HOLD`) |
| **10** | `MESSAGES_HOLD` | Hold `PODIUM` | Keeps all completed Stage 9 blocks visible over the live `PODIUM` scene (each block fades in independently over `msg_fade_sec = 0.20s` and fades out independently top-to-bottom over `msg_fade_sec = 0.20s` + `msg_fade_out_stagger_sec = 0.08s` before Stage 11). | `15.0s` | Starts per-block fade-out into Stage 11 (2nd press mid-fade jumps immediately) |
| **11** | `FINAL_STANDINGS` | Hold `PODIUM` | Full-screen **single-column** Championship Final Standings (`#`, Carbox, Racer, `PTS`, `W`, `BEST`; scrollable via `UP/DOWN` and `LEFT/RIGHT` for `17–30` racers) over a translucent backdrop (`alpha = 155` screen / `215` panel) with live `PODIUM` visible behind it. Uses standard linear slide-in from left and slide-out down (`MENU_ANIM_CONFIG.slide_duration`). | Indefinite | Slides down into Stage 12 (`FINAL_RACE_SUMMARY`) (`Esc` slides down and exits to Main Menu) |
| **12** | `FINAL_RACE_SUMMARY` | Hold `PODIUM` | Full-screen **2D-scrollable** All-Cars × All-Races summary table over live `PODIUM`, entering via linear slide-in from left and exiting via linear slide-out down (`MENU_ANIM_CONFIG.slide_duration`). Freezes left columns (`#`, Carbox, Racer) and right column (`TOTAL` points) while scrolling track columns horizontally (`LEFT/RIGHT`) and cars vertically (`UP/DOWN`, `LShift` for fast scroll). Track headers show `#1`..`#M`, track `gfx/<folder>` preview thumbnail (falling back to `levels/<folder>/`, then Re-Volt's default `gfx/acclaim.bmp`, then text placeholder if missing), and truncated track name. Cells show ordinal finish + points (`1st (+25)` with bright green for `>0` pts, muted grey `(+0)` for `0` pts, and `SKIP` for skipped stages). | Indefinite | Slides down into Stage 13 (`EXIT_CAM_GLIDE` / `EXIT_SUMMARY_OUT`) |
| **13** | `EXIT_CAM_GLIDE` → `EXIT_TO_MENU` | Smooth glide → saved `GUI 0` camera | Glides smoothly back to the snapshotted `GUI 0` camera (`exit_glide_sec = 1.20s`), snaps exact `menu_raw`, deletes spawned VFX objects (`16`, `19`) while intentionally leaving the 3D Cup trophy (`48`) on the podium, restores all 3 wincars (models, skins, pos, angles, offsets, controllers, drive params) & settings, sets `App.state = "IDLE"`, and calls `ml.open_gui(0)`. | `exit_glide_sec` (`1.20s`) | Snaps immediately to `GUI 0` & exits |

---

## 3. Camera System & Two-Mode Resolution

RVGL Lua Modloader has no native API to invoke built-in `CAMPOS` IDs (`18..23`) or a podium `gui_id`, so `Podium` drives the camera per-frame via `ml.set_camera_pos(x, y, z)` and `ml.set_camera_angles(yaw, pitch, roll)`.

### 3.1 Two-Mode Selection (`resolve_podium_scene`)

Active `CAMPOS` keys: `PODIUMSTART (18)`, `PODIUM (19)`, `PODIUMVIEW1 (20)`, `PODIUMVIEW2 (21)`, `PODIUMVIEW3 (22)`. (`PODIUMLOSE (23)` is intentionally unused.)

1. **Mode 1 — Default Stock Frontend (`levels/frontend`, `>= 3` frontend cars):** Runs the full 13-stage 3D animated podium ceremony using the live-calibrated `PODIUM_CONFIG.stock_campos`, `stock_pedestals`, `trophy.absolute_pos`, and `vfx` settings.
2. **Mode 2 — Any Custom Frontend (2D Podium Cards — `FALLBACK_2D_CARDS`):** Leaves the custom frontend's camera and cars untouched and runs: Stage 3 (`CUP_FINISHED`) → **Animated 2D Gold/Silver/Bronze Podium Cards** (vertically centered so the 3rd-place card midpoint sits at `sh/2` with aligned bottoms, revealing `3rd → 2nd → 1st` sequentially — rising box+title (`SFX.NAV`) then dropping carbox+name+points (`SFX.CONFIRM` / `SFX.FANFARE` + golden highlight flash on 1st), auto-skipping missing places for `< 3` racers, with two-step `ENTER` smart skip and sphere-randomized Fireworks `19` starting on the first box through the end of Stage 9, followed by `cards_2d_hold_sec = 8.0s` and a downward `MENU_ANIM_CONFIG.slide_duration` slide-out transition) → Stage 9/10 (`FINAL_MESSAGES` / `MESSAGES_HOLD`) → Stage 11 (`FINAL_STANDINGS`) → Stage 12 (`FINAL_RACE_SUMMARY`) → Stage 13 (`EXIT_TO_MENU`).

### 3.2 Look-At Math, Smooth Glides & `GUI 0` Return

- `eye_focus_to_pose(eye, focus)` and `pose_to_eye_focus(x, y, z, yaw, pitch, dist)` are exact mathematical inverses (with optional `camera.invert_pitch` and `camera.yaw_offset_deg` knobs).
- Glides interpolate both `Eye` and `Focus` via cubic smoothstep (`t * t * (3 - 2 * t)`), avoiding Euler wrap-around glitches.
- During `INIT_POSE` (`0.05s`), RVGL's native menu camera settles and is captured as `menu_eye`, `menu_focus`, and exact raw `menu_raw` (`SettingsBackup.podium_backup.menu_cam`) — ensuring both the opening glide (`GUI 0 → PODIUMSTART`) and the closing glide (`PODIUM → GUI 0`) are seamless, and abrupt exits (`on_profile_change`, `on_quit`, `shutdown`) restore the `GUI 0` camera cleanly.

---

## 4. 3D Wincars, Native-Gravity Drop, Cup Trophy & VFX

### 4.1 Wincars (`car_id = 0..2`), AI Disable & Flicker-Free Native Drop

- **Immediate AI Cutoff at Stage 1 (`podium_disable_wincar_ai`):** Right at `Podium.begin()` (after snapshotting original `model_id`, `skin_id`, `pos`, `angles`, `body_rendering_offset`, `controller`, `top_speed`, `steer_rate`, and `wheel_engine_ratio[0..3]`), all 3 wincars are switched to static `controller = 0` (`ml.set_car_controller(cid, 0)` + `ml.inject_car_input(cid, 0, 0, "NONE")`) **and** have `top_speed`, `steer_rate`, and `wheel_engine_ratio[0..3]` zeroed as belt-and-suspenders, then hidden (`body_rendering_offset.y = 9999999`). This allows them to coast to a complete dead stop during Stages 1–3 before any drop begins (eliminating horizontal momentum flicker after a real Cup finish).
- **Reveal & Native Gravity Drop (`podium_reveal_car` + `podium_update_cars_and_trophy`):**
  - On reveal (Stages 4, 5, 6), assigns racer `model_id` & `skin_id`, calls `ml.refresh_car(cid)`, re-applies `podium_disable_wincar_ai(cid)` (since `refresh_car` reloads `parameters.txt`), resets `body_rendering_offset` to `(0, 0, 0)`, places the car once at its drop-spawn coordinate above the pedestal (`stock_pedestals[place]`), zeroes velocity once, and sets facing angles.
  - Every frame thereafter, RVGL's native gravity and suspension drop and settle the car smoothly with **zero per-frame teleport jitter**. A per-frame controller guard re-applies `controller = 0` if RVGL ever reverts it, and a safety `max_xz_drift = 15` guard only re-centers X/Z (preserving vertical `vy`) if a car ever slides horizontally off-center.
  - **Drop-height tuning note:** Pedestal spawn heights (`stock_pedestals[1..3].y`: `-602.8`, `-528.2`, `-450.9`) are stepped proportionally above the 1st/2nd/3rd podium blocks so cars land smoothly without excessive fall velocity tunneling through the hollow podium mesh.
- **`< 3` Racers & Future Single-Player (`1P`) Compatibility:**
  - **2 total racers** (e.g. `2P + 0 CPU` or future `1P + 1 CPU`): runs the full 3D ceremony and automatically skips Stage 4 (`REVEAL_3RD`), keeping `cid = 2` hidden and omitting 3rd-place sparks.
  - **1 total racer** (future `1P + 0 CPU`): also skips Stage 5 (`REVEAL_2ND`), keeping `cid = 1` and `cid = 2` hidden.
  - **1 real player (`player_count == 1`):** `format_podium_racer_name` omits the `[P1]` tag while keeping player color, and Stage 9 omits Blocks 3 & 4 cleanly.

### 4.2 3D Cup Trophy (Stage 6.8)

- Spawns `ml.spawn_object(48, end_x, start_y, end_z, tyaw, tpitch, troll, { variant })`.
- **Auto-Aim to `PODIUM` Camera:** Computes horizontal yaw via `safe_atan2(podium_eye[1] - end_x, podium_eye[3] - end_z) + math.rad(cfg.yaw_deg)` so the Cup faces the `PODIUM` camera on any frontend (`yaw_deg = 270` aligns the Cup mesh front on stock `levels/frontend`).
- **Position, Index-Shift Immunity & Persistence:** Uses `trophy.absolute_pos` (`{ -1495.0, -291.6, 1769.8 }`). `podium_find_trophy_obj_id()` matches by `type == 48` + `(x, z)` proximity to the 1st-place pedestal across all object slots so firework spawn/despawn index shifts can never orphan the trophy mid-drop; after descent finishes, `podium_update_cars_and_trophy()` teleports and keeps the trophy locked at its exact final coordinates. On ceremony exit, `SettingsBackup.restore_podium_scene()` intentionally leaves the Cup trophy (`48`) on the podium rather than deleting it. `variant_override` (`nil` = auto cup tier `0..3` with custom = Platinum `3`; currently set to `3`) and `enabled = true` are tunable in `PODIUM_CONFIG.trophy`.
- **Known Non-Fatal Engine Warning:** `ml.spawn_object(48, ...)` logs `[WARNING] Object 52 Reverse-Pointer mismatch! Using Wrapper Math.` in `modloader.log` (harmless; visual spawns and moves smoothly via `ml.set_object_pos()`).

### 4.3 Celebratory VFX & Audio

- **Stages 4 & 5:** Once each car settles onto its pedestal (`phys_settled`), a `Spark Generator` (`object_id = 16`) spawns directly behind the car (`sparks_back_dist = 80` along the car's rear axis, `pitch = -90°` aiming upward, `Type = 0 (SPARK)`, `Spd = 240`, `Var = 60`; `Freq = 20` for 3rd, `100` for 2nd) + `SFX.CONFIRM`.
- **Stage 6:** `Spark Generator` (`16`) behind 1st car on landing (`Freq = 200`, `pitch = -90°`) + `SFX.FANFARE` (`4`).
- **Continuous Sphere Fireworks (`object_id = 19`):**
  - **Stock 3D Podium:** Starts the moment the first place number (`3rd`, or `2nd`/`1st` if `< 3` racers) appears on screen and runs until the last Stage 9 message appears (`MESSAGES_HOLD`), centered at `fireworks_center` (`{ -1729.0, -593.0, 1852.0 }`, radius `180.0`, intervals `0.3s`–`1.5s`).
  - **Custom Frontend 2D Cards:** Starts when `FALLBACK_2D_CARDS` appears and runs until the last Stage 9 message appears (`MESSAGES_HOLD`), with the sphere centered `fireworks_2d_cam_dist` (`200.0`) units in front of the player's live camera.
- **VFX Stop & Cleanup:** Both Fireworks and all podium Spark Generators (`16`) are stopped and removed together the moment the last Stage 9 message appears (`MESSAGES_HOLD`, or earlier on `Esc` jump to `FINAL_STANDINGS`). On exit/abort, `SettingsBackup.restore_podium_scene()` deletes remaining VFX objects (`16`, `19`) while intentionally keeping the 3D Cup trophy (`48`) on the podium.

---

## 5. Static Configuration (`PODIUM_CONFIG`) & UI Styling

### 5.1 Live `PODIUM_CONFIG` Reference (Top of `mods/splitscreen_championship.lua`)

All coordinates, degree-based tilts/yaws, timings, UI scales, and text overrides live in `PODIUM_CONFIG` for rapid `-dev` (`Ctrl + M`) tuning:

```lua
local PODIUM_CONFIG = {
    camera = {
        invert_pitch       = false,
        yaw_offset_deg     = 0,
        focus_log_distance = 500,
    },

    stock_campos = {
        PODIUMSTART = { eye = { -1138.3, -651.8, 1251.7 }, focus = { -1471.8, -795.3, 1595.5 } },
        PODIUM      = { eye = {  -938.9, -761.7, 1027.5 }, focus = { -1270.7, -903.0, 1373.8 } },
        PODIUMVIEW1 = { eye = { -1474.8, -553.8, 1429.2 }, focus = { -1680.9, -708.2, 1857.7 } },
        PODIUMVIEW2 = { eye = { -1630.8, -469.4, 1196.4 }, focus = { -1836.9, -623.8, 1625.0 } },
        PODIUMVIEW3 = { eye = { -1339.0, -375.2, 1663.6 }, focus = { -1545.1, -529.6, 2092.2 } },
    },

    stock_pedestals = {
        [1] = { x = -1632.3, y = -602.8, z = 1739.8, yaw_deg = 170.7, pitch_deg = 0.0, roll_deg = 0.0 },
        [2] = { x = -1799.8, y = -528.2, z = 1569.9, yaw_deg = 170.7, pitch_deg = 0.0, roll_deg = 0.0 },
        [3] = { x = -1465.6, y = -450.9, z = 1936.4, yaw_deg = 170.7, pitch_deg = 0.0, roll_deg = 0.0 },
    },

    car_drop = {
        spawn_y_offset     = 0,
        max_xz_drift       = 15,
        lock_angles        = false,
        settle_timeout_sec = 1.60,
    },

    trophy = {
        enabled          = true,
        variant_override = 3,
        absolute_pos     = { -1495.0, -291.6, 1769.8 },
        start_y_offset   = -220,
        drop_speed       = 250,
        yaw_deg          = 270,
        pitch_deg        = 0,
        roll_deg         = 0,
    },

    vfx = {
        enabled                 = true,
        sparks_on_land          = true,
        sparks_back_dist        = 80,
        sparks_offset           = { x = 0, y = 0, z = 0 },
        sparks_angles_deg       = { yaw = 0, pitch = -90, roll = 0 },
        sparks_context_by_place = {
            [1] = { 0, 240, 60, 200 },
            [2] = { 0, 240, 60, 100 },
            [3] = { 0, 240, 60,  20 },
        },
        sparks_context          = nil,
        fireworks_enabled       = true,
        fireworks_center        = { -1729.0, -593.0, 1852.0 },
        fireworks_radius        = 180.0,
        fireworks_2d_cam_dist   = 380.0,
        fireworks_2d_radius     = nil,
        fireworks_min_interval  = 0.3,
        fireworks_max_interval  = 1.5,
        fireworks_pitch_deg     = -85,
        fireworks_pitch_var_deg = 10,
    },

    timings = {
        init_settle_sec     = 0.05,
        cam_glide_sec       = 1.60,
        exit_glide_sec      = 1.20,
        cup_finished_sec    = 4.00,
        title_delay_sec     = 1.00,
        name_delay_sec      = 1.00,
        reveal_hold_sec     = 5.00,
        trophy_delay_sec    = 3.00,
        podium_showcase_sec = 30.0,
        msg_step_sec             = 2.00,
        msg_hold_sec             = 15.0,
        msg_fade_sec             = 0.20,
        msg_fade_out_stagger_sec = 0.08,
        cards_2d_start_delay_sec   = 0.35,
        cards_2d_content_delay_sec = 1.00,
        cards_2d_next_place_sec    = 1.80,
        cards_2d_anim_sec          = 0.38,
        cards_2d_flash_sec         = 0.85,
        cards_2d_hold_sec          = 8.00,
        skip_debounce_sec   = 0.28,
    },

    text = {
        cup_finished = nil, place_3rd = nil, place_2nd = nil, place_1st = nil,
        congrats = nil, winner_line = nil, podium_humans = nil,
        better_luck_sub = nil, better_luck_all = nil, showcase_hint = nil,
    },

    reveal_ui = {
        use_font_bmp_gfx      = true,
        prefer_font_bmo       = true,
        top_y                 = 24,
        gfx_scale             = 4.5,
        gfx_scale_1st         = 5.4,
        suffix_gap            = 6,
        suffix_y_offset_ratio = 0.54,
        name_gap              = 52,
        name_scale            = 1.55,
        name_scale_1st        = 1.78,
    },

    final_msg_ui = {
        center_y_ratio   = 0.45,
        block_gap        = 26,
        inner_line_gap   = 8,
        scale_mult       = 1.0,
        congrats_scale   = 1.72,
        winner_scale     = 1.42,
        others_scale     = 1.18,
        lose_names_scale = 1.35,
        lose_msg_scale   = 1.45,
        bg_rgba          = { 10, 12, 20, 145 },
        bg_pad_x         = 28,
        bg_pad_y         = 12,
    },
}
```

### 5.2 Reveal Graphics (`gfx/font.bmo`) & Typography

- **Stages 4–6 (`draw_podium_place_gfx`):** Loads RVGL's native high-resolution RGBA `gfx/font.bmo` first via `ml.measure_image` + `ml.draw_image_part` (auto-falling back to `gfx/font.bmp` if `.bmo` is absent, and bold text if neither exists), slicing pixel-clean `256`-base rects scaled proportionally to the image's actual resolution:
  - `1st`: digit `(36, 134, 27×51)` + `st` `(64, 194, 22×23)`
  - `2nd`: digit `(64, 134, 31×51)` + `nd` `(64, 226, 30×23)`
  - `3rd`: digit `(96, 134, 31×51)` + `rd` `(96, 194, 24×23)`
  - Suffixes render at the exact same pixel scale as the digits and align cleanly at the bottom baseline (`suffix_y_offset_ratio = 0.54`).
  - Below the graphic (`name_gap = 52`), the formatted player/CPU name renders **borderless** (`name_scale = 1.55` / `1.78`) using `draw_bold_centered_text`, which strips inline `{RRGGBB}` color tags on the shadow pass so player-colored names cast a true dark drop shadow.
- **Stages 9–10 (`final_msg_ui`):** Borderless translucent grey background strips (`{ 10, 12, 20, 145 }`) matching the bottom skip hint, with Block 2 anchored at `center_y_ratio = 0.45`, Block 1 above, and Blocks 3 & 4 dynamically stacked below via `block_gap = 26` and auto width-fitting (`fit_scale`) so long 4-player name lists never overflow screen bounds.
- **Name Formatting:** Human players render in `PLAYER_COLORS` with `[P1]`..`[P4]` prefix in split-screen (omitting `[P1]` when `player_count == 1`); CPUs render as plain car names.

---

## 6. Controls, Skip Policy & `-dev` Mock Preview

### 6.1 Player Controls

| Input | Stages 1–10 | Stage 11 (Final Standings) | Stage 12 (All Races Summary) | Stage 13 (`EXIT_CAM_GLIDE`) |
| :--- | :--- | :--- | :--- | :--- |
| **`ENTER` / `A` / `FIRE`** | **Two-step smart skip:** On multi-step stages (Stages 4–6 & Stage 9), 1st press completes the stage into its `HOLD` view, 2nd press advances; single-step stages advance immediately. (`0.28s` debounce.) | Advances to Stage 12 (`FINAL_RACE_SUMMARY`) | Starts `EXIT_CAM_GLIDE` back to `GUI 0` | Snaps immediately to `GUI 0` & exits |
| **`Esc` / `B` / `Back` / `Start` / `PAUSE`** | **Jump directly to Stage 11:** reveals/places all Top-3 cars, VFX & trophy, snaps camera to `PODIUM`, and opens Final Standings. | Starts `EXIT_CAM_GLIDE` back to `GUI 0` | Starts `EXIT_CAM_GLIDE` back to `GUI 0` | Snaps immediately to `GUI 0` & exits |
| **`UP` / `DOWN` / `LEFT` / `RIGHT` (or `D-Pad`)** | Ignored | Scrolls Final Standings vertically (`±1` / `±6` rows) when `> 18` racers | 2D scroll: `UP/DOWN` (`D-Pad Up/Down`) scrolls cars (`±1`, `LShift`: `±5`); `LEFT/RIGHT` (`D-Pad Left/Right`) scrolls track columns (`±1`, `LShift`: `±3`) | Ignored |
| **`S`** *(Keyboard)* | Ignored | Opens **Save Cup Results to CSV** modal (editable filename pre-filled with auto-numbered default, e.g. `001_CupName`), exporting `<name>.csv` (`;` delimiter) + `<name>_Details.txt` to `mods/splitscreen_championship_data/cup_results/` with a 5-second green-bordered confirmation box (re-pressing `S` re-shows the saved paths without creating duplicates) | Same as Stage 11 | Ignored |

### 6.2 Built-In `-dev` Mock Podium Preview

Active **only** when `ml.is_dev_mode_enabled() == true` in the frontend (completely inactive in normal gameplay):

| Hotkey | Action |
| :--- | :--- |
| **`F8`** | Launch instant **Mock Podium Preview** (3 human players: P1 1st, P2 2nd on podium, P3 4th off podium + CPUs across 10 real installed tracks with full 2D race history, `0`-pt finishes, and a mocked `SKIP` stage) without modifying any real save file. |
| **`LShift + F8`** | Launch instant **Mock Podium Preview (CPU Winner / Option 2)**. |
