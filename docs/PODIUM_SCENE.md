# Finale & Podium Ceremony — Rework Plan & Technical Specification

> **Status:** Implemented (Phase 1 — pending live `-dev` stock coordinate calibration via `F6` / `F7` / `F8`).
> This document owns the full specification, state machine, camera choreography, VFX/trophy design, and RVGL Modloader technical architecture for the reworked post-championship Finale / Podium Ceremony in `mods/splitscreen_championship.lua`.

---

## 1. Goals & Scope

Replace the legacy single-camera 3D podium showcase with a 12-stage, cinematic championship finale inside RVGL's frontend (`levels/<active_frontend>`) that:

1. Reuses RVGL's `CAMPOS` camera naming convention (`PODIUMSTART`, `PODIUM`, `PODIUMVIEW1`, `PODIUMVIEW2`, `PODIUMVIEW3`) — loading overrides from `levels/<folder>/<folder>.txt` on custom frontends, using calibrated built-in defaults on stock `levels/frontend`, and falling back cleanly to **2D Gold/Silver/Bronze carbox podium cards** + messages + Final Standings when a custom frontend lacks podium camera definitions.
2. Presents **3rd → 2nd → 1st place** sequentially with smooth camera transitions, timed title/name overlays, deterministic XZ-locked vertical car drops with a soft landing bounce onto the physical podium pedestals, celebratory spark/strobe effects, and an animated descending 3D Cup trophy (`object_id = 48`) matched to the cup's tier.
3. Pulls back to the full `PODIUM` showcase (`30s` clean view with subtle skip hint), presents customizable split-screen victory / podium / encouragement messages, and concludes with a full-screen scrollable final scoring table over the live 3D podium background before returning cleanly to `GUI 0` (Main Menu).
4. Supports consistent step-by-step skipping via `ENTER` / `FIRE` across every stage (spamming confirm advances cleanly through all stages and exits), plus instant jump to Stage 11 (Final Standings) via `Esc` / `PAUSE`.

---

## 2. Player-Facing Flow & State Machine

All podium sub-states run while `App.state == "PODIUM_CEREMONY"` via a dedicated `Podium.phase` sub-state machine (`Podium.phase_timer`, `Podium.cam_anim`, `Podium.drop_anim`, `Podium.trophy_anim`).

```mermaid
flowchart TD
    S1["1. INIT_POSE<br/>Start at default menu camera"] --> S2["2. CAM_TO_START<br/>Smooth glide to PODIUMSTART"]
    S2 --> S3["3. CUP_FINISHED_MSG<br/>'&lt;Cup&gt; Cup finished!' (4s)"]
    S3 --> S4Check{"Racers &gt;= 3?"}
    S4Check -->|Yes| S4["4. REVEAL_3RD<br/>PODIUMVIEW3 -&gt; 1s -&gt; '3rd place'<br/>-&gt; 1s -&gt; Name + XZ-locked Car Drop + Sparks -&gt; 5s"]
    S4Check -->|No (e.g. 2 racers)| S5Check{"Racers &gt;= 2?"}
    S4 --> S5Check
    S5Check -->|Yes| S5["5. REVEAL_2ND<br/>PODIUMVIEW2 -&gt; 1s -&gt; '2nd place'<br/>-&gt; 1s -&gt; Name + XZ-locked Car Drop + Sparks -&gt; 5s"]
    S5Check -->|No (future 1P solo)| S6
    S5 --> S6["6. REVEAL_1ST<br/>PODIUMVIEW1 -&gt; 1s -&gt; Gold '1st place'<br/>-&gt; 1s -&gt; Name + Car Drop + Sparks/Strobe/Fanfare<br/>-&gt; 3s -&gt; Tier Cup Trophy Descends -&gt; 5s"]
    S6 --> S7["7. CAM_TO_PODIUM<br/>Smooth glide to PODIUM"]
    S7 --> S8["8. PODIUM_SHOWCASE_WAIT<br/>Clean full podium view + subtle skip hint (30s)"]
    S8 --> S9["9. FINAL_MESSAGES<br/>Option 1: Winner + 2nd/3rd Human Podium + Rest<br/>Option 2: CPU Won (All Humans: Better luck)"]
    S9 --> S10["10. MESSAGES_HOLD<br/>Hold messages (15s)"]
    S10 --> S11["11. FINAL_STANDINGS<br/>Full-screen scoring table over live PODIUM"]
    S11 --> S12["12. EXIT_TO_MENU<br/>Restore frontend &amp; open GUI 0"]
```

### Detailed Stage-by-Stage Specification

| Stage | Sub-State(s) | Camera Target | Visuals, Animations & Audio | Auto-Advance Delay | Skip (`ENTER` / `FIRE`) |
| :---: | :--- | :--- | :--- | :--- | :--- |
| **1** | `INIT_POSE` | Current menu camera (`ml.get_camera_pos` / `get_camera_angles`) | Dismiss `GUI 0`, hide all 3 wincars off-stage, disable screensaver, capture backup state into `SettingsBackup.podium_backup`. | Immediate (1–2 frames settle) | Advances to Stage 2 |
| **2** | `CAM_TO_START` | Smooth glide → `PODIUMSTART` | Camera eases smoothly from initial menu pose to `PODIUMSTART`. | Camera glide duration (~1.5–2.0s) | Snaps camera to `PODIUMSTART` & enters Stage 3 |
| **3** | `CUP_FINISHED_MSG` | Hold `PODIUMSTART` | Framed headline `"<Championship Name> Cup finished!"` (editable template). | `4.0s` | Advances to Stage 4 (or Stage 5 if `< 3` racers) |
| **4** | `REVEAL_3RD_*` *(skipped if `< 3` racers)* | Smooth glide → `PODIUMVIEW3` | 1. Camera arrives at `PODIUMVIEW3`<br/>2. Wait `1.0s`<br/>3. Show `"3rd place"` (center-top, Bronze border)<br/>4. Wait `1.0s`<br/>5. Show 3rd-place name below title + spawn/drop 3rd-place car vertically onto 3rd pedestal (deterministic XZ-locked gravity drop + soft bounce, faces forward once landed) + Spark Generator (`16`) behind pedestal + reveal SFX<br/>6. Hold `5.0s` | `cam + 1s + 1s + 5s` | **Two-step smart skip:** 1st press snaps camera, text, sparks & 3rd car immediately into its landed hold state; 2nd press advances to Stage 5 |
| **5** | `REVEAL_2ND_*` *(skipped if `< 2` racers)* | Smooth glide → `PODIUMVIEW2` | Same cadence as Stage 4 for 2nd place (`"2nd place"`, Silver border) on `PODIUMVIEW2` and 2nd pedestal + Spark Generator (`16`) + reveal SFX. | `cam + 1s + 1s + 5s` | **Two-step smart skip:** 1st press snaps camera, text, sparks & 2nd car into landed hold state; 2nd press advances to Stage 6 |
| **6** | `REVEAL_1ST_*` | Smooth glide → `PODIUMVIEW1` | 1. Camera arrives at `PODIUMVIEW1`<br/>2. Wait `1.0s`<br/>3. Show `"1st place"` (center-top, **larger prominent/bold-effect scale, Gold color & Gold border**)<br/>4. Wait `1.0s`<br/>5. Show 1st-place name + XZ-locked drop onto top pedestal (faces forward) + enhanced golden sparks (`16`) & Strobe (`14`) + `SFX.FANFARE`<br/>6. Wait `3.0s`<br/>7. Spawn 3D Cup trophy (`object_id = 48`, matched to cup tier — Bronze/Silver/Gold/Platinum; Platinum for custom cups) behind/above 1st pedestal facing camera upright (`pitch = 0, roll = 0`, no spin), slowly lower Y down to car/pedestal level, and stop in place<br/>8. Hold `5.0s` | `cam + 1s + 1s + 3s + trophy + 5s` | **Two-step smart skip:** 1st press snaps camera, text, 1st car, VFX & Cup trophy immediately into final hold state; 2nd press advances to Stage 7 |
| **7** | `CAM_TO_PODIUM` | Smooth glide → `PODIUM` | Camera pulls back smoothly to `PODIUM` (`ID 19`) showing all placed cars, trophy, and sparks. Always uses `PODIUM` (never `PODIUMLOSE`). | Camera glide duration (~1.5–2.0s) | Snaps camera to `PODIUM` & enters Stage 8 |
| **8** | `PODIUM_SHOWCASE_WAIT` | Hold `PODIUM` | Clean unobstructed 3D podium view with only a subtle bottom hint (`"Press ENTER / FIRE to continue"`). | `30.0s` | Advances to Stage 9 |
| **9** | `FINAL_MESSAGES_*` | Hold `PODIUM` *(no camera change)* | **Option 1 (A human player finished 1st):**<br/>• Top (`0s`): `"Congratulations!"`<br/>• Wait `2.0s`<br/>• Middle: `"<Winner Name>: You are the winner!"`<br/>• Wait `2.0s`<br/>• Bottom *(conditional)*:<br/>&nbsp;&nbsp;– If other human player(s) finished **2nd or 3rd**: positive podium callout (e.g. `"<Name (2nd), Name (3rd)>: Great podium finish!"`)<br/>&nbsp;&nbsp;– If other human player(s) finished **4th or lower**: `"<Other Human Names>: Better luck next time!"`<br/>&nbsp;&nbsp;*(Either sub-line is omitted automatically if no human players fall into that group.)*<br/><br/>**Option 2 (CPU finished 1st — no human won):**<br/>• Row 1: List all human player names (`P1..Pn`)<br/>• Row 2: `"Better luck next time!"` | Option 1: `2s + 2s` reveal<br/>Option 2: immediate | **Two-step smart skip:** 1st press reveals all remaining message parts immediately into Stage 10 hold; next press (Stage 10) advances to Stage 11 |
| **10** | `MESSAGES_HOLD` | Hold `PODIUM` | Keeps the completed Stage 9 messages visible on screen. | `15.0s` | Advances to Stage 11 |
| **11** | `FINAL_STANDINGS` | Hold `PODIUM` *(no camera change)* | Full-screen **single-column** championship final scoring table (Rank, Carbox, Name, Total Points, Wins, Best Finish — matching end-of-race standings style; scrollable via `UP/DOWN` and `LEFT/RIGHT` for `17–30` racers) over a dark translucent backdrop so the live 3D podium remains visible behind it. | Indefinite (waits for user input) | Advances to Stage 12 |
| **12** | `EXIT_TO_MENU` | Release Lua camera override | Delete trophy & all spawned VFX objects, restore wincars (`model`, `skin`, `pos`, `angles`, `offset`), restore screensaver & game settings, reset `App.state = "IDLE"`, and call `ml.open_gui(0)` so RVGL returns to the default menu camera. | Immediate | — |

---

## 3. Camera System & `CAMPOS` Resolution Strategy

Because RVGL Lua Modloader has **no native API** to trigger built-in `CAMPOS` IDs (`18..23`) directly and no podium `gui_id`, the podium module drives the camera every frame using `ml.set_camera_pos(x, y, z)` and `ml.set_camera_angles(yaw, pitch, roll)`.

### 3.1 Active `CAMPOS` Keys

| ID | Name | Role |
| :---: | :--- | :--- |
| `18` | `PODIUMSTART` | Opening wide/intro shot (Stages 2–3) |
| `19` | `PODIUM` | Full podium hero shot (Stages 7–11; always used regardless of winner) |
| `20` | `PODIUMVIEW1` | 1st-place close-up (Stage 6) |
| `21` | `PODIUMVIEW2` | 2nd-place close-up (Stage 5) |
| `22` | `PODIUMVIEW3` | 3rd-place close-up (Stage 4) |

> **Note on `PODIUMLOSE` (`ID 23`):** Intentionally unused by design — Stages 7–11 always stay on `PODIUM` (`ID 19`).

### 3.2 Three-Tier `CAMPOS` Resolution Pipeline

At `Podium.begin()`:

1. **Tier 1 — Active Frontend `<folder>.txt` Parser:**
   - Check `levels/<folder>/<folder>.txt` via `ml.file_exists()` + `ml.read_file()`.
   - Parse all `CAMPOS { ... }` blocks, extracting `ID`, `Name`, `Eye (x, y, z)`, and `Focus (x, y, z)` (matching by `Name` case-insensitively and/or `ID`).
   - Any matching `PODIUM*` block overrides defaults for that frontend.
2. **Tier 2 — Stock Default Frontend (`levels/frontend`) Built-In Constants:**
   - Because RVGL's stock toyshop `levels/frontend` hardcodes `CAMPOS` `18..22` in C++ (and mods like `ExtendedFrontend` omit `18..22` in their `frontend.txt`), calibrated stock `Eye` & `Focus` coordinates live in `PODIUM_CONFIG.stock_campos` at the top of `mods/splitscreen_championship.lua`.
   - When the active frontend folder is `"frontend"`, any `PODIUM*` camera not explicitly overridden in `levels/frontend/frontend.txt` uses these calibrated stock constants.
3. **Tier 3 — Custom Frontend Fallback (Missing `PODIUM*` `CAMPOS`):**
   - If the active frontend is **not** `"frontend"` and its `<folder>.txt` does not define the required `PODIUM*` `CAMPOS`:
     - Skip 3D camera glides, 3D car drops, trophy, and 3D VFX.
     - Run the **2D Podium Cards fallback flow**: Stage 3 (`"<Cup> Cup finished!"`) → **2D Gold/Silver/Bronze Podium Cards** (showing carboxes, formatted names, and point totals for Top 3, hiding 3rd card when `< 3` racers) → Stage 9/10 (Winner / Podium / Better luck messages) → Stage 11 (Full-screen Final Standings) → Stage 12 (Main Menu).

### 3.3 Smooth `(Eye, Focus)` Interpolation & Per-Frame Enforcement

- **Look-At Math:** From `Eye = (ex, ey, ez)` and `Focus = (fx, fy, fz)`:
  - `(dx, dy, dz) = (fx - ex, fy - ey, fz - ez)`
  - `horiz = math.sqrt(dx * dx + dz * dz)`
  - `yaw = safe_atan2(dx, dz)`, `pitch = safe_atan2(dy, math.max(1e-4, horiz))`, `roll = 0` *(pitch/yaw sign convention verified live in `-dev` against RVGL's negative-Y-up axis)*.
- **Smooth Camera Glides:** Interpolate both `Eye` and `Focus` with cubic ease-in-out (`t * t * (3 - 2 * t)`), then compute `(yaw, pitch, 0)` each frame. This prevents Euler angle wrap-around (`-π ↔ +π`) and produces natural cinematic arcs.
- **Per-Frame Lock:** Every `update(dt)` frame while `App.state == "PODIUM_CEREMONY"`, dismiss `GUI 0` if reopened, keep `ml.enable_frontend_screensaver(false)` active, and re-apply `ml.set_camera_pos` + `ml.set_camera_angles` so RVGL's native frontend camera cannot drift away.

---

## 4. 3D Cars, XZ-Locked Drop Animation, Cup Trophy & VFX

### 4.1 Frontend Wincars (`car_id = 0, 1, 2`) & Deterministic XZ-Locked Drop

- **Initial Hide:** On `Podium.begin()`, snapshot `car_id = 0..2` (`model_id`, `skin_id`, `pos`, `angles`, `body_rendering_offset`) into `SettingsBackup.podium_backup`, then hide all 3 wincars (`ml.set_car_body_rendering_offset(cid, 0, 9999999, 0)` + off-stage park) so pedestals start empty.
- **Pedestal Position Resolution:**
  - **Stock `levels/frontend`:** Uses calibrated `(x, y, z, yaw)` pedestal positions in `PODIUM_CONFIG.stock_pedestals` (replacing the legacy broken Y-sort on off-stage wincars).
  - **Custom frontends defining `PODIUMVIEW1..3` in `<folder>.txt`:** Automatically derives each pedestal's `(x, y, z)` from `PODIUMVIEW1/2/3`'s `Focus` coordinates plus a configurable `PODIUM_CONFIG.custom_focus_y_offset`, with car `yaw` facing from `Focus` toward `Eye` (so cars always face their close-up camera!).
- **Deterministic Lua Gravity Drop + Soft Bounce:**
  - When a place is revealed (Stages 4, 5, 6), assign `model_id` + `skin_id`, call `ml.refresh_car(cid)`, reset `body_rendering_offset` to `(0, 0, 0)`, and start the car at `(pedestal.x, pedestal.y - DROP_HEIGHT, pedestal.z)` (RVGL **negative-Y is UP**).
  - Every `update(dt)`, integrate `cur_y` downward (`vy = vy + DROP_GRAVITY * dt`, `cur_y = cur_y + vy * dt`), apply 1–2 damped soft bounces upon hitting `pedestal.y`, and settle cleanly at `cur_y = pedestal.y`.
  - Every frame while active (dropping and landed), apply `ml.set_car_pos(cid, pedestal.x, cur_y, pedestal.z)`, `ml.set_car_velocity(cid, 0, 0, 0)`, and `ml.set_car_angles(cid, pedestal.yaw, 0, 0)`.
  - Result: **Strictly frozen XZ**, zero tipping/sliding on narrow pedestals, uniform behavior across all car shapes (`Trolley`, `UFO`, `Clockwork`, custom cars), cars remain facing forward once landed, and instant clean snap when skipped.
- **`< 3` Racers & Future Single-Player (`1P`) Compatibility:**
  - **2 total racers** (e.g., 2 human players + 0 CPUs, or future 1 human player + 1 CPU): Still runs the full 3D podium ceremony — simply skips Stage 4 (`REVEAL_3RD`), keeps the 3rd wincar hidden, omits the 3rd-place Spark Generator, and transitions directly from Stage 3 (`PODIUMSTART`) → Stage 5 (`PODIUMVIEW2`) → Stage 6 (`PODIUMVIEW1`) → Stages 7–12.
  - **1 total racer** (future 1 human player + 0 CPUs): Also skips Stage 5 (`REVEAL_2ND`) cleanly, keeping both 2nd and 3rd wincars hidden.
  - **1 real player (`player_count == 1`, future single-player championship):** Do not implement single-player mode yet, but keep `Podium` completely agnostic to split-screen player count (`player_count >= 1`, reading `entry.is_human` from `App.podium_sorted`):
    - In Stage 9 **Option 1** (the single human wins 1st), only Top (`"Congratulations!"`) and Middle (`"<Winner Name>: You are the winner!"`) appear — the bottom other-players section is omitted automatically.
    - In Stage 9 **Option 2** (CPU wins 1st), Row 1 formats the single player name cleanly with no trailing commas or separators.

### 4.2 3D Cup Trophy (Stage 6.8)

- **Object Type:** `ml.spawn_object(48, ...)` (`Cup`).
- **Automatic Tier Selection (with top-of-script override):**
  - Vanilla cups map automatically by cup folder/name: `bronze → 0`, `silver → 1`, `gold → 2`, `platinum → 3`.
  - Custom cups default to `Platinum (3)`.
  - Exposed in `PODIUM_CONFIG.trophy` (`enabled = true`, `variant_override = nil`, `offset`, `start_y_offset`, `drop_speed`) so the trophy can be repositioned, forced to a specific variant, or disabled in one line if it looks undesirable.
- **Animation:**
  - Spawns behind/above the 1st-place car facing the camera upright (`pitch = 0, roll = 0`, `yaw = trophy_facing_yaw`, no spinning).
  - Descends smoothly along Y via `ml.set_object_pos()` to car/pedestal level (configurable next-to-car or lower-podium target), then stops stationary for the remainder of the ceremony.
- **Known Engine Note:** `ml.spawn_object(48, ...)` logs a non-fatal `[WARNING] Object 52 Reverse-Pointer mismatch! Using Wrapper Math.` in `modloader.log` (tracked from [PROJECT_STATE.md](PROJECT_STATE.md)); live `-dev` testing will verify both the Platinum `context` flag (`{ 3 }`) and smooth `ml.set_object_pos()` movement.

### 4.3 Celebratory VFX & Audio Cues

Because RVGL's `ml.spawn_object()` list has no standalone "fire" object ID, the ceremony uses native frontend-safe celebratory objects (all toggleable in `PODIUM_CONFIG.vfx`):

- **Stages 4 & 5 (3rd & 2nd place):** Spawn `Spark Generator` (`object_id = 16`) behind the active pedestal on car reveal + play reveal/confirm SFX.
- **Stage 6 (1st place):** Spawn enhanced golden `Spark Generator` (`object_id = 16`) + `Strobe` (`object_id = 14`) behind 1st pedestal on reveal + play `SFX.FANFARE` (`sound_id = 4`).
- **Cleanup:** Every spawned object ID (trophy + all Spark Generators + Strobe) is recorded in `SettingsBackup.podium_backup.spawned_objects` and deleted cleanly on exit.

---

## 5. Editable Configuration (`PODIUM_CONFIG`), Styling & Localization

### 5.1 Dedicated Static Tuning Section (`PODIUM_CONFIG`)

Every non-obvious spatial coordinate, tilt/yaw angle, offset, animation parameter, timing, VFX toggle, and text string will be centralized in one clearly labeled static configuration block near the top of `mods/splitscreen_championship.lua`. Any parameter that has to be estimated initially can be fine-tuned directly and hot-reloaded via `Ctrl + M` in `rvgl.exe -dev` without touching podium logic.

All angles in `PODIUM_CONFIG` will be authored in **degrees** (`yaw_deg`, `pitch_deg`, `roll_deg`, converted internally via `math.rad()`) so manual tuning is intuitive:

```lua
local PODIUM_CONFIG = {
    -- 1. Stock frontend CAMPOS defaults (used when frontend.txt omits IDs 18..22)
    stock_campos = {
        PODIUMSTART = { eye = { 0, 0, 0 }, focus = { 0, 0, 0 } },
        PODIUM      = { eye = { 0, 0, 0 }, focus = { 0, 0, 0 } },
        PODIUMVIEW1 = { eye = { 0, 0, 0 }, focus = { 0, 0, 0 } },
        PODIUMVIEW2 = { eye = { 0, 0, 0 }, focus = { 0, 0, 0 } },
        PODIUMVIEW3 = { eye = { 0, 0, 0 }, focus = { 0, 0, 0 } },
    },

    -- 2. Stock frontend car pedestal spawn points & orientation (1st, 2nd, 3rd)
    stock_pedestals = {
        [1] = { x = 0, y = 0, z = 0, yaw_deg = 0, pitch_deg = 0, roll_deg = 0 },
        [2] = { x = 0, y = 0, z = 0, yaw_deg = 0, pitch_deg = 0, roll_deg = 0 },
        [3] = { x = 0, y = 0, z = 0, yaw_deg = 0, pitch_deg = 0, roll_deg = 0 },
    },

    -- 3. Custom frontend car placement adjustments (derived from PODIUMVIEW1..3 Focus)
    custom_pedestal = {
        focus_y_offset = 0,
        yaw_offset_deg = 0,
        pitch_deg      = 0,
        roll_deg       = 0,
    },

    -- 4. Vertical XZ-locked car drop physics
    car_drop = {
        drop_height    = 260,   -- Spawn height above pedestal (subtracted from Y; neg-Y is up)
        gravity        = 1800,
        bounce_damping = 0.28,  -- Soft landing bounce factor (0 = no bounce)
        min_bounce_vel = 45,
    },

    -- 5. 3D Cup Trophy (Object ID 48) placement, tilt/yaw & tier behavior
    trophy = {
        enabled          = true,
        variant_override = nil, -- nil = auto cup tier (0..3, custom=3 Platinum); or force 0..3
        offset_from_1st  = { x = 0, y = 0, z = -120 }, -- Or explicit world pos if absolute_pos set
        absolute_pos     = nil, -- Optional { x, y, z } to place at podium base instead of relative
        start_y_offset   = -220, -- Starts above final spot (neg-Y is up)
        drop_speed       = 110,  -- Units/sec smooth descent
        yaw_deg          = 0,    -- Facing camera; pitch/roll default 0 so trophy stands upright
        pitch_deg        = 0,
        roll_deg         = 0,
    },

    -- 6. Celebratory VFX objects (Spark Generator 16 & Strobe 14)
    vfx = {
        enabled           = true,
        enable_strobe_1st = true,
        sparks_offset     = { x = 0, y = -30, z = -140 }, -- Relative behind each pedestal
        sparks_angles_deg = { yaw = 0, pitch = 0, roll = 0 },
        sparks_context    = nil, -- Optional context table for Object 16
        strobe_offset_1st = { x = 0, y = -120, z = -100 },
        strobe_angles_deg = { yaw = 0, pitch = 0, roll = 0 },
        strobe_context    = nil, -- Optional context table for Object 14
    },

    -- 7. Stage & animation timings (seconds)
    timings = {
        cam_glide_sec       = 1.6,
        cup_finished_sec    = 4.0,
        title_delay_sec     = 1.0,
        name_delay_sec      = 1.0,
        reveal_hold_sec     = 5.0,
        trophy_delay_sec    = 3.0,
        podium_showcase_sec = 30.0,
        msg_step_sec        = 2.0,
        msg_hold_sec        = 15.0,
        skip_debounce_sec   = 0.30,
    },

    -- 8. Editable text templates (nil = use Locale English/Polski default)
    text = {
        cup_finished    = nil, -- e.g. "%s Cup finished!"
        place_3rd       = nil, -- e.g. "3rd place"
        place_2nd       = nil, -- e.g. "2nd place"
        place_1st       = nil, -- e.g. "1st place"
        congrats        = nil, -- e.g. "Congratulations!"
        winner_line     = nil, -- e.g. "%s: You are the winner!"
        podium_humans   = nil, -- e.g. "%s: Great podium finish!"
        better_luck_sub = nil, -- e.g. "%s: Better luck next time!"
        better_luck_all = nil, -- e.g. "Better luck next time!"
    },
}
```

### 5.2 Name Formatting, Overlay Layout & Styling

- **Name Formatting (Stages 4–6, 2D Fallback Cards, Stage 9, and Stage 11):**
  - **Human players:** Displayed in their player color (`PLAYER_COLORS`: P1 Cyan, P2 Gold, P3 Green, P4 Redish) with a `[P1]`..`[P4]` prefix in split-screen (`player_count >= 2`). When `player_count == 1` (future Single-Player mode), the `[P1]` tag is omitted cleanly while preserving player color.
  - **CPU racers:** Plain car name (no `[CPU]` tag).

Built-in `English` and `Polski` defaults live in `Locale` and are overridden automatically whenever the user sets a non-`nil` template in `PODIUM_CONFIG.text`:

- **Stage 3:** `"%s Cup finished!"` (center-screen or upper-center framed banner)
- **Stages 4–6 (`REVEAL_3RD`, `REVEAL_2ND`, `REVEAL_1ST`):**
  - Top graphic: Native big red `3rd` / `2nd` / `1st` digits + bottom-baseline `rd`/`nd`/`st` suffixes sliced directly from high-res `gfx/font.bmo` (auto-falling back to `gfx/font.bmp` if `.bmo` is unavailable, and bold text if neither is found).
  - Below (~1 line gap, **borderless**): Larger formatted racer name (`name_scale = 1.55` for 3rd/2nd, `1.78` for 1st) with a true dark drop shadow (color tags stripped on shadow pass) so names pop cleanly over the live 3D podium.
- **Stage 8:** Clean 3D podium view + subtle small bottom hint `"Press ENTER / FIRE to continue"`.
- **Stage 9–10:**
  - **Option 1 (A human player finished 1st):**
    1. Top (`0s`): `"Congratulations!"`
    2. Middle (`+2s`): `"%s: You are the winner!"`
    3. Bottom (`+2s`, only rendered when other human players exist — omitted in future 1-player mode):
       - For any other human player(s) in **2nd/3rd**: `"%s: Great podium finish!"` *(e.g. `"[P2] Player 2 (2nd): Great podium finish!"`)*
       - For any other human player(s) in **4th+**: `"%s: Better luck next time!"`
       - *(Each sub-line is omitted cleanly if no human players belong to that group.)*
  - **Option 2 (CPU finished 1st):**
    1. Row 1: All human player names (`P1..Pn`, cleanly formatted for both 1 player and 2–4 players)
    2. Row 2: `"Better luck next time!"`
- **Stage 11:** Full-screen **single-column** `CustomGuiUtility` Final Standings table matching the end-of-race standings layout (**Rank**, **Carbox**, **Formatted Name** with human row highlight, **Total Points**, **Wins**, **Best Finish**; scrollable via `UP/DOWN` and `LEFT/RIGHT` when rows exceed viewport height, e.g. `17–30` racers) rendered over a semi-transparent dark backdrop (`alpha ~185–205`) so the live `PODIUM` 3D scene remains visible behind it.

---

## 6. Input Handling, Skip Policy & Safe Restoration

| Input | Stages 1–10 | Stage 11 (Final Standings) |
| :--- | :--- | :--- |
| **`ENTER` / `FIRE`** | **Two-step smart skip:** On multi-step stages (Stages 4–6 & Stage 9), the 1st press snaps all pending delays/drops/trophy/message parts cleanly into that stage's completed hold state, and the 2nd press advances to the next stage. On single-step stages (Stages 2, 3, 7, 8, 10), 1 press advances immediately. Spamming `ENTER`/`FIRE` walks predictably through every stage and exits at Stage 12. (Short `~0.25–0.35s` debounce avoids accidental double-skips.) | Exits to Stage 12 (`GUI 0` Main Menu) |
| **`Esc` / `PAUSE`** | **Jump directly to Stage 11 (Final Standings):** places all Top-3 cars, trophy, and VFX cleanly onto their final pedestal spots, snaps camera to `PODIUM`, and opens the full-screen Final Standings table immediately. | Exits to Stage 12 (`GUI 0` Main Menu) |
| **`UP` / `DOWN` / `LEFT` / `RIGHT`** | Ignored during cinematic stages | Scrolls Final Standings table when `> 18` racers |

**Safe Restoration Invariant:** `SettingsBackup.restore_podium_scene()` deletes every tracked object in `spawned_objects` (trophy + sparks + strobe), restores all 3 wincars (`model_id`, `skin_id`, `pos`, `angles`, `body_rendering_offset`), restores `screensaver`, and clears podium camera state on normal exit, `on_profile_change()`, `on_quit()`, and `shutdown()` (including `-dev` `Ctrl + M` hot-reload).

### 6.1 Built-In `-dev` Calibration Helper

- Active **only** when `ml.is_dev_mode_enabled() == true` (completely inactive during normal gameplay).
- Provides a lightweight hotkey in the frontend / podium scene to log ready-to-paste `PODIUM_CONFIG` snippets to `modloader.log`:
  - Current camera position (`Eye`) and computed forward `Focus` point + raw `(yaw, pitch, roll)` in degrees.
  - Current wincar `car_id = 0..2` positions and angles.
  - Optional quick free-cam nudge or podium preview trigger in `-dev` so stock `levels/frontend` `CAMPOS`, pedestal steps, trophy placement, and VFX offsets can be verified and dialed in rapidly without playing a full cup each iteration.

---

## 7. Finalized Design Decisions Log

| Topic | Decision |
| :--- | :--- |
| **`PODIUMLOSE` (`ID 23`)** | Do not use; always stay on `PODIUM` (`ID 19`) for Stages 7–11. |
| **Stage 8 (`30s` hold)** | Clean unobstructed 3D podium with only a subtle bottom `"Press ENTER / FIRE to continue"` hint. |
| **Stage 9 (2nd/3rd humans)** | In Option 1 (human wins 1st), separately congratulate any other human(s) who placed 2nd/3rd instead of grouping them into `"Better luck next time!"`. |
| **Car drop & landed pose** | Deterministic Lua gravity drop with soft bounce (strictly XZ-locked); cars stay facing forward; skip Stage 4 when `< 3` racers. |
| **Custom frontend cars & fallback** | Derive 3D pedestal positions automatically from `PODIUMVIEW1..3` `Focus` coordinates (with configurable Y offset); when `PODIUM*` `CAMPOS` are absent, run **2D Gold/Silver/Bronze carbox podium cards** → Stage 9/10 messages → Stage 11 Final Standings. |
| **Cup Trophy (Step 6.8)** | Auto-match cup tier (`Bronze/Silver/Gold/Platinum` for vanilla cups, `Platinum` for custom cups), with top-of-script `PODIUM_CONFIG.trophy` toggle & overrides. |
| **Skip granularity & `Esc` key** | **Two-step smart skip** on multi-step stages (`ENTER`/`FIRE`: 1st press completes stage into hold view, 2nd press advances); `Esc`/`PAUSE` jumps directly from Stages 1–10 to Stage 11 (Final Standings) with all podium cars/trophy cleanly finalized in background. |
| **Stage 11 layout** | Full-screen **single-column** table (Rank, Carbox, Name, Total Points, Wins, Best Finish; scrollable for `17–30` racers) over translucent backdrop showing live `PODIUM`. |
| **Name formatting** | Player color + `[P1]`..`[P4]` prefix in split-screen (omit `[P1]` when `player_count == 1` for future SP); plain car name for CPUs. |
| **VFX & Audio** | `Spark Generator` (`16`) behind pedestals + extra golden sparks & `Strobe` (`14`) on 1st place; reveal SFX per place + `SFX.FANFARE` on 1st place. |
| **Future 1P readiness & 2-car podium** | Keep podium logic agnostic to `player_count >= 1` (clean 1-human Stage 9 messages with no stray bottom line or commas). For 2 total racers (`2P + 0 CPU` or future `1P + 1 CPU`), run full podium ceremony and skip Stage 4 (`REVEAL_3RD`) + 3rd car/sparks (and skip Stage 5 if only 1 racer). |
| **Static tuning & `-dev` helper** | Centralize all non-obvious coordinates, degree-based `yaw`/`pitch`/`roll` tilts, offsets, drop physics, trophy/VFX toggles, timings, and text templates in one static top-of-script `PODIUM_CONFIG` block, paired with a `-dev`-only hotkey logger for quick `modloader.log` copy-paste tuning. |

---

## 8. Implementation Plan (When Ready to Code)

1. **Calibration Pass (`rvgl.exe -dev`):** Verify exact stock `levels/frontend` `CAMPOS` (`18..22`), 3 pedestal `(x, y, z, yaw)` positions, `set_camera_angles` pitch/yaw sign conventions, Cup object `48` tier `context` flags (`0..3`) + `set_object_pos` descent, and `Spark Generator` (`16`) / `Strobe` (`14`) placement.
2. **Module 7 (`Podium`) Rewrite:** Implement `PODIUM_CONFIG`, `<folder>.txt` `CAMPOS` parser + stock/custom fallbacks, smooth `(Eye, Focus)` camera animator, deterministic XZ-locked car drop animator, Cup trophy descent, VFX tracking, and the 12-stage state machine (including `ENTER`/`FIRE` step-skip and `Esc` jump-to-Stage-11).
3. **UI Overlays & Localization:** Implement Stage 3 / 4–6 / 8 / 9–10 overlays (with gold prominent 1st-place banner and split-screen podium callouts), full-screen translucent scrollable Stage 11 Final Standings, and `English` / `Polski` strings.
4. **Live Verification (`rvgl.exe -dev`):** Test unskipped full run, `ENTER`/`FIRE` step-by-step spam skip, `Esc` jump-to-standings, `< 3` racers (`2P + 0 CPU`), human 1st + human 2nd/3rd + human 4th+, CPU 1st, custom frontend with `CAMPOS` and without `CAMPOS`, and clean exit/restore to `GUI 0`.
