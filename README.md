# RVGL Split-Screen Championship

A Lua mod for **RVGL Build `23.1030a1` (win64)** that adds a full multi-stage **Custom Championship (Cup)** mode to both **Single Player** (`game_mode = 2`) and local **Split-Screen (2–4 players)** (`game_mode = 15`). It runs championships as a seamlessly chained series of Single Races with native RVGL menu integration, unified cup browsing & track editing, persistent opponents, animated point standings, per-profile saves, and a final podium ceremony.

---

## Features

- **Native RVGL Menu Integration (Single Player & Split-Screen):**
  - **Single Player (`GUI 2` Start Race Menu):** Adds a **Custom Championship** (`Wlasne Mistrzostwa` in Polish) option directly into `GUI 2` using a dynamically selected non-colliding donor button (never touching `{0, 0}`, staying 100% compatible with `CargameMode` and leaving RVGL's native Championship / `GUI 17` untouched), launching each stage in native Single Race mode (`game_mode = 2`) with 1 player.
  - **Split-Screen (`GUI 20` Multi-Player Mode Menu):** Adds the native **Championship** button directly into `GUI 20` **only in local Split-Screen** (hiding it completely when `GUI 20` is opened from Online Multiplayer) by borrowing RVGL's built-in Championship button from `GUI 2` — auto-localized and compatible with other menu-extending mods (such as `CargameMode`), launching each stage in Split-Screen Single Race mode (`game_mode = 15`).
- **Unified Cup Selector (`cups/` + `mods/splitscreen_championship_data/mod_cups/`):** Unified `CustomGuiUtility` browser for both Single-Player **Custom Championship** (`GUI 2`) and Split-Screen **Championship** (`GUI 20`) — leaving native Single-Player `GUI 17` untouched — loading **both `.txt` and `.modcup` files from both `cups/` and `mods/splitscreen_championship_data/mod_cups/`** (and saving both formats into `mod_cups/`, distinguished by extension). Categorizes by file format (`.txt` under `Original Cups`: Vanilla `[STOCK]` Gold, all non-stock `.txt` `[Custom]` Blue regardless of folder; `.modcup` from either folder under `Mod Custom Cups` `[Mod]` Green) without mutating profile unlock flags. Displays a 4-line metadata strip below the selected cup (full GameDir-relative file path colored by folder — Gold for Vanilla, Blue for `cups/`, Green for `mods/` — regardless of active tab, `Difficulty | Cars | Tracks`, `Points:` preview, and dedicated `Player Cars:` restriction row with red missing-car badges when applicable), surfaces corrupted `.modcup` files with a red `[PARSE ERROR]` badge and exact `"Cannot parse Cup file, error in line X"` diagnostics, alerts on missing required player cars before Difficulty/Car Selection, smoothly glides the frontend camera to the Cup view, and supports `Left`/`Right` cup switching, `Up`/`Down` track preview scrolling (showing missing tracks in-order with raw cup-file names and red `(MISSING)` tags), `TAB` / Gamepad `Y` source filtering (`All` / `Original Cups` / `Mod Custom Cups`), and live multi-word keyboard search (greyed text + `wavs/boxslide.wav` on 0 matches; first `Esc` clears filter, second returns to `GUI 2` or `GUI 20`).
- **Per-Cup Player Car Restriction (`GUI 5`, Random Cars, Split-Screen & `.modcup`):** Optional per-cup **Player Car Class** restriction (`Any Car`, `Cup Classes`, `Rookie`–`Pro`, conditional `Super Pro`, conditional `Clockwork Carnage`, shared custom classes from `custom_car_classes.txt`, and portable embedded `[CustomPlayerClass]` definitions in `.modcup`). Restricts native `GUI 5` car browsing directly to allowed models (auto-selecting the first allowed car, temporarily unlocking profile-locked cup cars for the session and restoring exact original unlock flags immediately on exit for zero-conflict `additional_unlocks.lua` / `extended_frontend.lua` coexistence, and showing a bottom restriction banner), supports RVGL's **Random Cars** setting by randomizing players directly from the cup's allowed pool, enforces all 1–4 players' cars on Pre-Start (red `(INVALID CAR)` tag + locked `START CHAMPIONSHIP` with mismatch modal), and handles missing required cars cleanly (0 installed → unofficial `(CR)` fallback to `Any Car`; partial missing → playable `(CR)` with red `(MISSING CARS)` tag).
- **Full Native Setup Flow (Single Player & 2–4 Player Split-Screen):** Uses RVGL's standard Difficulty (`GUI 3`), Player Name(s) (`GUI 4`), and Car/Skin Selection (`GUI 5`/`24`) screens for Player 1 (Single Player) or all 2–4 local players (Split-Screen). Pressing `Esc` from Pre-Start steps back in exact reverse order (`Pre-Start → Last Player Car Selection (GUI 5) → Name (GUI 4) → ... → Player 1 Car (GUI 5) → Player 1 Name (GUI 4) → Difficulty (GUI 3) → Cup Selection`), preserving any unsaved Pre-Start rule (including modified `Player Car Class`) and track edits until you return to Cup Selection.
- **Pre-Start Championship Setup Screen & Interactive CUP Track Manager:** Always shown before Stage 1. All 8 Championship Rules load directly from the selected Cup file — Original `.txt` cups pre-fill their `.txt` values (`NUMCARS`, `POINTS`, `CLASSES`, `PICKUPS`) plus defaults (`Per Stage` laps, `Any Car` Player Car Class, `Cup Classes` CPU Car Class, `Stock + Custom` CPU Car Pool, `Use Custom Skins`), while custom `.modcup` cups load **all** saved custom rules, embedded custom points, and embedded custom Player/CPU car classes directly (no temporary per-profile Pre-Start preset file). Every rule matching the cup's saved baseline renders in **Gold**, rules changed over the cup render in **Blue**, and external `point_schemes.txt` / `custom_car_classes.txt` overrides render in **Green**:
  - **Left Panel (Cup Summary & Track List):** Displays dynamic `(CR)` (any of the 8 Championship Rules modified from cup baseline, or missing required player cars) and `(MOD)` (modified tracks, overrides `(CR)`) title suffixes carried across Standings, Save/Resume, and Podium; a scrollable track list (`<N> Tracks`, plus a red missing counter and bottom warning note when tracks are missing) with track `gfx` previews (supporting `Mirrored`/`Reversed`/`MR` orientation and `[M]`/`[R]`/`[MR]` badges; missing stages display a red `?` box and `(MISSING)` tag) and effective lap counts; and a bottom-aligned 1–4 player summary block maximizing vertical track space (highlighting players with red `(INVALID CAR)` if their car violates `Player Car Class`).
  - **Interactive CUP Track Management (`Edit Cup Tracks`):** Auto-focused on entry whenever a cup has missing tracks. Add (`+ Add new track / Randomize all tracks`, up to `MAX_CUP_STAGES = 50`, defaulting to `3` laps for Normal and `1` lap for Sprint tracks; pressing `TAB` / Gamepad `Y` while focused on this row randomizes all tracks in the cup — preferring unique tracks, randomizing `Mirrored` & valid `Reversed` flags, and keeping existing laps while forcing Sprint tracks to `1` lap), swap (`Change map` across all installed Normal & Sprint tracks with live multi-word keyboard track filtering matching the Cup Selector rules, instant track randomization via `TAB` / Gamepad `Y` — or `Space` when the filter is empty — live `Mirrored`/`Reversed` toggles automatically locking `Reversed` as `N/A` on tracks lacking RVGL `reversed/` files, `tvstatic.wav` switch audio, and `LShift ±10` fast-jump), edit per-stage laps (`Change laps`, `±1` / `±5`, locked when global Forced Laps is active), live-reorder (`Move map`), duplicate (`Duplicate map`, inserting a copy with all stage options right below the source track; locked on missing tracks or at `MAX_CUP_STAGES = 50`), or remove tracks (`Remove map`, locked on the last remaining track).
  - **Action Bar (`Edit Cup Tracks` | `Save Cup settings to the file` | `Reset to Cup defaults`):** Border-only unselected / filled selected button styling shared with **START CHAMPIONSHIP** for clear contrast on Blue, Red, and Yellow themes. While any track is missing, both **Save Cup settings to the file** and **START CHAMPIONSHIP** are greyed out and blocked (and **START CHAMPIONSHIP** also locks whenever any player's car violates `Player Car Class`, opening a blocking-reason modal listing offending players and the allowed car range):
    - **Save Cup settings to the file:** Unlocked whenever any `(CR)` or `(MOD)` modification exists and no tracks are missing. Opens the reworked single-column **SAVE CUP TO FILE** window featuring a live **Championship Rules Summary** (highlighting options incompatible with vanilla RVGL in **red** when `Original revolt cup` is selected: `> 16` tracks, cars outside `4–16`, non-exportable CPU Car Classes, or any restricted `Player Car Class`), a top **Save Type** selector (focused on open, defaulting to **`Mod custom cup save`** for `.modcup` or **`Original revolt cup`** for 100% vanilla-compatible `.txt` — both saved into `mods/splitscreen_championship_data/mod_cups/`), cup metadata fields (`Cup Name`, live-synced `Cup File Name` with `.txt` / `.modcup` suffix, `Cup Difficulty`), and progression/qualification fields saved to **both** `.modcup` and `.txt` (`Cup Unlock Conditions`, `Retry Attempts` defaulting to `Infinite` (`-1`) in `.modcup` and `3` (`0–100`) in `.txt`, `Qualify Position` `1–total_cars` defaulting to `MAX total cars (Any)` in `.modcup` and `1–3` default `3` in `.txt`, and `Cup Completion Position` / `UnlockPos` `1–total_cars` defaulting to `MAX total cars (Any)` in `.modcup` and `1–3` in `.txt`). Includes vanilla name protection, duplicate/overwrite prompts, and a 5-second skippable confirmation box (`"<CUPNAME> Saved!"` + full GameDir-relative path).
    - **Reset to Cup defaults:** Opens a Yes/No confirmation modal restoring original tracks and resetting all 8 Championship Rules back to the active cup's exact saved baseline (`.txt` or `.modcup`).
  - **Number of cars:** `2–30` total cars (`1–29` CPU in Single Player, or `0` to `30 - player_count` CPU in Split-Screen), displayed as `<Total> (<CPU> CPU)` or `<Total> (<CPU> CPU, Cup Default)` when matching the cup's default count (`1–16` native RVGL grid, `17–30` via dynamic `ml.spawn_car()` + adaptive track-aligned grid)
  - **Laps:** `Cup Default (Per Stage)` or a fixed override (`Forced 1`–`Forced 255`, configurable via `MAX_LAPS_OVERRIDE` at the top of the script)
  - **Point System:** `Cup Default`, `Classic Re-Volt`, `Extended 12-Car`, `Extended 20-Car`, `Full Grid 30`, plus custom schemes from `mods/splitscreen_championship_data/point_schemes.txt` (includes `F1-Style` and other examples)
  - **Pickups:** `ON` / `OFF`
  - **Player Car Class:** `Any Car` (default), conditional `Cup Classes` (shown when the cup defines `CLASSES`), forced ratings (`Rookie`–`Pro`), conditional `Super Pro`, conditional `Clockwork Carnage`, plus shared **Custom Car Classes** from `mods/splitscreen_championship_data/custom_car_classes.txt` (with legacy `custom_cpu_classes.txt` fallback) and embedded `[CustomPlayerClass]` definitions in `.modcup`. Displays a live `Player Pool (N): ...` preview when highlighted.
  - **CPU Car Class:** `Cup Classes`, `Match Players Cars`, `Match Players Class` (mirrors the active `Player Car Class` restriction), `Any Rating (Wildcard)`, forced ratings (`Rookie`, `Amateur`, `Advanced`, `Semi-Pro`, `Pro`), conditional `Super Pro` (available when `Stock + Custom` is enabled and CPU-selectable `Super Pro` cars exist), conditional `Clockwork Carnage` (available when at least one `Rating -221` car is installed; uses `wincar`–`wincar4` on `Stock Only` and all `-221` cars + `wincar`–`wincar4` on `Stock + Custom`), plus user-defined **Custom Car Classes** loaded once at startup from `mods/splitscreen_championship_data/custom_car_classes.txt` (falling back to legacy `custom_cpu_classes.txt` if absent, plus embedded `[CustomCpuClass]` definitions inside `.modcup` files — working identically across PCs without needing a matching entry in `custom_car_classes.txt`; validates car folders against installed cars, shows a red `(MISSING CARS)` warning tag for partially missing classes, falls back safely to `Cup Classes` with an on-screen warning if 0 cars are installed, respects `CPU Car Pool` unless all listed cars are custom, and shows a live `CPU Pool` preview line).
  - **CPU Car Pool:** `Stock Only` or `Stock + Custom`
  - **CPU Custom Skins:** `Stock Only` (all CPUs forced to default skin `0`) or `Use Custom Skins` (default — randomizes each CPU's skin across `0..total_skins`, preferring unique skins when models repeat, and preserves the exact skin across every race, Save/Resume, and the Final Podium, falling back to `0` if a saved skin is later deleted)
- **Persistent Roster & Reverse Championship Grid:** Human and CPU cars/skins are locked in once per cup and preserved across every stage and race restart (including dynamically spawned cars `17–30` on an adaptive 4-column/5-column track-aligned grid with human players at the back on Stage 1). Starting from Stage 2, the starting grid is arranged in **reverse championship standings order** (cup leader starts at the back, last place starts on pole).
- **Accurate Post-Race Results & Animated Standings:** Holds on RVGL's native race results after all human players finish. Pressing `Enter` / `FIRE` finishes any remaining CPUs with monotonic progress-based time estimates (while finished cars keep exact crossing order and official RVGL leaderboard times) and opens a 3-phase `CustomGuiUtility` Cup Standings screen (`Pre-Tally` → live `+1` point `Tallying` with smooth row reordering → `Final`, with clipped `UP/DOWN` scrolling when `> 18` racers), followed by a `2.0s` stage transition fade.
- **Championship-Aware Pause Menu:** Unlimited `Restart` (preserves roster, lap count, and pre-race standings), `Skip Track` replacing `Next Track` (with `GUI 21` confirmation, awarding `+0` points to all racers), and safe mid-race `Quit` (preserves the last saved checkpoint without scoring the abandoned race).
- **13-Stage Cinematic Final Podium Ceremony:** Returns to the active frontend for a choreographed 3D `CAMPOS` ceremony on the default stock frontend (`PODIUMSTART` → `PODIUMVIEW3/2/1` → `PODIUM` → smooth return to `GUI 0`), featuring RVGL's native high-res `gfx/font.bmo` big red `3rd`/`2nd`/`1st` badges with borderless names, flicker-free AI-disabled native-gravity car drops onto the physical pedestals, Sparks & Fireworks VFX, a descending `PODIUM`-aimed 3D Cup trophy, sequential 2-line split-screen victory messages (randomized per cup from `mods/splitscreen_championship_data/podium_messages.txt`), a full-screen scrollable single-column Final Standings overlay (Stage 11), a **2D-scrollable All-Races Summary grid** (Stage 12) with track `gfx` thumbnails, per-race `1st (+25)` cells, and frozen car/total columns, and one-key **`S` Cup Results CSV Export** (`mods/splitscreen_championship_data/cup_results/<name>.csv` + companion `<name>_Details.txt` with editable filename and auto-numbered defaults) — or cleanly displays 2D Gold/Silver/Bronze podium cards on any custom frontend (see [docs/PODIUM_SCENE.md](docs/PODIUM_SCENE.md)).
- **Per-Profile Auto-Save & Resume (Separate SP / Split-Screen Slots):** Automatically checkpoints Single-Player progress to `mods/splitscreen_championship_data/saves/cup_sp_<profile>.txt` and Split-Screen progress to `mods/splitscreen_championship_data/saves/cup_ss_<profile>.txt` inside the dedicated `saves/` directory (also reserved for future progress saves), so active Single-Player and Split-Screen cups never overwrite or block each other, with a native Resume prompt (`GUI 21`), Split-Screen player-count mismatch guard (`GUI 23`), and clean profile-switch isolation (`on_profile_change`).
- **Extensible Localization (`language_strings/`):** Hardcoded **English** default & per-key fallback inside the script, plus on-demand external translation files under `mods/splitscreen_championship_data/language_strings/cc_mod_<languagename>.txt` (matching `<RVGL>/strings/<languagename>.txt`, loaded **only** when that language is selected). Ships with **Polish** (`cc_mod_polish.txt`) as a full translation and `_english_template.txt` as a starting point for community translations.

---

## Requirements

1. **Standalone RVGL Build `23.1030a1` (win64)**
   > **Important:** Standalone RVGL installation only. **RVGL Launcher** (`packs/` virtual filesystem) is not compatible with RVGL Lua Modloader file/asset lookups (`gfx/font.bmp`, carboxes, `cups/*.txt`).
2. **[RVGL Lua Modloader](https://www.revoltworld.net/dl/rvgl-lua-modloader/)** installed in the RVGL directory (`SDL2.dll` + `SDL2_real.dll`).
3. **Mandatory Utility Dependency: `CustomGuiUtility`**
   - Must be installed separately in RVGL's `mods/` directory:
     - `mods/custom_gui_utility.lua`
     - `mods/images/spruwire_white.png`

---

## Quick Start Installation

1. Ensure Standalone RVGL `23.1030a1` (win64), RVGL Lua Modloader, and `CustomGuiUtility` are installed.
2. Copy `mods/splitscreen_championship.lua` into `<RVGL>/mods/`, or deploy via the included PowerShell script:
   ```powershell
   .\scripts\deploy.ps1 -RvglDir "D:\Path\To\RVGL"
   ```
3. Launch RVGL and navigate to:
   - **Single Player:** `Start Race → Custom Championship`
   - **Split-Screen:** `Start Race → Multi-Player → Split-Screen → [2–4 Players] → Championship`

---

## Documentation

- [docs/INSTALLATION.md](docs/INSTALLATION.md) — Detailed requirements, installation, custom languages (`language_strings/`), custom point schemes (`point_schemes.txt`), custom car classes (`custom_car_classes.txt`), custom podium messages (`podium_messages.txt`), and `-dev` hot-reload workflow.
- [docs/USAGE.md](docs/USAGE.md) — Complete gameplay walkthrough, Pre-Start options, controls, pause menu behavior, scoring, tie-breakers, and Save/Resume.
- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) — Complete technical documentation of `mods/splitscreen_championship.lua` (modules, state machine, data formats, Modloader callbacks, and engine invariants).
- [docs/PODIUM_SCENE.md](docs/PODIUM_SCENE.md) — Complete technical specification, `PODIUM_CONFIG` tuning reference, and `-dev` calibration guide for the 13-stage Finale / Podium Ceremony.
- [docs/PROJECT_STATE.md](docs/PROJECT_STATE.md) — Current development status, verified tests, known issues, and remaining roadmap tasks.

---

## Repository Structure

```text
RVGL-Split-Screen-Championship/
├── mods/
│   ├── splitscreen_championship.lua            # Complete single-file Lua mod
│   └── splitscreen_championship_data/
│       ├── language_strings/
│       │   ├── cc_mod_polish.txt               # External Polish translation (loaded only when Polski is active)
│       │   └── _english_template.txt           # Ignored reference template for creating new translations
│       ├── mod_cups/
│       │   ├── CLEANUP_REMOVED_CUPS_WINDOWS.bat # Windows helper to purge soft-deleted cups listed in _DELETED_FILES.txt
│       │   └── CLEANUP_REMOVED_CUPS_LINUX.sh    # Linux helper to purge soft-deleted cups listed in _DELETED_FILES.txt
│       ├── custom_car_classes.txt              # Shared Custom Car Classes (Player & CPU; includes Ufo, Trolley, Adeon vs Zipper examples)
│       ├── point_schemes.txt                   # Example custom point schemes
│       └── podium_messages.txt                 # Customizable randomized Stage 9 podium messages
├── scripts/
│   └── deploy.ps1                     # Deployment & prerequisite check script
├── docs/
│   ├── INSTALLATION.md                # Setup, dependencies & custom point schemes
│   ├── USAGE.md                       # End-user gameplay guide
│   ├── ARCHITECTURE.md                # Technical code documentation
│   ├── PODIUM_SCENE.md                # 13-stage Finale / Podium Ceremony specification & config reference
│   └── PROJECT_STATE.md               # Development status & roadmap
└── README.md
```

---

## Limitations

- **Local Split-Screen Only:** Online multiplayer is not supported (RVGL Lua Modloader restriction).
- **Standalone RVGL Only:** Not compatible with RVGL Launcher's split `packs/` directory layout.
- **Mirrored / Reversed Stages:** `ml.start_race()` does not expose mirrored or reversed track flags. Cup stages flagged as mirrored or reversed display their `[M]` / `[R]` / `[MR]` orientation in thumbnails and cup exports, run in **Normal** direction during gameplay, and show a notice in the Pre-Start Cup Summary.
- **Player Count on Resume:** Because Modloader cannot change the active split-screen player count programmatically, resuming a saved championship requires entering Split-Screen with the same number of players (`2–4`) that started the cup.
- **30-Car Hard Ceiling & Extended Grids (`17–30` Cars):** RVGL's internal car pool (`ml.spawn_car`) caps total cars at `30` (`car_id = 0..29`). Because Modloader has no track-width/collision raycast API, extended `17–30` car grids are aligned from RVGL's native 16-car grid (heading, width, pole line, and slope), but unusually narrow tracks or corners immediately behind the start grid may still crowd edge cars. RVGL's native split-screen HUD / pre-confirm results screen may still display up to 16 cars natively, while the mod's Cup Standings and Podium tables track all `17–30` cars accurately.
