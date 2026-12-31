# Code Architecture & Technical Reference

Complete technical documentation for `mods/splitscreen_championship.lua` (~17,200 lines, `< 165 / 200` top-level locals).

---

## 1. Runtime Environment & Dependencies

- **Target Engine:** Standalone RVGL Build `23.1030a1` (win64) + RVGL Lua Modloader (Lua 5.4 runtime).
- **Script Directives (top of file):**
  ```lua
  --@require custom_gui_utility.lua
  --@priority 0
  ```
- **External Shared Functions (`CustomGuiUtility`):**
  Loaded at top-level and lazily re-verified via `ensure_gui_utility()`:
  - `custom_gui_utility::draw_frame`
  - `custom_gui_utility::draw_panel`
  - `custom_gui_utility::draw_frame_text_box`
  - `custom_gui_utility::draw_carbox_by_model`
- **Core Strategy:** Provides a unified `CustomGuiUtility` Cup Selector (`SELECT_CUP`, briefly pulsing `GUI 17` on the custom-cup camera `total_cups - 1` under `game_mode = 7` + `gui_override` — or falling back to `GUI 7` on vanilla-only installs — while preserving `ml.get_gui_color()` and restoring the user's native Single-Player cup selection on exit), then runs championships as chained Single Races (`game_mode = 2` for Single Player via `GUI 2`, or `game_mode = 15` for 2–4P Split-Screen via `GUI 20`) with persistent roster enforcement, reverse championship grids, custom scoring, and frontend podium restoration.

---

## 2. State Machine (`App.state`)

All lifecycle transitions are driven by `App.state`:

```mermaid
flowchart TD
    IDLE["IDLE (Frontend)"] -->|GUI 2 Custom Championship / GUI 20 Championship + Save Exists| RESUME["RESUME_PROMPT (GUI 21)"]
    IDLE -->|GUI 2 Custom Championship / GUI 20 Championship + No Save| CUP["SELECT_CUP (Unified Lua UI)"]
    RESUME -->|Resume & Player Count OK| FADE
    RESUME -->|Resume Mismatch| IDLE
    RESUME -->|New Cup| CUP
    RESUME -->|Esc| IDLE

    CUP -->|Confirm Cup| DIFF["SELECT_DIFFICULTY (GUI 3)"]
    CUP -->|Esc| IDLE
    DIFF -->|Confirm| NAMES["SELECT_NAMES (GUI 4)"]
    DIFF -->|Esc| CUP
    NAMES -->|Confirm| CARS["SELECT_CARS (GUI 5/24)"]
    NAMES -->|Esc| DIFF
    CARS -->|Intercept GUI 6| PRESTART["PRE_START_SETTINGS"]
    CARS -->|Esc| NAMES
    PRESTART -->|Esc SP & Split-Screen| CARS
    PRESTART -->|Start Championship| FADE

    LOAD -->|on_race_start| RACING["RACING"]
    RACING -->|Pause -> Skip Track Yes| FINAL["POST_RACE_FINAL"]
    RACING -->|Mid-Race Quit to Frontend| IDLE
    RACING -->|All Humans Finish| WAIT["WAITING_FOR_CONFIRM"]
    WAIT -->|Enter / FIRE| PRETALLY["POST_RACE_PRE_TALLY"]
    PRETALLY -->|Enter / FIRE| TALLY["POST_RACE_TALLYING"]
    TALLY -->|Ticks Complete or Enter / FIRE| FINAL
    FINAL -->|Enter / FIRE| FADE["STAGE_TRANSITION_FADE"]

    FADE -->|More Stages| LOAD["LOADING_RACE"]
    FADE -->|Final Stage Done| RETPOD["RETURNING_TO_PODIUM"]
    RETPOD -->|on_level_start Frontend| PODIUM["PODIUM_CEREMONY"]
    PODIUM -->|Enter / FIRE / Esc| IDLE
```

- **`TRANSITIONING` (cancellable sequence-guarded transition + watchdog):** Used by `schedule_menu_transition(delay_ms, fn, target_state)` (cancelling any prior timer via `ml.clear_timeout` and validating `App.transition_seq`, with a `0.75s` watchdog fallback) whenever Lua navigates between native RVGL menus via `ml.open_gui()`, preventing overlapping timer races, `GUI 20` response-ID wipes, `GUI 3` `PrevMenu == -1` softlocks, and duplicate GUI callbacks.

---

## 3. Constants & Compatibility Wrappers

Located at the top of `mods/splitscreen_championship.lua`:

- **User-Configurable Settings (top of file):**
  - `MAX_LAPS_OVERRIDE = 255` — maximum selectable lap count (both global Forced Laps and per-stage Change Laps) in the Pre-Start UI (easily editable; RVGL supports `1..2147483647`).
  - `MAX_CUP_STAGES = 50` — safety cap on tracks per cup in Pre-Start Track Management.
  - `MENU_ANIM_CONFIG` — custom GUI transition timing (`slide_duration = 0.35` for linear slide-in from left and slide-out down across Cup Selection, Pre-Start, Post-Race Standings, and Podium Stage 12 exit; set to `0` to disable).
  - `PODIUM_CONFIG` — centralized static tuning block for the 13-stage Podium Ceremony (`camera`, `stock_campos`, `stock_pedestals`, `car_drop`, `trophy`, `vfx`, `timings`, `text`, `reveal_ui`, `final_msg_ui`; see [PODIUM_SCENE.md](PODIUM_SCENE.md)).
- **Paths & Save Format:**
  - `DATA_DIR = "splitscreen_championship_data"` — base mod data folder under `<RVGL>/mods/`.
    > **Note on Mod Directory Renames:** `CupParser.MOD_CUPS_REL` (`"mods/" .. DATA_DIR .. "/mod_cups"`) derives from `DATA_DIR`. If the mod data directory is ever changed or relocated, update `DATA_DIR` along with any hardcoded path references in `STRINGS`, `scripts/deploy.ps1`, and the documentation.
  - `POINT_SCHEMES_REL = "mods/splitscreen_championship_data/point_schemes.txt"`
  - `PODIUM_MESSAGES_REL = "mods/splitscreen_championship_data/podium_messages.txt"`
  - `CUSTOM_CAR_CLASSES_REL = "mods/splitscreen_championship_data/custom_car_classes.txt"` (with automatic read fallback to `CustomCpuClasses.LEGACY_FILE_REL = "mods/splitscreen_championship_data/custom_cpu_classes.txt"` if absent)
  - `LANGUAGE_STRINGS_REL = "mods/splitscreen_championship_data/language_strings"`
  - `SAVE_VERSION = 2` (active mid-cup checkpoints only; per-profile Pre-Start preset persistence was removed in favor of direct Cup-file baselines).
- **Top-Level `GameModes` Registry & Capability Map:**
  - `GameModes.DEFAULT = "Championship"` (currently the only registered mode in `GameModes.REGISTRY`, with `ORDER`, `LOWER_TO_ID`, `normalize()`, `resolve()`, `get()`, `is_rule_applicable()`, and `supports_original_txt()`).
  - Each registered mode declares `supports_original_txt` and an `applicable_rules` capability map (`cpu_count`, `laps_override`, `point_system`, `pickups`, `player_car_class`, `cpu_car_class`, `cpu_car_pool`, `cpu_custom_skins`, `reverse_grid`, `track_editor`) so future modes (e.g., Knockout Tournament) can selectively disable inapplicable Pre-Start rules and Original `.txt` export without refactoring saves or parsers.
  - Classic `.txt` cups always resolve to `GameModes.DEFAULT` (`"Championship"`). In `.modcup` (`FormatVersion = 1`), `GameMode = Championship` is written under `[Cup]` directly below `FormatVersion = 1` and parsed case-insensitively (accepted in `[Cup]` or `[Rules]`). Unrecognized `GameMode` values are logged and silently ignored (omitted from the Cup Selector).
    > **Format Version Note:** Missing/omitted `GameMode` defaults to `"Championship"` **only in `FormatVersion = 1`**. Starting when **`FormatVersion = 2`** is introduced in the future, `GameMode` will become a mandatory field.
- **Input & Audio Constants:**
  - SDL keycodes grouped in `KEY`: `KEY.RETURN (13)`, `KEY.ESCAPE (27)`, `KEY.F8`, `KEY.KP_ENTER (1073741912)`, `KEY.RIGHT`, `KEY.LEFT`, `KEY.DOWN`, `KEY.UP`, `KEY.LSHIFT`.
  - SDL GameController button keycodes grouped in `PAD` (`1000 + SDL_GameControllerButton`): `PAD.A (1000)`, `PAD.B (1001)`, `PAD.BACK (1004)`, `PAD.START (1006)`, `PAD.DPAD_UP (1011)`, `PAD.DPAD_DOWN (1012)`, `PAD.DPAD_LEFT (1013)`, `PAD.DPAD_RIGHT (1014)` (`PAD.KEY_MIN = 1000 .. PAD.KEY_MAX = 1020`).
  - Dynamic input-device tracking (`last_input_mode = "keyboard" | "gamepad"`): updated on every `on_key_pressed()` call so `Locale.t()` automatically resolves `_pad` hint variants when a gamepad button was last pressed and keyboard hints when a keyboard key was last pressed.
  - Input helpers (`is_accept_input`, `is_back_input`, `is_up_input`, `is_down_input`, `is_left_input`, `is_right_input`) accept keyboard SDL keycodes, explicit SDL GameController menu buttons (taking precedence over `action` bindings so custom driving bindings on `A`/`B`/`D-Pad` never hijack menu navigation), and digital RVGL action bindings (`FIRE`, `PAUSE`, `ACCELERATE`, `REVERSE`, `LEFT`, `RIGHT`).
  - `SFX`: `NAV = 34`, `CONFIRM = 30`, `CANCEL = 29`, `FANFARE = 4`.
- **Visual Theme & Player Colors:**
  - `FRAME_COLORS`: Maps `ml.get_gui_color()` (`0` Blue, `1` Red, `2` Yellow) to RGB via `get_theme_rgb()`.
  - `PLAYER_COLORS` (inline sprite color tags) and `PLAYER_RGB` (table row highlight RGBA): P1 Cyan, P2 Gold, P3 Green, P4 Redish.
- **Car Classification & Pacing:**
  - `CLOCKWORK_CARNAGE_RATING = -221`, `DEFAULT_CLOCKWORK_FOLDERS = { wincar, wincar2, wincar3, wincar4 }`.
  - `RATING_NAMES`: Maps `-221` (`Clockwork Carnage`) and `0..5` (`Rookie` through `Super Pro`).
  - `CPU_CLASS_MODES` (11 built-in ordered mode identifiers including `MATCH_PLAYERS` ("Match Players Cars") and `MATCH_PLAYER_CLASS` ("Match Players Class"); custom classes from `custom_car_classes.txt` occupy indices `12+`), `CustomCpuClasses.PLAYER_CLASS_MODES` (9 built-in ordered mode identifiers: `ANY_CAR`, `CUP_CLASSES`, `RATING_ROOKIE`..`RATING_SUPERPRO`, `RATING_CLOCKWORK`; shared custom classes occupy indices `10+`, plus independent cup-embedded `[CustomPlayerClass]` slot), & `FORCED_CLASS_RATING` (maps `RATING_ROOKIE`..`RATING_SUPERPRO` to `0..5`).
  - `STOCK_MAX_MODEL_ID = 27`, `MAX_NATIVE_CARS = 16`, `MAX_TOTAL_CARS = 30`, `DEBOUNCE_SECONDS = 0.60`, `TALLY_TICK_SECONDS = 0.30`, `FADE_SECONDS = 2.00`, `FADE_TEXT_IN_SECONDS = 0.50`, `FADE_TEXT_OUT_SECONDS = 0.50`.
- **Compatibility Helpers:**
  - `get_gui_button_str_id(gui_id, button_id)`: Wraps `ml.get_gui_button_string_id` with fallback to `ml.get_gui_button_text`.
  - `safe_atan2(y, x)`: Lua 5.4 compatibility (`math.atan2` was removed in Lua 5.4; falls back to two-argument `math.atan(y, x)`).
  - `sprite_safe(text)` (backed by `SPRITE_DIACRITIC_MAP`): Transliterates Polish and common European Latin UTF-8 diacritics to ASCII because RVGL's `gfx/font.bmp` bitmap sprite font lacks those glyphs.
  - `check_game_sprite_font()` / `measure_ui_text()` / `draw_ui_text()`: Verifies `gfx/font.bmp` availability at startup (and guards against zero-width sprite measurements at runtime); if missing (e.g. RVGL Launcher `packs/` installs), logs a clear warning to `modloader.log` and automatically falls back to Modloader's built-in `ml.draw_text()` / `ml.measure_text()` with dynamic height-matched scale calibration (also bypassing `draw_frame_text_box` so no UI prompt goes blank).
  - `format_time(sec, is_estimated)`: Formats `MM:SS.mmm` with a leading `~` when estimated.
  - `format_points_preview(pts, prefix, max_w, scale)`: Formats the full comma-separated point list if it fits within `max_w` (measured via `measure_ui_text`), appending `,...` only when values genuinely overflow the line.

---

## 4. Internal Modules

### Module 1 — `Locale`

- **Hardcoded English Only (`STRINGS.English`):** English is the sole dictionary hardcoded in `mods/splitscreen_championship.lua`, serving as both the default language (zero external file I/O when RVGL is set to `English`) and the per-key fallback for all other languages (including `_pad` gamepad variants and `ordinal_style` used by `UI.format_place_ordinal()`).
- **Lazy On-Demand External Language Loader (`Locale.ensure_loaded()`, `Locale.resolve_language_stem()`, `Locale.find_language_file()`, `Locale.load_language_file()`):**
  - Tracks `Locale.loaded_lang` and `Locale.loaded_dict` so at most **one** external language dictionary is ever loaded into memory, and **only** when that language is selected in RVGL (`ml.get_game_language()`). Switching RVGL's language at runtime automatically unloads the old dictionary and loads the new file (transient `nil`/empty startup reads fall back to English without caching `nil`).
  - Maps RVGL's display language name (e.g. `"Polski"`, `"Français"`) to RVGL's `<RVGL>/strings/<stem>.txt` filename stem (e.g. `"polish"`, `"french"`) by lazily reading `\LN<Name>` headers from `<RVGL>/strings/*.txt` (with `Locale.KNOWN_RVGL_STEMS` fallback), then resolves `mods/splitscreen_championship_data/language_strings/cc_mod_<stem>.txt` (primary, e.g. `cc_mod_polish.txt`) or `cc_mod_<display_name>.txt` (secondary fallback, case-insensitive, ignoring `_`-prefixed files like `_english_template.txt`).
  - Parses UTF-8 (BOM-safe, normalized line endings), skips empty lines and `#` / `;` / `--` comments, splits `key = value` on the first `=`, strips optional surrounding `"..."` quotes (preserving intentional leading/trailing spaces), checks `ml.read_file`'s `truncated` flag, validates every entry's `%d`/`%s` format specifiers against `STRINGS.English` at load time (`Locale.validate_value_format()` — rejecting bad lines with exact line numbers in `modloader.log` and falling back to English), and prints missing/unknown key audits when `ml.is_dev_mode_enabled()` is `true`.
- `Locale.t(key, ...)`: Calls `Locale.ensure_loaded()`, resolves `<key>_pad` when `last_input_mode == "gamepad"`, falls back `loaded_dict → STRINGS.English → key`, and guards `string.format` with `pcall` (falling back to English with a one-time warning if runtime formatting ever fails).
- `Locale.ts(key, ...)`: Wrapper around `Locale.t(...)` piped through `sprite_safe()` for `ml.draw_game_sprite_text()`.

> **Developer / Maintainer Note — Keeping External Language Files in Sync:**
> Polish is no longer hardcoded in `mods/splitscreen_championship.lua`; it lives in `mods/splitscreen_championship_data/language_strings/cc_mod_polish.txt` (alongside the translator template `language_strings/_english_template.txt`). **Whenever any text key is added, renamed, removed, or has its `%d`/`%s` placeholders changed in `STRINGS.English`, you MUST update `cc_mod_polish.txt` and `_english_template.txt` accordingly.** Running `scripts/deploy.ps1` automatically checks English vs bundled language file parity and warns on any missing, stale, or mismatched keys.

### Module 2 — `CupParser`

Responsible for inspecting both RVGL's loaded championship API and the raw `cups/<folder>.txt` definition file.

- `build_level_folder_map()`: Builds a lowercase map `folder -> level_id` across all loaded RVGL levels (`0 .. ml.get_total_levels_count() - 1`).
- `find_cup_txt_path(cup_folder)`: Performs direct lookup (`cups/<folder>.txt`) followed by a case-insensitive scan of `ml.list_files("cups")`.
- `get_vanilla_cup_classes(cup_folder, cup_name)`: Provides built-in 6-element `CLASSES` defaults for vanilla cups (`Bronze`, `Silver`, `Gold`, `Platinum`) when no `CLASSES` directive is present in a `.txt` file.
- `CupParser.parse(cup_id)`:
  1. Iterates `0 .. ml.get_championship_stage_count(cup_id) - 1`, calling `ml.get_championship_stage_info(cup_id, s)` to gather `level_id`, `name`, `folder`, `laps`, `mirrored`, `reversed`, and flags any unresolved stage in `missing_tracks`.
  2. Parses `cups/<folder>.txt` (stripping `;` comments) for:
     - `NUMCARS` (clamped `1..30`, default `8`)
     - `POINTS` (integer list, default `{ 10, 6, 4, 3, 2, 1 }`)
     - `CLASSES` (6-rating distribution `{ Rookie, Amateur, Advanced, SemiPro, Pro, SuperPro }`)
     - `PICKUPS` (`true`/`false`/`1`/`0`/`on`/`off`/`yes`/`no`, default `true`)
     - `STAGE <idx> <track_folder> ...` (cross-checked against `folder_to_lid` so custom cups referencing uninstalled track folders are caught even if RVGL drops invalid stages)
  3. Returns a structured cup descriptor with `base_name`, `original_stages` (deep-copied baseline for `(MOD)` tracking & Reset), mutable working `stages`, and `valid = (#stages > 0) and (#missing_tracks == 0)`.
- **Track Management, Reversed-Track & Cup Export Helpers:**
  - `CupParser.clone_stages(stages)` (preserves `missing`), `CupParser.is_stage_missing(st)`, `CupParser.count_missing_stages(cup)`, `CupParser.recompute_missing_state(cup)`, `CupParser.format_missing_names(names, max_show)`, `CupParser.stages_equal(a, b)`, `CupParser.recompute_special_dir(cup)`.
  - `CupParser.can_level_reverse(entry)`: Lazily cached check verifying `levels/<folder>/reversed/` contains `.pan`, `.fan`, `.taz` (plus reversed `.inf`/`ENDPOSREV` for Sprint tracks) and `ml.get_level_length(lid, true) > 0`.
  - `CupParser.get_selectable_tracks()`: Cached by `ml.get_total_levels_count()`; returns all installed `Normal` (`type == 0`) and `Sprint` (`type == 4`) race tracks (stock + custom, including locked) in native RVGL level order.
  - **Unified Cup Catalog, `.modcup` Parser & Dual Exporters (`cups/` + `mod_cups/`):** `CupParser.parse()` & `CupParser.parse_from_txt(path, stem, opts)` (supporting quoted space-containing `STAGE` folders via `parse_txt_stage_rest()`, `require_stages` filtering so non-cup `.txt` files like `readme.txt` are ignored, defaulting `player_class_mode = "ANY_CAR"`, and skipping soft-deleted files via `CupParser.is_soft_deleted_content()`), `CupParser.parse_from_modcup(path, stem, opts)` (line-tracked INI `.modcup` parser with per-field default recovery, full support for spaces in all names, case-insensitive `GameMode` validation under `[Cup]`/`[Rules]` silently omitting unrecognized modes while defaulting missing `GameMode` to `"Championship"` in `FormatVersion = 1`, `Obtain`/`NumTries`/`QualifyPos`/`UnlockPos` accepted in either `[Cup]` or `[Rules]`, `PlayerCarClass` in `[Rules]` defaulting to `"ANY_CAR"`, embedded `[CustomPoints]`/`[CustomPlayerClass]`/`[CustomCpuClass]`, soft-delete marker skipping, and visible `parse_error = { line, reason }` stubs on fatal syntax errors), `CupParser.soft_delete_mod_cup(cup)` (overwrites a `mod_cups/` file with `; DELETED - safe to remove manually` and updates `mod_cups/_DELETED_FILES.txt` via `CupParser.refresh_deleted_index()`), `CupParser.list_base_cups()` (`mod_cups/*.txt`), `CupParser.list_mod_custom_cups()` (`mod_cups/*.modcup`), `CupParser.build_unified_cup_list()` (scans both `cups/` and `mod_cups/` for `.txt` and `.modcup` files, deduplicating native RVGL `cups/*.txt`, classifying by format into `stock` → `game` `.txt` → `mod_base` `.txt` → `mod_custom` `.modcup` A–Z, with path-scoped unique `cup_key`s for cross-folder files), `CupParser.filter_unified_cups()` (`all` | `original` | `mod_custom` + multi-word filter), `CupParser.find_duplicate(cup_name, file_stem, save_type)` (overwrite prompt for matching format in `mod_cups/` + cross-folder/cross-format duplicate name warning showing the matched file path), `CupParser.export_original_cup()` (`mod_cups/*.txt`, max `16` stages, `4–16` cars, `NumTries` `0–100`, `QualifyPos` `1–3`, `UnlockPos` `1–3`, requires `PlayerCarClass == "ANY_CAR"`), and `CupParser.export_mod_custom_cup()` (`mod_cups/*.modcup`, `FormatVersion = 1`, `GameMode` & `Obtain` under `[Cup]`, `NumTries` (`-1` Infinite or `0–100`)/`QualifyPos`/`UnlockPos`/`PlayerCarClass` under `[Rules]` — exporting `Classes` whenever `CpuCarClass` or `PlayerCarClass` is `CUP_CLASSES` — up to `50` stages, `2–30` cars, all custom rules + embedded points/Player/CPU classes preserving raw entries).

### Module 3 — `PointSchemes`

- `PointSchemes.build_list(cup_points, cup_points_name)`:
  - Builds the 5 built-in schemes: `CUP_DEFAULT` (displays `"Cup Default (<Name>)"` when a `.modcup` embeds a named `[CustomPoints]` section), `CLASSIC` (`10,6,4,3,2,1`), `EXTENDED_12` (`15,12,10,8,6,5,4,3,2,1`), `EXTENDED_20` (`25,22,20,18,16,15,14,13,12,11,10,9,8,7,6,5,4,3,2,1`), and `FULL_GRID_30` (`30,29,28,...,3,2,1`).
  - If `mods/splitscreen_championship_data/point_schemes.txt` exists, parses every non-comment (`#`, `;`, `--`) `Name=values` line into `CUSTOM_<n>` schemes.

### Module 4 — `SettingsBackup`

Centralized state-guard ensuring RVGL's user settings, profile unlocks, GUI strings, overlays, audio, and frontend scene are always restored cleanly — including on abort, `on_profile_change()`, `on_quit()`, and `shutdown()`.

| Function | Responsibility |
| :--- | :--- |
| `capture_game_settings()` | Snapshots `laps`, `cars`, `pickups`, `multiplayer_cpu`, `random_cars`, `random_tracks`, and `screensaver` once before modifying them. |
| `restore_game_settings(keep_screensaver_off)` | Restores all snapshotted RVGL settings; optionally keeps `screensaver` off while entering the Podium Ceremony. |
| `apply_temp_cup_unlocks()` | Snapshots `ml.is_championship_unlocked(cid)` for all cups, unlocks valid cups, and forces invalid (missing-track) cups locked. |
| `restore_cup_unlocks()` | Restores every cup's original profile unlock flag immediately upon leaving `GUI 17` (preventing false unlocks in mods like `AdditionalUnlocks`). |
| `apply_temp_player_car_locks(allowed_set)` / `restore_temp_player_car_locks()` | Snapshots `ml.is_car_model_unlocked(mid)` across all installed models once per `GUI 5` entry (after a `50ms` handoff window so `additional_unlocks.lua`'s `10ms` `GUI 4` timer and `first_frame` check finish on real unlocks), temporarily locks disallowed models and unlocks allowed cup models while inside `GUI 5`/`GUI 24`, and restores every snapshotted unlock flag immediately upon leaving `GUI 5`/`GUI 24`, entering Pre-Start, switching players, or exiting. |
| `restore_pause_patch()` | Restores the replaced `GUI 1` string (`string_id = 124`) via `ml.replace_string` and calls `ml.stop_gui_override()` if active. |
| `set_track_sfx_muted(muted)` | Mutes/unmutes GUI sound type `3` while inside Car Selection (`GUI 5`/`24`) so background track preview SFX do not bleed during `GUI 6` interception. |
| `set_nav_sfx_muted(muted)` | Mutes/unmutes GUI sound type `0` during the brief `SELECT_CUP` frontend camera pulse so pulsing `GUI 17`/`7` emits no extra menu beep. |
| `set_cup_cam_override(enabled)` | Coordinates `ml.start_gui_override()` / `ml.stop_gui_override()` for the `SELECT_CUP` camera pulse without prematurely dropping other active overrides. |
| `set_gui20_override(enabled)` | Targeted `ml.start_gui_override()` active **only** while the injected Championship button is highlighted on `GUI 20`, preventing RVGL's native `GUI 2 btn[1]` handler from racing with Lua or leaving `ml.is_in_loading_screen()` stuck `true`. |
| `set_gui2_override(enabled)` / `restore_gui2_patch()` | Targeted `ml.start_gui_override()` active **only** while the injected `Custom Championship` button is highlighted on `GUI 2`, plus immediate restoration of the borrowed donor button's original string span whenever leaving `GUI 2` or shutting down. |
| `restore_podium_scene()` | Deletes all podium-spawned objects (Sparks `16`, Fireworks `19`, Cup trophy `48`), restores wincars (`model_id`, `skin_id`, rendering offset, position, angles, `controller`, `top_speed`, `steer_rate`, `wheel_engine_ratio[0..3]`), restores the snapshotted `GUI 0` camera (`menu_cam`), and restores `screensaver`. |
| `set_standings_override(enabled)` | Tracks and toggles `ml.start_gui_override()` / `ml.stop_gui_override()` for the post-race Cup Standings overlay (`POST_RACE_*`) and the in-race stage transition fade (`STAGE_TRANSITION_FADE`). |
| `set_gui1_lock(enabled)` / `set_standings_pause(enabled)` | Activated when entering Custom Cup Standings (`POST_RACE_*`) and held through the in-race `STAGE_TRANSITION_FADE` (leaving `WAITING_FOR_CONFIRM` native GUI completely untouched both while CPUs are driving and after all racers finish so `Up`/`Down` spectating and normal `Esc` pause work freely until `Enter`): `set_gui1_lock(true)` holds an input-locked, off-screen `GUI 1` (`(-4000, -4000)` with restored coordinates, cursor pinned to row `0`, muted GUI nav SFX, and preserved `ml.get_gui_color()`) to lock `Up`/`Down` spectator switching & `Esc`, and `slow_cpu_cars()` slows **all** CPU cars down to a `2.5` MPH crawl via `set_car_top_speed` (restored on exit), avoiding both Split-Screen `controller=0` crashes and AI stuck-car reposition loops. |
| `set_finish_prompt_hidden(hidden)` | Temporarily blanks RVGL's native end-of-race `"Press Pause to continue"` string (`string_id = 526`, universal across all RVGL language files) via `ml.replace_string(526, " ", 1)` starting in `on_race_start()` so it never overlaps the custom bottom prompt banner, restoring the original string immediately on standings entry / exit / `restore_all()`. |
| `restore_post_race_pause_buttons()` | Restores `selectable = true` on any post-race `GUI 1` buttons (`Restart Race` `136`, `Next Track` `124`, `View Replay` `139`) greyed out via `ml.replace_gui_button(1, idx, sid, false)` during `WAITING_FOR_CONFIRM`. |
| `restore_all()` | Calls all restore routines in safe order (`post_race_pause_buttons`, `finish_prompt_hidden`, `standings_pause`, `pause_patch`, `gui2_patch`, `standings_override`, `gui20_override`, `gui2_override`, `cup_cam_override`, `nav_sfx_muted`, `temp_player_car_locks`, `cup_unlocks`, `track_sfx_muted`, `podium_scene`, `game_settings`). |

### Module 5 — `RosterManager` & `CarCatalogCache`

Manages car catalog scanning, CPU roster construction, standings sorting, in-race enforcement, and reverse starting grids.

- **`CarCatalogCache`, `ensure_car_catalog_scanned()`, & `CustomCpuClasses`:**
  - Cached by `ml.get_total_car_models_count()` so scanning runs once per car catalog state.
  - Scans all car models (`0 .. total_models - 1`) to detect:
    - `has_superpro_cpu`: At least one `rating == 5` model with `ml.is_car_model_cpu_selectable(mid) == true`.
    - `clockwork_default`: Models whose normalized folder name is in `DEFAULT_CLOCKWORK_FOLDERS` (`wincar`..`wincar4`).
    - `clockwork_custom` / `has_clockwork_rating`: Models with `api_rating == -221` (with fallback parsing of `Rating` in `cars/<folder>/parameters.txt` in case RVGL clamps negative ratings in memory).
    - `folder_to_model` & `rating_models_stock` / `rating_models_all`: Lowercase `cars/<folder>` lookup map and CPU-selectable per-rating model ID lists for validating custom CPU classes and expanding class preset keywords (`Rookie`..`SuperPro`, `RookieStock`..`ProStock`).
  - **`CustomCpuClasses.load_once()` & `CarCatalogCache.get_car_name()`:** Parses `mods/splitscreen_championship_data/custom_car_classes.txt` (falling back automatically to legacy `custom_cpu_classes.txt` if absent; `[Class Name]` INI sections with one or comma-separated car folders and/or class preset keywords per line) **strictly once** on the first frontend load (`on_level_start()` / first frontend `update(dt)` frame when `game_mode == 10` and `ml.get_total_car_models_count() > 0` — avoiding early `init()` car-API calls). Shared by both **CPU Car Class** and **Player Car Class**. Expands `CustomCpuClasses.CLASS_KEYWORDS` (`Rookie`..`SuperPro` and `RookieStock`..`ProStock`, respecting `CPUSelectable` so hidden cars like `ufo`/`trolley` never leak into rating tiers) and validates explicit car folders against `CarCatalogCache.folder_to_model` (bypassing `CPUSelectable`), deduplicating overlapping model IDs, hiding classes with 0 valid cars, flagging partially missing classes (or 0-match keywords) with `has_missing = true`, and recording compact `preview_entries` for `UI.build_cpu_pool_preview()` / `UI.build_player_pool_preview()`. Car display names are resolved and cached via `CarCatalogCache.get_car_name(model_id)` (reading `Name` from `cars/<folder>/parameters.txt` with a validated `ml.get_car_name_from_model()` fallback) so Pre-Start player rows, pool previews, and CPU roster names never read volatile memory from `ml.get_car_name_from_model()` per frame.
- **Player Car Restriction Subsystem (`CustomCpuClasses` + `SettingsBackup` + `MenuFlow` + `UI`):**
  - **Independent Embedded Slot & Mode Table:** `CustomCpuClasses.PLAYER_CLASS_MODES` (`ANY_CAR`, `CUP_CLASSES`, `RATING_ROOKIE`..`RATING_SUPERPRO`, `RATING_CLOCKWORK`) + `CustomCpuClasses.cup_embedded_player_class` (independent of `cup_embedded_class` so a single `.modcup` can embed both `[CustomPlayerClass]` and `[CustomCpuClass]`). `get_available_player_class_indices(cup)` hides `CUP_CLASSES` when `cup.classes` is absent, hides `RATING_SUPERPRO` when `not catalog.has_superpro_cpu`, and hides `RATING_CLOCKWORK` when `not catalog.has_clockwork_rating`.
  - **Pool Resolution & Validation:** `CustomCpuClasses.get_player_allowed_pool(idx, cup)` returns `{ unrestricted, models, model_set, label, range_summary, has_missing, missing_folders }` (rating tiers reuse `CPUSelectable == true` pools; `RATING_CLOCKWORK` uses `CarCatalogCache.clockwork_all`; custom classes use `valid_models` where `*Stock` keywords are already stock-only). `CustomCpuClasses.validate_human_players(human_players, idx, cup)` validates all 1–4 human players and drives Pre-Start Left Panel `(INVALID CAR)` highlights and `START_BLOCKED` mismatch reasons. `CustomCpuClasses.evaluate_cup_player_class(cup)` drives the Cup Selector's 4th metadata row (`Player Cars:`) and pre-setup missing-car modals (`all_missing` → forced `Any Car` + `(CR)`, `partial_missing` → playable `(CR)` + red `(MISSING CARS)`).
  - **`GUI 5` Car Locking & `additional_unlocks.lua` Coexistence:** In `MenuFlow.update_frontend()` (`App.state == "SELECT_CARS"`), once `gui == 5` has been open for `>= 0.05s` (past `additional_unlocks.lua`'s `10ms` `GUI 4` timer and `first_frame` check), `SettingsBackup.apply_temp_player_car_locks(pool.model_set)` snapshots all unlock states, locks disallowed models, temporarily unlocks allowed models, and snaps `ml.set_frontend_selected_carbox(0, pool.models[1])` if the active carbox is disallowed (plus per-frame drift guard). `UI.draw_gui5_restriction_banner()` draws the 1-line bottom banner over `GUI 5`/`GUI 24`. `SettingsBackup.restore_temp_player_car_locks()` runs immediately on every exit (`Esc → GUI 4`, `GUI 24` confirm → next player's `GUI 4` or `GUI 6`, Pre-Start entry, `IDLE`, `on_level_start`, `on_profile_change`, `on_quit`, `shutdown`).
  - **Limited-Pool Random Cars (`MenuFlow.randomize_players_from_pool`):** When `SettingsBackup.saved_settings.random_cars == true`, `MenuFlow.confirm_cup_into_setup()` enables `ml.enable_random_cars(true)` for `GUI 3 → GUI 4` so RVGL natively skips `GUI 5` (`P1..PN GUI 4 → GUI 6`). `SELECT_NAMES` intercepts `gui == 6` → `MenuFlow.open_prestart_from_gui6(true)`, disables `ml.enable_random_cars(false)`, shuffles the allowed pool (preferring unique cars across Split-Screen players), assigns models/skins to `App.human_players` and `ml.set_frontend_selected_carbox()`, and locks them for the cup while allowing `Esc` from Pre-Start to open `GUI 5` cleanly.
- **Availability Predicates & `get_available_cpu_class_indices()`:**
  - Always exposes indices `1..9` (`Cup Classes`, `Match Players Cars`, `Match Players Class`, `Wildcard`, `Rookie`–`Pro`). `CustomCpuClasses.resolve_effective_cpu_class(cpu_idx, player_idx)` resolves `MATCH_PLAYER_CLASS` dynamically to the active `Player Car Class` (`ANY_CAR` → `WILDCARD`, `RATING_SUPERPRO` / all-custom classes forcing `Stock + Custom`).
  - Conditionally appends `10` (`Super Pro`, requires `allow_custom == true` and `has_superpro_cpu_cars == true`) and `11` (`Clockwork Carnage`, requires `has_clockwork_carnage_cars == true`), followed by all loaded custom car classes (`12 .. 11 + #CustomCpuClasses.classes`) in file order.
- **`compute_target_ratings(...)`:**
  - Forced ratings (`0..5`): Assigns the exact rating to all CPU slots with `strict_rating = true` (falls back `Super Pro -> Pro` if unavailable).
  - `WILDCARD`: Assigns `-1` (any rating).
  - `CUP_CLASSES`: Allocates CPU slots proportionally to the cup's 6-rating `CLASSES` array using largest-remainder rounding.
  - `MATCH_PLAYERS` (and fallback when a cup has no `CLASSES`): Cycles through the human players' car ratings.
- **`RosterManager.build()`:**
  - Populates human slots `1..player_count` (`car_id = 0 .. player_count - 1`).
  - Populates CPU slots `player_count + 1 .. total_cars` (`car_id = slot - 1`).
  - Assigns CPU `skin_id`: `0` when `opt_cpu_custom_skins == false` (`Stock Only`), or randomized across `0 .. ml.get_car_model_total_skins(mid)` (avoiding duplicate skins per model when possible) when `opt_cpu_custom_skins == true` (`Use Custom Skins`). Missing/deleted skins are validated via `sanitize_car_skin_id()` on save load, race start/spawn, and podium reveal, falling back cleanly to `0`.
  - Special forced pools (`RATING_CLOCKWORK` and `CUSTOM_CLASS:<name>` via `CustomCpuClasses.get_active_pool(custom_cls, allow_custom)`) bypass `CPUSelectable`, preferring unique models first before allowing duplicates. Mixed custom classes respect `Stock Only` vs `Stock + Custom`, while all-custom classes force `Stock + Custom`.
  - Standard pools respect `Stock Only` (`mid <= 27`) / `Stock + Custom` and `is_car_model_cpu_selectable(mid)`, falling back in priority order:
    1. Exact target rating, unique model
    2. If `strict_rating`: exact target rating, allow duplicates (never leaks into other ratings)
    3. Nearby ratings (expanding `dist = 1..5`, preferring lower rating `-1` before `+1`), unique
    4. Exact target rating, allow duplicates
    5. Any allowed car, allow duplicates
  - Deduplicates identical CPU car names by appending `#2`, `#3`, etc.
- **`RosterManager.sort_standings_copy(roster)`:**
  - Returns a sorted copy using tie-breakers: `points DESC` → `wins DESC` → `best_place ASC` → `last_place ASC` → `slot ASC`.
- **`RosterManager.spawn_extended_cars()`:**
  - Runs in `on_race_start()` whenever `#App.roster > 16`.
  - Snapshots RVGL's native 16-car starting grid to derive track-aligned backward/lateral unit vectors, pole line, grid width, and elevation slope (`slope_y`), then computes `N` ordered slots (`4` columns for `17–24` cars, `5` columns for `25–30` cars) and dynamically spawns roster entries `17..N` via `ml.spawn_car(model_id, skin_id, x, y, z)` + `ml.set_car_controller(new_cid, 5)`.
- **`RosterManager.enforce_in_race()`:**
  - Called in `on_race_start()` right after `spawn_extended_cars()`. Verifies every active roster car's `model_id` and `skin_id`, calls `ml.refresh_car(cid)` only when mismatched, restores human player names via `ml.set_player_name`, and logs a warning if a human slot's controller mismatches `entry.player_id`.
- **`RosterManager.apply_starting_grid(extended_slots)`:**
  - For extended `17–30` car grids: on Stage 1 places CPUs ahead and human players at the back of the full `17–30` car grid; on Stage 2+ maps reversed championship standings onto `extended_slots[1..N]`.
  - For native `<= 16` car grids: leaves Stage 1 untouched and applies Reverse Championship Grid on `App.stage_index > 1` using RVGL's native grid slots.

### Module 6 — `Persistence`

Per-profile plain-text key-value storage under `mods/splitscreen_championship_data/saves/` (`Persistence.SAVES_SUBDIR = DATA_DIR .. "/saves"`, `Persistence.SAVES_REL = "mods/" .. DATA_DIR .. "/saves"`):

- **Shared `saves/` Infrastructure & `GameMode` Contract:** `Persistence.ensure_saves_dir()`, `Persistence.get_save_file_paths(filename)`, `Persistence.get_profile_tag()`, and `Persistence.validate_game_mode(raw, context_label)` provide the shared location, path helper, and `game_mode=<id>` validation contract for both active championship checkpoints and all future progress saves (e.g. `progress_<profile>.txt`). Unrecognized `game_mode` values log a warning and return `nil` so incompatible saves are ignored cleanly (missing `game_mode` defaults to `"Championship"` in current version 1/2 saves; future format version 2 `.modcup` files will require `GameMode` explicitly).

#### Active Championship Checkpoints (`saves/cup_sp_<profile>.txt` & `saves/cup_ss_<profile>.txt`)

- **Separate Mode Slots:** Single-Player saves write to `saves/cup_sp_<sanitized_profile>.txt` (`player_count == 1`, `is_single_player=true`), while Split-Screen saves write to `saves/cup_ss_<sanitized_profile>.txt` (`player_count` in `2..4`), keeping active Single-Player and Split-Screen cups fully independent.
- **Format (`SAVE_VERSION = 2`):**
  - Header keys: `version`, `game_mode` (default `"Championship"`), `profile`, `cup_id`, `cup_folder`, `cup_name`, `stage_index`, `is_single_player`, `player_count`, `difficulty`, `pickups`, `laps_override`, `point_scheme_name`, `player_class_mode` (optional, defaults to `"ANY_CAR"`), `player_class_label` (optional English label for Podium `_Details.txt`), `cpu_class_idx`, `cpu_class_mode`, `allow_custom`, `cpu_custom_skins`, `active_points` (comma-separated).
  - Pipe-delimited `stage=` rows: `level_id|laps|mirrored|reversed|folder|name`
  - Pipe-delimited `roster=` rows: `slot|car_id|is_human|player_id|name|model_id|skin_id|points|wins|best_place|last_place`
  - Optional `stage_history=` rows (backward-compatible with existing `SAVE_VERSION = 2` saves): `stage_idx|skipped|slot:place:points,slot:place:points,...` preserving the 2D `App.stage_results` table across quit/resume.
  - Field values are sanitized with `esc_field()` (replaces `|`, `\r`, `\n` with spaces).
- **`Persistence.save()`:** Ensures `DATA_DIR` and `Persistence.SAVES_SUBDIR` exist via `Persistence.ensure_saves_dir()` and writes the serialized checkpoint to the active mode's slot (called once on Pre-Start championship launch and once per completed/skipped stage in `finalize_tally()` / `compute_standings_rows_and_open_pre_tally(true)`).
- **`Persistence.clear(is_sp)`:** Truncates the mode's save file to `""` and clears `App.pending_save` (does not touch the other mode's save).
- **`Persistence.load(is_sp)`:** Reads exclusively from `mods/splitscreen_championship_data/saves/` and validates `SAVE_VERSION == 2`, `Persistence.validate_game_mode(kv.game_mode, full)` (ignoring saves with unrecognized gamemodes), stage level IDs against currently installed levels (`ml.get_level_name(lid)`), `stage_index <= #stages`, and `player_count == 1` (SP) or `2..4` (Split-Screen).
- **`Persistence.apply_loaded_save(saved)`:** Hydrates `App` state (`opt_game_mode`, `is_single_player`, `player_count`, roster, stages) and reconstructs `App.human_players` from the loaded roster.
- **Cup-Driven Pre-Start Baseline (`MenuFlow.apply_cup_baseline_to_prestart(cup)` & `MenuFlow.init_cup_player_class(cup)`):** Per-profile `prestart_settings_<profile>.txt` was removed. Pre-Start always initializes all 8 Championship Rules directly from the loaded Cup file (`cup.baseline`): Original `.txt` cups supply `.txt` fields + defaults (`Laps = Per Stage`, `Player Car Class = Any Car`, `CPU Car Class = Cup Classes`, `CPU Car Pool = Stock + Custom`, `CPU Custom Skins = Use Custom Skins`), while `.modcup` cups supply all 8 rules plus embedded `[CustomPoints]`, `[CustomPlayerClass]` (initialized early on cup confirmation so `GUI 5` & Random Cars have the active restriction immediately), and `[CustomCpuClass]` (validated via shared `CustomCpuClasses.resolve_entries()` into cup-scoped `cup_embedded_player_class` / `cup_embedded_class`).

### Race Launch & Scoring Engine

- **`start_current_stage()`:**
  - Resets per-race tracking buffers (`race_finish_times`, `race_finish_order`, `race_finish_ranks`, `race_finish_src`, `race_finish_seq`, `race_max_zone`, `race_last_zone`, `race_processed`, `all_cars_finished`).
  - Applies persistent RVGL settings (`laps`, `cars = min(total_cars, 16)`, `pickups`, `multiplayer_cpu`, `difficulty`) so Pause → Restart preserves identical rules and `on_race_start()` re-spawns any extra `17..30` cars automatically.
  - Updates frontend selected carbox/skin only when `not ml.is_in_race()` (calling frontend selection setters mid-race errors in Modloader).
  - Invokes `ml.start_race({ game_mode = App.get_race_game_mode(), ... })` (`2` for Single Player, `15` for Split-Screen) with `cars = native_cars` (`<= 16`) and `car_model_id_list` for the first `native_cars` entries (progress is saved once on Pre-Start launch and once on stage advance, avoiding redundant writes on stage launch or resume).
- **`record_car_finish(car_id, source)`, `poll_newly_finished_cars()`, & `are_all_roster_cars_finished()`:**
  - Freezes a car's crossing sequence (`race_finish_seq`), exact `ml.get_race_time()`, and `ml.get_car_ranking_position(car_id)` the instant it crosses the final lap — triggered both from `on_car_lap_complete` (`source = "lap_cb"`) and per-frame polling (`source = "poll"`).
  - `are_all_roster_cars_finished()` verifies all active roster `car_id`s (`0..29`) directly instead of relying solely on RVGL's native `ml.is_race_finished(true)` when `#App.roster > 16`.
  - Prevents post-finish rank corruption caused by RVGL AI continuing to drive cars past the finish line.
- **`compute_standings_rows_and_open_pre_tally(was_skipped)`:**
  - **Skipped stage (`was_skipped == true`):** Records `skipped = true, place = nil, points = 0` for all racers into `App.stage_results[App.stage_index]`, awards `0` points to all racers, increments `App.stage_index`, saves/clears progress, and jumps straight to `POST_RACE_FINAL`.
  - **Completed stage:**
    1. Separates roster into `finished_list` (sorted strictly by crossing `seq`, then `cap_time`, then `frozen_rank`, then `slot`) and `unfinished_list` (sorted by `live_rank`, then track `progress`, then `slot`).
    2. For each finished car, queries `ml.get_leaderboard_time(final_rank)` *after* sorting; uses official RVGL leaderboard time if within `2.5s` of captured `cap_time`.
    3. For each unfinished CPU, estimates progress `frac = clamp((completed_laps + vz / max_z) / race_laps, 0.05, 0.99)`, computes `est_time = now_race_time / frac`, and enforces strict monotonicity (`t <= last_time` → `last_time + 0.35s`).
    4. Hides HUD (`ml.enable_hud(false)`), enables `standings_override` and hidden `GUI 1` `standings_pause`, builds `App.standings_rows` in previous standings order, sets `DEBOUNCE_SECONDS`, and enters `POST_RACE_PRE_TALLY`.
- **`sort_standings_rows_live()` & `finalize_tally()`:**
  - Re-sorts `App.standings_rows` on every `+1` tally tick (`TALLY_TICK_SECONDS = 0.30s`) while updating `cur_rank` (rendered smoothly via exponential lerp on `visual_slot`).
  - `finalize_tally()` commits final `points`, `wins`, `best_place`, `last_place` onto `App.roster`, records every racer's exact race position and awarded points into the 2D `App.stage_results[App.stage_index][slot]` table, increments `App.stage_index`, persists or clears save state, and enters `POST_RACE_FINAL` with a `0.45s` input unlock delay.

### Module 7 — `Podium`

> **Dedicated Podium Documentation:** See [PODIUM_SCENE.md](PODIUM_SCENE.md) for the complete 13-stage specification, `CAMPOS` parser, `PODIUM_CONFIG` schema, and `-dev` `F8` mock preview.

- **`Podium`:** Drives the 13-stage `PODIUM_CEREMONY` sub-state machine (`INIT_POSE` → `CAM_TO_START` → `CUP_FINISHED` → `REVEAL_3RD` / `REVEAL_2ND` / `REVEAL_1ST` → `CAM_TO_PODIUM` → `PODIUM_SHOWCASE` → `FINAL_MESSAGES` → `MESSAGES_HOLD` → `FINAL_STANDINGS` → `FINAL_RACE_SUMMARY` → `EXIT_CAM_GLIDE` → `EXIT_TO_MENU`), running the full 3D ceremony on stock `levels/frontend` and 2D Gold/Silver/Bronze podium cards (`FALLBACK_2D_CARDS`) on any custom frontend, disabling wincar Clockwork AI (`controller = 0` + torque cutoff) at Stage 1 for flicker-free native-gravity drops, spawning the `PODIUM`-aimed Cup trophy (`48`), per-place upward Sparks (`16`), and sphere-randomized Fireworks (`19`), loading and randomizing Stage 9 messages per cup from `mods/splitscreen_championship_data/podium_messages.txt` (`load_podium_messages()` / `podium_pick_final_message()`, falling back to localized `Locale` defaults), exporting Stage 11/12 results via `S` (`Podium.open_csv_export()` / `Podium.export_cup_results_csv()` / `UI.draw_podium_csv_modal()` into `mods/splitscreen_championship_data/cup_results/<name>.csv` + `<name>_Details.txt`), smoothly gliding the camera back to `GUI 0` on exit, and providing `Podium.start_mock_podium(cpu_wins)` (`F8` / `LShift+F8` in `-dev` mode).

### Module 8 — `MenuFlow`

Handles all native RVGL menu integration, unified Split-Screen Cup Selection, frontend camera pulse, and transition/softlock guards.

- **Native Button Discovery & Mode Helpers (`App.get_race_game_mode()`, `App.get_entry_gui_id()`, `App.get_min_cpu_count()`):**
  - `find_gui2_championship_button()`: Locates RVGL's native Championship button on `GUI 2` (`string_id == 20`, with multilingual keyword fallback, defaulting to index `1`).
  - `MenuFlow.find_gui2_donor_button(label)`: Dynamically picks a non-colliding donor button outside `GUI 2` (preferring `GUI 10` Settings slots, explicitly forbidding all active `GUI 2` string IDs and `GUI 0 btn[0]` + adjacent slot so `cargame_mode.lua` never collides) with sufficient string slot span (`slots = 1..3`) for localized `"Custom Championship"` / `"Wlasne Mistrzostwa"`.
  - `find_gui1_next_track_button()`: Locates `Next Track` on Pause Menu `GUI 1` (`string_id == 124`, with multilingual keyword fallback, defaulting to index `2`).
- **Frontend Camera Pulse & State Helpers:**
  - `MenuFlow.CUP_SELECT_CAM_GUI_ID = 17`: Tunable camera pulse target (`17` = `GUI 17` with custom cup `total_cups - 1` selected for the `TROPHYUSER` view, auto-falling back to `7` Cup Summary when `total_cups <= 4`; `7` = always Cup Summary; `nil` = disabled).
  - `MenuFlow.start_cup_summary_camera_pulse()` / `stop_cup_summary_camera_pulse()` / `restore_cup_cam_saved_champ()`: Snapshots `ml.get_gui_color()` and `ml.get_frontend_selected_championship()`, opens the camera target GUI under `game_mode = 7` + `cup_cam_override` + muted nav SFX (starting immediately at `0ms` from `GUI 20`), enforces the saved frame color every frame so RVGL's random GUI color cycling never flickers the UI, closes the native GUI once active, and restores the user's original Single-Player cup selection upon leaving `SELECT_CUP`.
  - `MenuFlow.is_frontend_setup_state()`: Identifies frontend setup/transition/ceremony states (`SELECT_CUP`, `PRE_START_SETTINGS`, `TRANSITIONING`, `SELECT_DIFFICULTY`, `SELECT_NAMES`, `SELECT_CARS`, `RESUME_PROMPT`, `STAGE_TRANSITION_FADE`, `PODIUM_CEREMONY`, plus `IDLE` when a native frontend GUI is visibly open `gui >= 0`) that bypass RVGL's transient/stuck frontend `ml.is_in_loading_screen()` flag (for example on custom frontends with identical camera points such as `frontendh1`/`h2`/`h4`).
  - `MenuFlow.cancel_pending_transition()` / `cancel_prevmenu_repair()` & sequence-guarded `schedule_menu_transition(delay_ms, fn, target_state)`: Cancels prior pending timeouts via `ml.clear_timeout()` and enforces a monotonic `App.transition_seq` so overlapping transitions can never race.
- **`MenuFlow.update_frontend()`:**
  - Injects the borrowed `GUI 2` Championship button onto `GUI 20` **only when `MenuFlow.is_gui20_splitscreen()` is `true`** (entered via `GUI 19` Split-Screen player selection or returning from Split-Screen cup setup; hidden completely in Online Multiplayer entered via `GUI 18` without `GUI 19`, with `App.gui20_response_id` cleared and `gui20_override` disabled), and injects the localized `Custom Championship` button onto `GUI 2` (`App.gui2_response_id`, `App.gui2_remember`, targeted `SettingsBackup.set_gui2_override(on_custom_champ)` with immediate donor-string restoration when leaving `GUI 2`).
  - Runs a `0.75s` `TRANSITIONING` watchdog so a dropped timer can never hang menu flow.
  - Manages the `SELECT_CUP` camera pulse completion (`0.60s` cap) and rate-limits (`0.25s`) closing stray native GUIs during `SELECT_CUP` / `PRE_START_SETTINGS`.
  - Tracks progression `SELECT_DIFFICULTY (GUI 3)` ↔ `SELECT_NAMES (GUI 4)` ↔ `SELECT_CARS (GUI 5/24)` and intercepts `GUI 6` (Track Selection) via `MenuFlow.open_prestart_from_gui6()`.
  - Detects `GUI 3` dismissal to `PrevMenu == -1` or stale `GUI 20`/`0` (distinguishing `Esc` from normal `GUI 3 → GUI 4` glides via `App.difficulty_confirmed`) and routes cleanly back to `MenuFlow.enter_cup_selection(true)`, plus `2.5s` stuck `gui == -1` recovery for `SELECT_NAMES`, `SELECT_CARS`, and dirty `IDLE`.
- **`MenuFlow.update_pause_menu()`:**
  - While `App.state == "RACING"` and `GUI 1` is open, replaces `Next Track`'s string with localized `Skip Track` and enables `ml.start_gui_override()` **only** when the `Skip Track` button is currently highlighted (leaving `Continue`, `Restart`, `Options`, and `Quit` completely native).
- **`MenuFlow.on_gui_response(gui_id, response)`:**
  - Ignores synthetic responses during `cup_cam_override`, handles `GUI 20` `Esc` under `gui20_override` (`→ GUI 19`), and routes isolated `GUI 21` confirmation dialogs via `App.active_yesno_mode` (`"RESUME_SAVE"` or `"SKIP_TRACK"`).
  - Respects the car search-bar guard (`ml.get_car_search()` on `GUI 5`).
  - Repairs RVGL's `PrevMenu` stack corruption after Lua `ml.open_gui()` calls via cancellable transitions (`15–55ms`) and `App.menu_stack_dirty` back-step mapping (`20 → 19 → 18 → 2 → 0`).

### Module 9 — `UI`

100% `CustomGuiUtility`-based overlay rendering (with dark translucent backdrops behind frames for readability) plus a lightweight scoped transform/clip layer (`UI.xf`, `UI.anim`, `UI.rect`, `UI.image`, `UI.image_part`, `UI.set_clip`, `UI.clear_clip`, and offset/alpha-aware wrappers around `draw_frame`, `draw_panel`, `draw_carbox_by_model`, and `draw_ui_text`) driving configurable transitions (`MENU_ANIM_CONFIG`):
- **Cup Selection (`SELECT_CUP`) & Pre-Start (`PRE_START_SETTINGS`):** Pure linear slide in from left off-screen on entry and slide down off-screen (input-locked while exiting) on leave/confirm (`slide_duration = 0.35s`). Pre-Start modals remain un-animated.
- **Post-Race Standings (`POST_RACE_PRE_TALLY` / `POST_RACE_TALLYING` / `POST_RACE_FINAL`):** Pure linear slide in from left off-screen on entry and slide down off-screen after final Enter before `STAGE_TRANSITION_FADE` (with stationary dimmed backdrop).
- **Podium Stage 12 (`FINAL_RACE_SUMMARY`):** Pure linear slide down off-screen on exit back to Main Menu (playing concurrently with the start of 3D `EXIT_CAM_GLIDE` or via `EXIT_SUMMARY_OUT` on 2D frontends). All other screens/stages remain un-animated.

| Function | Active State(s) | Purpose |
| :--- | :--- | :--- |
| `UI.draw_unified_cup_selector()` | `SELECT_CUP` | Unified Cup Selector (`All` / `Original Cups` / `Mod Custom Cups` via `TAB`/`Y`), live multi-word keyboard search, carousel with 4 title badges (Gold `[STOCK]`, Blue `[Custom]`, Green `[Mod]`, plus red `[PARSE ERROR]` / `[MISSING TRACKS]`), 4-line metadata strip (complete GameDir-relative path colored Gold/Blue/Green regardless of tab, `Difficulty | Cars | Tracks`, `Points:` preview, and `Player Cars:` restriction row with red missing-car badges), corrupt `.modcup` line-error display & popup guard, pre-setup missing-player-cars confirmation modal (`all_missing` / `partial_missing`), and `Up`/`Down` scrollable track preview. |
| `UI.draw_gui5_restriction_banner()` | `SELECT_CARS` (`GUI 5`/`24`) | Compact 1-line themed bottom bar over `GUI 5`/`GUI 24` showing `"This Cup has restricted car selection: <Class> (<N> cars)"` whenever the active `Player Car Class` is restricted. |
| `UI.draw_prestart_settings()` | `PRE_START_SETTINGS` | Two-column layout with sub-mode state machine (`RIGHT_MENU`, `LEFT_TRACKS`, `TRACK_ACTION_MENU`, `EDIT_MAP`, `EDIT_LAPS`, `MOVE_MAP`, `CONFIRM_RESET`, `SAVE_BLOCKED`, `START_BLOCKED`, `SAVE_CUP_FORM`, `SAVE_CONFIRM_OVERWRITE`, `SAVE_SUCCESS`): Cup Summary + `(CR)`/`(MOD)` suffix + clipped scrollable track list + 1–4 player rows with red `(INVALID CAR)` highlighting (left); 8 rules colored Gold (cup baseline) / Blue (changed over cup) / Green (external mod `.txt`) + context-aware `Player Pool`/`CPU Pool` & `Points` previews + 3-button action bar + Start button (right, locked on missing tracks or mismatched player cars); overhauled single-column 9-row `SAVE_CUP_FORM` (5-row Rules Summary with red Original-format compatibility highlights including restricted `Player Car Class`, top `Save Type` toggle focused on open and defaulting to `Mod custom cup save`, `Cup Name`/`Cup File Name` with live `.txt`/`.modcup` extension/`Cup Difficulty`, plus `Cup Unlock Conditions`, `Retry Attempts` (`Infinite` (`-1`) before `0`..`100` in `.modcup` / `0–100` default `3` in `.txt`), `Qualify Position` (`1–total_cars` with `(Any)` hint in `.modcup` / `1–3` default `3` in `.txt`), and `Cup Completion Position` (`UnlockPos`: `1–total_cars` with `(Any)` hint in `.modcup` / `1–3` in `.txt`), all enabled for both formats with auto-clamp/restore on `Save Type` toggle, `Shift ±5` stepping, and responsive 720p/1080p heights); 5-second skippable `SAVE_SUCCESS` box (`"<CUPNAME> Saved!"` + GameDir-relative path); and context-aware footer bar. |
| `UI.draw_waiting_for_confirm_prompt()` | `WAITING_FOR_CONFIRM` | Bottom framed prompt banner over RVGL's native end-of-race table. |
| `UI.draw_post_race_standings(dt)` | `POST_RACE_PRE_TALLY`, `POST_RACE_TALLYING`, `POST_RACE_FINAL` | Adaptive row sizing (`<=8`, `<=12`, `>12` racers), smooth vertical `visual_slot` lerp, clipped scrollable single-column viewport (`ml.set_clip_rect`) + scrollbar when rows exceed screen height (`>18` racers), rank-delta badges, carboxes, finish/estimated times, live `PTS` + `+PTS` tally, and phase-specific footer prompt. |
| `UI.draw_stage_transition_fade(dt)` | `STAGE_TRANSITION_FADE` | Draws Pre-Start Setup, Post-Race Standings, or the live frontend (on Resume) underneath a `2.0s` black fade with centered `NEXT TRACK` / `PREPARING FINAL PODIUM...` title (`0.5s` fade-in, `1.0s` hold, `0.5s` fade-out). |
| `UI.draw_podium_overlay(dt)` | `PODIUM_CEREMONY` | Stage-aware podium renderer: Stage 3 banner, 2D Gold/Silver/Bronze fallback cards, Stages 4–6 native `gfx/font.bmo` big red `3rd`/`2nd`/`1st` sprites + borderless larger names, Stage 8 subtle skip hint, Stages 9–10 sequential centered 2-line translucent-strip message blocks, Stage 11 full-screen scrollable single-column Final Standings (`#`, Carbox, Racer, `PTS`, `W`, `BEST`), and Stage 12 full-screen 2D-scrollable All-Cars × All-Races summary (`#`, Carbox, Racer frozen left; `#s` + track `gfx` thumbnail + truncated track name columns scrolling horizontally with `1st (+25)` green/grey/SKIP cells; `TOTAL` frozen right) over the live `PODIUM` scene. |

---

## 5. Modloader Callbacks

All 11 global callbacks registered with RVGL Lua Modloader:

| Callback | Behavior |
| :--- | :--- |
| `init()` | Seeds `math.randomseed`, verifies `CustomGuiUtility` shared functions, logs startup status. |
| `update(dt)` | Skips during real loading screens (bypassed during `MenuFlow.is_frontend_setup_state()` to stay immune to RVGL frontend transition flags); drives frontend (`Podium` / `MenuFlow` / unified `SELECT_CUP` / `PRE_START_SETTINGS`) or in-race states (`RACING` human-finish detection, `WAITING_FOR_CONFIRM` GUI 1 suppression, `STAGE_TRANSITION_FADE` timer & stage launch/quit, `POST_RACE_*` tally ticks & standings rendering). |
| `on_level_start()` | Detects return to frontend (`is_in_race() == false` and `game_mode == 10`): cancels pending transition/repair timers, clears camera pulse & GUI overrides, starts `Podium.begin()` when `RETURNING_TO_PODIUM`, or restores settings and returns to `IDLE` (preserving last checkpoint) on mid-race quit. |
| `on_race_start()` | Resets per-race tracking, re-enables HUD, re-enforces `ml.set_race_laps(App.race_laps)`, calls `RosterManager.spawn_extended_cars()`, `RosterManager.enforce_in_race()`, and `RosterManager.apply_starting_grid(extended_slots)`. |
| `on_car_lap_complete(car_id, new_lap)` | Calls `record_car_finish(car_id, "lap_cb")` when `new_lap > App.get_live_race_laps()` (reading `ml.get_race_laps()` directly so mid-race lap changes from external mods like Chaos Mode are respected). |
| `on_car_track_zone_change(car_id, old_zone, new_zone, valid_zone)` | Tracks per-car `race_last_zone` and track-wide `race_max_zone` for unfinished-CPU time estimation. |
| `on_gui_response(gui_id, response)` | Delegates directly to `MenuFlow.on_gui_response(gui_id, response)`. |
| `on_key_pressed(key, action, player_id)` | Updates `last_input_mode`, bypasses `ml.is_in_loading_screen()` during `MenuFlow.is_frontend_setup_state()`, handles `-dev` frontend mock podium preview (`F8` / `LShift+F8`), and dispatches custom screen input (`SELECT_CUP`, `PRE_START_SETTINGS`, `WAITING_FOR_CONFIRM`, `POST_RACE_*`, `PODIUM_CEREMONY` two-step skip / `Esc`/`B`/`Start` jump / Stage 11–12 scroll) with `input_unlock_time` debouncing. |
| `on_profile_change(prev, cur)` | Cancels pending transition/repair timers, calls `SettingsBackup.restore_all()`, and resets `App` / `Podium.rt` state so saves and state never leak across profiles. |
| `on_quit()` | Calls `SettingsBackup.restore_all()`. |
| `shutdown()` | Calls `SettingsBackup.restore_all()`. |

---

## 6. Key RVGL Engine Invariants & Workarounds

1. **Never strip car controllers (`ml.set_car_controller(cid, 0)`) at race finish:** Stripping controllers on any car (human or CPU) while RVGL's split-screen finish routine is active crashes the C++ engine 1–2 seconds later, and per-frame position pinning / `set_time_scale(0.1)` causes janky physics object flicker. Instead, `WAITING_FOR_CONFIRM` leaves native GUI completely untouched (both while CPUs are driving and after all racers finish), and once Cup Standings open (`POST_RACE_*` and in-race `STAGE_TRANSITION_FADE`), `SettingsBackup.set_standings_pause(true)` locks an off-screen `GUI 1` (blocking `Up`/`Down` spectate switching & `Esc`) and slows all CPU cars to a `2.5` MPH crawl via `set_car_top_speed` (avoiding AI stuck-reposition loops while keeping human cars cruising smoothly at normal speed).
2. **Freeze finish order at the crossing instant:** RVGL AI continues driving finished cars past the line, causing live `ml.get_car_ranking_position(cid)` to drift wildly. Sorting strictly by captured crossing sequence (`race_finish_seq`) before querying `ml.get_leaderboard_time(final_rank)` keeps rankings and times exact.
3. **Cancellable deferred `ml.open_gui()` transitions + targeted `GUI 20` override + `menu_stack_dirty` repair:** Calling `ml.open_gui(target)` synchronously inside `on_gui_response` overwrites RVGL's internal `Menu[target].PrevMenu`, causing `Esc` loops, and letting `GUI 20`'s borrowed `GUI 2 btn[1]` run natively while `ml.close_gui()` interrupts its fade-out can leave `ml.is_in_loading_screen()` stuck `true`. Using targeted `gui20_override`, bypassing `is_in_loading_screen()` in `MenuFlow.is_frontend_setup_state()`, sequence-guarded cancellable transitions (`15–55ms`, `0.75s` watchdog), and `20 → 19 → 18 → 2 → 0` repair eliminates loops and softlocks.
4. **`Esc` from Pre-Start Settings (SP & Split-Screen):** In both Single Player (`game_mode = 2`) and Split-Screen (`game_mode = 15`), pressing `Esc` returns directly to `GUI 5` (Car Selection) for the last player (`setup_player_idx = player_count`), allowing players to step back in exact reverse order (`P_N GUI 5 → P_N GUI 4 → ... → P1 GUI 5 → P1 GUI 4 → GUI 3 → SELECT_CUP`) without losing RVGL's split-screen `CurrentPlayer` sync or triggering `GUI 4 ↔ GUI 5` loops. Explicit per-player tracking (`App.setup_player_idx`, `App.cars_advancing_next_player`) and glide-aware `App.expecting_native_gui` guards distinguish `P2..P4 GUI 4 Esc → previous player GUI 5` from `P1 GUI 4 Esc → GUI 3`, while `App.prestart_initialized` preserves unsaved Pre-Start Championship Rules and track edits until the user returns to Cup Selection (`SELECT_CUP`) or resets to defaults.
5. **Frontend-only API calls guarded by `not ml.is_in_race()`:** Calling `ml.set_frontend_selected_carbox` or `ml.set_frontend_selected_skin` while in a race throws a Modloader error; `start_current_stage()` guards them for Stage 2+ direct transitions.
6. **Modpack Coexistence:** Borrowing `GUI 2 btn[1]` on `GUI 20` and dynamically avoiding `GUI 0 btn[0]` (+ adjacent string slot) on `GUI 2` prevents conflicts with `cargame_mode.lua`, unified `SELECT_CUP` browses cups without mutating profile unlock flags, and `GUI 5` temporary player car locks (`SettingsBackup.apply_temp_player_car_locks`) wait `50ms` after entering `GUI 5` and restore immediately upon leaving `GUI 5`/`GUI 24` so `additional_unlocks.lua` never observes a locked state during `evaluate_all_rules()` (zero rule clobbering, zero false `"New cars unlocked!"` popups) while `extended_frontend.lua` automatically skips disallowed models via `ml.is_car_model_unlocked()`.
7. **Preserving UI frame color across native camera pulses:** Opening any native RVGL GUI (`GUI 17` / `GUI 7`) randomly cycles RVGL's `GUI_Color` (`0` Blue / `1` Red / `2` Yellow). Snapshotting `ml.get_gui_color()` before pulsing and re-applying `ml.set_gui_color()` during and after the pulse keeps the custom overlay theme color rock-steady.
