# Usage Guide

## 1. Starting a Custom Championship (Single Player or Split-Screen)

### Single Player (`game_mode = 2`)

1. From the RVGL Main Menu, navigate to `Start Race` (`GUI 2`).
2. Select **Custom Championship** (**Wlasne Mistrzostwa** in Polish).
   - **If an unfinished Single-Player save exists for the active profile** (`mods/splitscreen_championship_data/saves/cup_sp_<profile>.txt`): RVGL displays a native confirmation prompt (`GUI 21`) with **Resume** and **New Cup** (`Esc` returns to `GUI 2`). Single-Player saves are stored separately from Split-Screen saves so they never overwrite or conflict with each other.
3. Choose a cup in the **Unified Cup Selection** screen (`Esc` with empty search returns to `GUI 2`).
4. Complete RVGL's native **Difficulty** (`GUI 3`), **Player 1 Name** (`GUI 4`), and **Player 1 Car / Skin Selection** (`GUI 5` / `24`) screens to enter the Pre-Start Championship Setup screen.

### Split-Screen (`game_mode = 15`)

1. From the RVGL Main Menu, navigate to:
   `Start Race → Multi-Player → Split-Screen → [2–4 Players]`
2. On the Split-Screen mode menu (`GUI 20`), select the native **Championship** option (localized automatically to your RVGL language, e.g. **Mistrzostwa** in Polish).
   - **If an unfinished Split-Screen save exists for the active profile** (`mods/splitscreen_championship_data/saves/cup_ss_<profile>.txt`): RVGL displays a native confirmation prompt (`GUI 21`) showing the saved cup name and stage (`Resume <Cup> (Stage X/Y)?`) with **Resume** and **New Cup** options:
     - **Resume:** Loads the saved roster, standings, settings, plays a `2.0s` transition fade (`NEXT TRACK: <Saved Stage>`), and launches the saved stage. If the currently selected Split-Screen player count does not match the saved cup's player count, an info box (`GUI 23`) instructs you to select the matching player count first.
     - **New Cup:** Clears the saved Split-Screen checkpoint and proceeds to Cup Selection.
     - **`Esc`:** Returns to the Split-Screen mode menu (`GUI 20`) without modifying the save.
3. **Unified Cup Selection (Custom Championship & Split-Screen Championship — Vanilla Single-Player `GUI 17` Untouched):**
   - Loads **both `.txt` and `.modcup` files from `<RVGL>/cups/` and `mods/splitscreen_championship_data/mod_cups/`** (saving writes both `.txt` and `.modcup` into `mod_cups/`, distinguished by extension) — ordered as **Vanilla Stock (`Bronze`–`Platinum`) → Original `.txt` in `cups/` (A–Z) → Original `.txt` in `mod_cups/` (A–Z) → Mod Custom `.modcup` across both directories (A–Z)**. Tabs and badges classify strictly by file format (**`[STOCK]`** Gold for Vanilla, **`[Custom]`** Blue for all non-stock `.txt` regardless of folder, **`[Mod]`** Green for all `.modcup` regardless of folder, plus red **`[PARSE ERROR]`** for corrupted `.modcup` files).
   - Displays a 4-line metadata strip below the selected cup:
     1. Full cup file path relative to RVGL GameDir colored by folder (**Gold** for vanilla game cups, **Blue** for `<RVGL>/cups/`, and **Green** for `mods/` cups — even when a `.modcup` is placed in `cups/`)
     2. `Difficulty | Cars | Tracks`
     3. `Points: ...` distribution preview
     4. **`Player Cars: ...`** restriction row showing `Any Car` (unrestricted) or the active required class name (highlighted in gold, with a red **`(MISSING CARS)`** or **`(NO CARS INSTALLED)`** warning badge if any required cars are missing locally)
   - Smoothly glides the 3D frontend camera to the Cup view (stock & custom frontends) while preserving the active UI frame color and your Single-Player Championship selection.
   - **Controls:**
     - `Left` / `Right` (`D-Pad Left/Right`): Switch cups (scrolls only matching cups when a filter is active).
     - `Up` / `Down` (`D-Pad Up/Down`): Scroll the cup's track preview list (with oriented `gfx` thumbnails, `[M]`/`[R]`/`[MR]` tags, and colored lap counts). Missing tracks appear in their exact stage slot with their raw cup-file name followed by prominent red **`(MISSING)`** (and a red `[MISSING TRACKS]` header badge); incomplete cups can still be selected and loaded into Pre-Start so you can replace or remove the missing tracks. Corrupted `.modcup` files remain visible and display `"Cannot parse Cup file, error in line X"` when highlighted or selected.
     - **Live Keyboard Word Filter:** Start typing directly to match all space-separated words anywhere in Cup Name (`Backspace` deletes). If 0 cups match, the filter text turns grey, `"No matching cups"` is shown, and `wavs/boxslide.wav` plays on each unmatched letter or `Left`/`Right` press.
     - `TAB` / Gamepad `Y`: Cycle quick source filter (`All` → `Original Cups` → `Mod Custom Cups`).
     - `Delete` (Keyboard only): Soft-delete the highlighted cup if it resides in `mods/splitscreen_championship_data/mod_cups/` (including corrupted `[PARSE ERROR]` `.modcup` files) after a Yes/No confirmation modal — overwriting the file with `; DELETED - safe to remove manually` and updating `mod_cups/_DELETED_FILES.txt` (sorted to the top of `mod_cups/` in Explorer, auto-pruned whenever files are removed or overwritten) so it disappears from the selector immediately while remaining easy to clean up manually. Pressing `Delete` on Vanilla stock cups or files in `<RVGL>/cups/` displays an informational notice explaining why they cannot be deleted from Lua.
     - `Enter` / `A`: Confirm the highlighted cup into Difficulty (`GUI 3`) (corrupted `.modcup` files display an error popup; cups with missing required player cars display a pre-setup confirmation modal before `GUI 3`; cups with missing tracks load into Pre-Start with `START CHAMPIONSHIP` and `Save Cup settings to the file` locked until resolved).
     - `Esc` / `B`: First press clears any active search filter; second press (when empty) returns to `GUI 2` (Single Player) or `GUI 20` (Split-Screen).
   - Saved `.txt` and `.modcup` files in `mods/splitscreen_championship_data/mod_cups/` (as well as `.modcup` / runtime-added `.txt` files in `<RVGL>/cups/`) load immediately with zero RVGL restart (and `.txt` files from `mod_cups/` can be copied directly into `<RVGL>/cups/` for vanilla RVGL).
4. **Native RVGL Setup:** Proceed through RVGL's built-in **Difficulty** (`GUI 3`), **Player Names** (`GUI 4`), and **Car / Skin Selection** (`GUI 5` / `24`) screens for each of the 2–4 local players (restricted automatically when the cup defines a **Player Car Class** — see Section 2 below).

---

## 2. Player Car Restriction

Cups saved in **`.modcup`** format can enforce a per-cup **Player Car Class**, limiting which cars human players (Single Player and all 2–4 Split-Screen players) may drive to play that cup unmodified.

### Supported Restriction Modes

- **`Any Car`** *(default)* — Unrestricted. `GUI 5` car unlocks are never touched, so you browse your normal profile-unlocked roster and any car is valid.
- **`Cup Classes`** *(shown when the cup defines `CLASSES`)* — Restricts players to the rating tier(s) with weight `> 0` in that cup's `CLASSES` array (e.g., Bronze → Rookie, Gold → Advanced + Semi-Pro, Platinum → Pro).
- **Forced Ratings:** `Rookie`, `Amateur`, `Advanced`, `Semi-Pro`, `Pro`, conditional **`Super Pro`** (when installed), and conditional **`Clockwork Carnage`** (`Rating -221` + `wincar`–`wincar4`).
  - Rating-based modes (`Cup Classes`, `Rookie`–`Super Pro`, and class preset keywords) match RVGL's `CPUSelectable == true` rating pools so hidden/secret cars (`ufo`, `trolley`) do not leak into standard tiers. Players always have access to both Stock and Custom cars matching the rating (`CPU Car Pool` affects CPUs only, while `*Stock` keywords in `custom_car_classes.txt` still restrict strictly to stock cars).
- **Custom Car Classes (`custom_car_classes.txt` & embedded `[CustomPlayerClass]`):** Any `[Class Name]` section from `mods/splitscreen_championship_data/custom_car_classes.txt` (falling back to legacy `custom_cpu_classes.txt` if absent) or embedded inside a `.modcup` file. Explicit car folders bypass `CPUSelectable`, so special cars like `ufo` or `trolley` work cleanly when explicitly listed.

### Restricted Car Selection (`GUI 5`) & Random Cars

- **Filtered `GUI 5` Browsing:** When entering `GUI 5` for a restricted cup, the cursor automatically snaps to the first allowed car, and Left/Right browsing and car search skip all disallowed vehicles. A compact bottom banner displays `"This Cup has restricted car selection: <Class> (<N> cars)"`.
- **Temporary Profile Unlock Safety:** Installed cars required by the active cup (e.g., `Toyeca` or `UFO` on a fresh profile) are temporarily unlocked while inside `GUI 5` so every cup-allowed vehicle is selectable without softlocks, and your exact original profile unlock flags are restored immediately upon leaving `GUI 5`/`GUI 24` (preventing conflicts or false unlock popups in mods like `AdditionalUnlocks` and keeping all other RVGL modes unaffected).
- **Limited-Pool Random Cars:** If RVGL's **Random Cars** setting is enabled, setup skips `GUI 5` (`GUI 4 → Pre-Start`) and automatically randomizes each human player's car strictly from the cup's allowed pool (preferring unique models across Split-Screen players when pool size permits), then locks those cars across every stage.
- **Overriding a Restriction (`(CR)` Flow):** To play a restricted cup with a different car, complete initial setup into Pre-Start, change **Player Car Class** (e.g. to `Any Car`, adding `(CR)` to the cup), and press `Esc` back to `GUI 5` — your modified `Player Car Class` stays active so `GUI 5` immediately reflects the new range.

### Split-Screen Enforcement & Missing Required Cars

- **Split-Screen & Pre-Start Validation:** All human players (1–4) must have cars matching the active **Player Car Class**. Any player with a mismatched car is highlighted in red with **`(INVALID CAR)`** in the Left Panel and locks **START CHAMPIONSHIP**; pressing `Enter` / `A` opens a modal listing every player with an unmatched car alongside the allowed class/model range.
- **Corner Case — Zero Required Cars Installed:** The cup remains visible and selectable in Cup Selection (marked with red `(NO CARS INSTALLED)`). Selecting it displays a confirmation modal (`"None of the required cars exist in the game. This Cup can still be played as an unofficial Cup. Missing cars: ..."`). Proceeding switches **Player Car Class** to `Any Car` and forces the **`(CR)`** label.
- **Corner Case — Some Required Cars Missing:** Selecting the cup displays a warning modal (`"Some cars are missing, so the cup experience might not be as originally planned. Missing cars: ..."`). Proceeding keeps the custom class active for the remaining installed cars, forces the **`(CR)`** label, and shows the red **`(MISSING CARS)`** tag on Pre-Start.

---

## 3. Pre-Start Championship Setup Screen

Once the last player confirms their car, the **Championship Setup** screen opens automatically (intercepting RVGL's track selection screen).

- **Left Panel — Cup Summary & Interactive Track List:**
  - Displays the cup name with dynamic status suffixes (carried into Post-Race Standings, Save/Resume, and the Final Podium):
    - **`(CR)`** when any of the 8 Championship Rules differs from the cup's saved baseline (or when required player cars are missing locally).
    - **`(MOD)`** when any track in the cup was added, removed, reordered, swapped, or had its laps or Mirrored/Reversed flags edited (overrides `(CR)`).
  - Shows `<N> Tracks` (plus a red `(<M> missing)` count and bottom warning note whenever missing tracks are present) above a clipped, scrollable track list where each row displays its order number, small `gfx` preview thumbnail (reflecting `Mirrored` / `Reversed` / `MR` orientation via UV flip or corner badge fallback; missing tracks show a red `?` placeholder box and red `(MISSING)` tag), track name with colored `[M]` / `[R]` / `[MR]` suffix, a compact muted-grey `Difficulty | Length` subtitle (e.g. `Easy | 333m`, also shown in the Cup Selection preview rows and below the preview/name in Add/Change Map), and effective lap count in brackets.
  - Bottom-aligned `PLAYER` / `PLAYERS` summary dynamically sized for 1–4 players so fewer players leave more vertical room for tracks (highlighting any player whose car violates **Player Car Class** with a red row tint and `(INVALID CAR)` tag).
  - Stages marked `mirrored` or `reversed` show a compact bottom note explaining that they currently race in Normal direction (while preserving their flags for future cup export/support).
- **Right Panel — Championship Rules & Action Bar** (loaded directly from the selected cup file — `.txt` defaults or full `.modcup` configuration; every option matching the cup's saved baseline renders in **Gold**, options changed over the cup render in **Blue**, and custom `point_schemes.txt` / `custom_car_classes.txt` selections render in **Green**):
  - **Number of cars:** `2–30` total cars (`1–29` CPU in Single Player, or `0` up to `30 - player_count` CPU in Split-Screen). Displays `<Total> (<CPU> CPU)` (e.g. `10 (8 CPU)` in 2-player mode) or `<Total> (<CPU> CPU, Cup Default)` when matching the cup's default count.
  - **Laps:** `Cup Default (Per Stage)` or a fixed override (`Forced 1` to `Forced 255`, configurable via `MAX_LAPS_OVERRIDE` at the top of `splitscreen_championship.lua`).
  - **Point System:**
    - `Cup Default` (from `cups/<folder>.txt`, defaulting to `10, 6, 4, 3, 2, 1`)
    - `Classic Re-Volt` (`10, 6, 4, 3, 2, 1`)
    - `Extended 12-Car` (`15, 12, 10, 8, 6, 5, 4, 3, 2, 1`)
    - `Extended 20-Car` (`25, 22, 20, 18, 16, 15, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1`)
    - `Full Grid 30` (`30, 29, 28, ..., 3, 2, 1`)
    - Any custom schemes defined in `mods/splitscreen_championship_data/point_schemes.txt` (includes `F1-Style`, `Grand Prix 8`, `Podium Only`, `Mario Kart 12`, `MotoGP 15` by default)
    - A live **Points** preview strip below the list displays the active point distribution.
  - **Pickups:** `ON` or `OFF`.
  - **Player Car Class:** `Any Car` (default), conditional `Cup Classes`, `Rookie`–`Pro`, conditional `Super Pro`, conditional `Clockwork Carnage`, shared custom classes from `custom_car_classes.txt`, and embedded `[CustomPlayerClass]` definitions in `.modcup` (see Section 2). Highlighting this row switches the live pool preview strip above `Points:` to **`Player Pool (N): ...`**.
  - **CPU Car Class:**
    - `Cup Classes` — distributes CPU ratings proportionally to the cup's `CLASSES` definition (with vanilla Bronze/Silver/Gold/Platinum fallbacks).
    - `Match Players Cars` — assigns CPU car ratings matching the human players' selected cars.
    - `Match Players Class` — mirrors the exact active **Player Car Class** restriction (behaving like `Any Rating (Wildcard)` when Player Car Class is `Any Car`, respecting `CPU Car Pool` and automatically forcing `Stock + Custom` for `Super Pro` or all-custom classes).
    - `Any Rating (Wildcard)` — picks from any CPU-selectable rating.
    - **Forced Ratings:** `Rookie`, `Amateur`, `Advanced`, `Semi-Pro`, `Pro`.
    - **`Super Pro`** *(conditional)* — shown only when `CPU Car Pool` is `Stock + Custom` and at least one CPU-selectable `Super Pro` car is installed. Switching back to `Stock Only` automatically clamps `Super Pro` down to `Pro`.
    - **`Clockwork Carnage`** *(conditional)* — shown only when at least one installed car has `Rating -221`. Uses the 4 stock `wincar`–`wincar4` models under `Stock Only`, and all `Rating -221` cars plus `wincar`–`wincar4` under `Stock + Custom` (bypassing `CPUSelectable`).
    - **Custom Car Classes (`mods/splitscreen_championship_data/custom_car_classes.txt`):** Any valid `[Class Name]` sections defined in `custom_car_classes.txt` (automatically falling back to legacy `custom_cpu_classes.txt` if absent; ships with `[Toyeca Cup]`, `[Rotary]`, `[They're here!]`, `[Shopping time!]`, `[Adeon vs Zipper]`, `[Mixed Low Tiers]`, and `[Top Speed Tiers]` examples) appear at the end of both **Player Car Class** and **CPU Car Class** selectors in file order. Entries can be car folders from `<RVGL>/cars/` (bypassing `CPUSelectable`) and/or class preset keywords (`Rookie`, `Amateur`, `Advanced`, `Semi-Pro`, `Pro`, `SuperPro`, plus vanilla-only `RookieStock`–`ProStock`, which respect `CPUSelectable`). All entries are validated once at startup: classes with all entries resolved appear normally; classes with some missing entries display a red **`(MISSING CARS)`** tag (ignoring missing entries and logging details to `modloader.log`); classes with 0 resolved cars are hidden. For CPUs, mixed pools respect `CPU Car Pool` (`*Stock` keywords stay vanilla-only even under `Stock + Custom`), while all-custom pools automatically force `CPU Car Pool` to `Stock + Custom (Forced)`.
    - A context-aware live **`CPU Pool (N): ...`** / **`Player Pool (N): ...`** preview strip directly above the `Points:` line shows the active eligible car count and scope (`Player Pool` when **Player Car Class** is highlighted, `CPU Pool` on all other rows; toggleable via `UI.PRESTART_BTN_CFG.show_cpu_pool_preview`).
  - **CPU Car Pool:** `Stock Only` (model IDs `0–27`) or `Stock + Custom` (defaults to RVGL's Championship Custom Cars setting; locked to `Stock + Custom (Forced)` whenever an all-custom class is selected in `CPU Car Class`).
  - **CPU Custom Skins:** `Stock Only` (forces every CPU to default skin `0`) or `Use Custom Skins` *(default)* — randomizes each CPU car across all available skins (`0` + installed alternate skins, preferring unused skins when a model repeats) and keeps that exact skin across every stage, restart, Save/Resume, and the Final Podium (automatically falling back to default skin `0` if a saved skin is later removed).
  - **Action Buttons Row (just above START CHAMPIONSHIP — border-only when unselected, filled when selected):**
    - **Edit Cup Tracks:** Auto-focused on entry whenever the loaded cup contains missing tracks. Moves control to the Left Panel track list and appends **`+ Add new track / Randomize all tracks`** at the bottom (up to `50` tracks per cup). Pressing `Enter` / `A` on an existing track opens its 5-option menu:
      - **Change map:** Browse all installed Normal & Sprint race tracks (`Left`/`Right` with classic Re-Volt `tvstatic.wav` audio; keyboard `LShift + Left/Right` jumps `±10`), randomize the track from the currently matched list (`TAB` or Gamepad `Y` anytime, plus `Space` when the search filter is empty — keeps current `Mirrored`/`Reversed` state, clearing `Reversed` if `N/A`), filter tracks live by typing multi-word queries matching track display names (same rules as the Cup Selector: `Backspace` deletes, greyed filter + `wavs/boxslide.wav` on 0 matches, first `Esc` clears filter, second `Esc` returns to options), toggle `Mirrored` (`Up`) and `Reversed` (`Down` — automatically disabled as `N/A` on tracks lacking RVGL `reversed/` files), `Enter` accepts.
      - **Change laps:** Adjust per-stage laps (`Left`/`Right` `±1`, `Shift + Left`/`Right` or Gamepad `RT + D-Pad` `±5`, up to `255` laps; locked whenever global `Laps` is set to `Forced`).
      - **Move map:** Swap track position live in the list with `Up`/`Down` (`Enter` accepts, `Esc` reverts to original position).
      - **Duplicate map:** Inserts a copy of the track (with its exact laps and `Mirrored`/`Reversed` options) directly below it and focuses the new duplicate (locked on `(MISSING)` tracks or when the `50`-track limit is reached).
      - **Remove map:** Removes the track from the cup (locked when only 1 track remains).
      - Selecting **`+ Add new track / Randomize all tracks`** with `Enter` / `A` enters **Change map** directly (defaulting to `3` laps for Normal tracks and `1` lap for Sprint tracks). Pressing **`TAB`** / Gamepad **`Y`** while this bottom row is highlighted randomizes all tracks in the cup (preferring unique tracks across stages, randomly toggling `Mirrored` and valid `Reversed` flags, and preserving each stage's lap count except forcing Sprint tracks to `1` lap). Press `Esc` / `B` in the track list to return to the Right Panel.
    - **Save Cup settings to the file:** Opens the reworked **SAVE CUP TO FILE** window supporting both custom `.modcup` and original RVGL `.txt` saves:
      - Only locks on Pre-Start if any track is missing, 0 tracks exist, or the cup is unmodified (no `(CR)` or `(MOD)` suffix). All Original-format limits are checked live inside the Save window.
      - Displays a **Championship Rules Summary** at the top (highlighting any rule incompatible with vanilla RVGL in **red** when **`Original revolt cup`** is selected: `> 16` tracks, total cars outside `4–16`, unsupported CPU Car Classes like `Clockwork Carnage` / custom classes, or any restricted **Player Car Class** other than `Any Car`, and greying out `Pickups`, `CPU Car Pool`, `CPU Custom Skins`, and unrestricted `Any Car` Player Car Class to show they are not saved in Original `.txt` format), followed by the **`Save Type`** toggle (focused first on open, defaulting to **`Mod custom cup save`**), cup metadata (`Cup Name`, live-synced lowercase `Cup File Name` with `.txt`/`.modcup` suffix, `Cup Difficulty`), and 4 progression/qualification options available for **both** save formats (pre-filling values explicitly defined in the loaded `.txt`/`.modcup` file, or falling back to `.modcup` defaults when unspecified): `Cup Unlock Conditions` (`Obtain`), `Retry Attempts` (`NumTries`: `Infinite` (`-1`) before `0` up to `100` in `.modcup`, defaulting to `Infinite`; `0–100` defaulting to `3` in `.txt`), `Qualify Position` (`QualifyPos`: `1–total_cars` up to `30` with `(Any)` hint and defaulting to `MAX total cars` in `.modcup`; `1–3` mandatory max, default `3` in `.txt`), and `Cup Completion Position` (`UnlockPos`: `1–total_cars` with `(Any)` hint and defaulting to `MAX total cars` in `.modcup`; `1–3` podium places in `.txt`). In `.modcup` mode, `Cup Unlock Conditions`, `Retry Attempts`, and `Qualify Position` render with muted grey text (and note `"Not used in this mod version."` in their description) while remaining selectable, adjustable, and saved for future use. Toggling **Save Type** auto-clamps to `.txt` limits and restores uncapped `.modcup` values when switching back; hold `Shift` for `±5` stepping on numeric fields:
        - **`Mod custom cup save` (`.modcup`):** Writes a human-editable, error-resistant INI file (`FormatVersion = 1`) into `mods/splitscreen_championship_data/mod_cups/<file>.modcup` containing `GameMode = Championship` & `Obtain` (under `[Cup]`), all 8 rules including `PlayerCarClass` (baking Forced Laps into each stage and writing `Classes` whenever `CpuCarClass` or `PlayerCarClass` is `CUP_CLASSES`), `NumTries` (`-1` for Infinite or `0–100`) / `QualifyPos` / `UnlockPos` (under `[Rules]`), up to 50 tracks (with spaces allowed in all names), 2–30 cars, and self-contained embedded `[CustomPoints]`, `[CustomPlayerClass]` (preserving raw entries for portability even when some cars are missing locally), & `[CustomCpuClass]` sections so the cup works identically on any PC (missing `GameMode` defaults to `"Championship"` in `FormatVersion = 1`, while unrecognized `GameMode` values are silently ignored; starting with future `FormatVersion = 2`, `GameMode` will be mandatory).
        - **`Original revolt cup` (`.txt`):** Writes a 100% vanilla-compatible RVGL `.txt` file into `mods/splitscreen_championship_data/mod_cups/<file>.txt` (enforcing `1–16` tracks, `4–16` cars, `NumTries` `0–100`, `QualifyPos` `1–3`, `UnlockPos` `1–3`, `Player Car Class = Any Car`, and exportable CPU classes; copying into `<RVGL>/cups/` works identically in vanilla RVGL).
      - Includes vanilla cup name/filename protection, duplicate/overwrite prompts, and a 5-second skippable confirmation box (`"<CUPNAME> Saved!"` + GameDir-relative file path).
    - **Reset to Cup defaults:** Opens a Yes/No confirmation modal (`"Do you want to reset all Cup modifications to default?"`). Confirming **Yes** restores all original tracks and resets all 8 Championship Rules back to the active cup's saved baseline (`.txt` defaults or `.modcup` saved values).
  - **START CHAMPIONSHIP:** Greyed out and blocked whenever any track is missing, 0 tracks exist, or **any human player's selected car violates the active `Player Car Class`** — pressing `Enter` / `A` while blocked plays a cancel sound and opens a blocking-reason modal listing unresolved missing tracks and/or offending players with the allowed car range. Once valid, locks in the roster and effective cup title (including `(CR)` / `(MOD)` if modified), plays a `2.0s` transition fade (`NEXT TRACK: <Stage 1>`), and launches Stage 1. When highlighted and the track list overflows the visible panel, `Left` / `Right` scrolls the track list up and down.

### Pre-Start Controls

On-screen control hints switch automatically between keyboard prompts (`UP/DOWN`, `ENTER`, `ESC`) and gamepad prompts (`D-PAD`, `A`, `B / START`) based on the last input device pressed, and adapt to the active Pre-Start sub-mode.

| Input (Keyboard / Gamepad / Digital Car Action) | Action |
| :--- | :--- |
| `Up` / `Down`, `D-Pad Up` / `Down`, or digital `ACCELERATE` / `REVERSE` | Move selection cursor (or toggle Mirror/Reverse in `Change map`, reorder in `Move map`) |
| `Left` / `Right`, `D-Pad Left` / `Right`, or digital `LEFT` / `RIGHT` | Change selected option (hold `Shift` or Gamepad `RT` on **Number of cars**, **Laps**, or **Change laps** for `±5`), move across the 3 action buttons, scroll tracks when on **START CHAMPIONSHIP**, or browse maps (`LShift ±10` on keyboard) |
| `Enter`, `A`, or digital `FIRE` | Advance cursor, activate highlighted action button, confirm track/modal edits, or launch when **START CHAMPIONSHIP** is highlighted |
| `Esc`, `B`, `Back`, `Start`, or digital `PAUSE` | Step back out of modals/track editor to Rules, or return from Rules in exact reverse setup order (**Car Selection `GUI 5` → Name `GUI 4`** for each player back to **Difficulty `GUI 3` → Cup Selection**), keeping unsaved Pre-Start edits intact until returning to Cup Selection |

> **Controller Note:** Works with any SDL2 `GameController` (Xbox, PlayStation, Switch Pro, XInput pads, or controllers mapped in RVGL's `gamecontrollerdb.txt`). Analog axes (triggers and analog sticks) are not exposed to Lua by RVGL Lua Modloader, so use the **D-Pad** (or digital button bindings) to navigate custom menus.

---

## 4. Racing, Starting Grid & Pause Menu

- **Persistent Roster:** CPU opponents are selected once when the championship begins and keep their exact car models and display names across all stages and restarts (including dynamically spawned cars `17–30`).
- **Extended Starting Grid (`17–30` Cars):** Races with `17–30` total cars launch with 16 native cars and dynamically spawn the remaining `1–14` CPUs onto a track-aligned, slope-aware adaptive grid (**4 columns** for `17–24` cars, **5 columns** for `25–30` cars) anchored at the track's native pole line. On Stage 1, human players start at the back of the full `17–30` car grid.
- **Reverse Championship Grid (Stage 2+):** From the second stage onward, starting grid slots are reversed relative to the current championship standings — the championship leader starts at the very back, and last place starts on pole (for both native `<= 16` and extended `17–30` car grids).
- **Pause Menu (`GUI 1`):**
  - **Restart:** Unlimited restarts. Reloads the current stage with the exact same roster, lap count, and reverse grid without awarding points for the aborted attempt.
  - **Skip Track** *(replaces `Next Track`)*: Opens a native confirmation dialog (`GUI 21`). Choosing **Yes** awards `+0` points to every racer (humans and CPUs) and opens the Cup Standings screen marked `TRACK SKIPPED (+0 PTS TO ALL)`. Choosing **No** or pressing `Esc` re-opens the Pause Menu so the race stays paused.
  - **Quit to Main Menu:** Exits cleanly to the frontend **without** scoring the unfinished race and preserves your last saved checkpoint so you can resume the stage later.

---

## 5. Finish Line, Animated Standings & Tie-Breakers

1. **Native Race Results Hold:** Once all human players cross the finish line, RVGL's native end-of-race table remains visible while a bottom banner prompts you to continue (automatically showing `ENTER` or `A` based on the last input device used):
   - If some CPUs are still racing: `Press ENTER to finish CPUs & view Cup Standings` (or `Press A ...` on gamepad)
   - Once all cars have finished: `All racers finished! Press ENTER for Cup Standings` (or `Press A ...` on gamepad)
2. **Locking Results (`Enter` / `A` / `FIRE`, after a `0.60s` debounce):**
   - Finished cars keep their exact crossing order and official RVGL leaderboard times.
   - Any unfinished CPUs are ranked behind finished cars by live race position / track progress, with monotonic estimated finish times prefixed by `~` (e.g. `~02:41.350`).
3. **3-Phase Cup Standings Screen:**
   - **Phase 1 — Pre-Tally:** Displays previous championship standings, this race's finish rank (`#1`, `#2`, ...), finish time, previous points, and pending points (`+PTS`). Press `Enter` / `A` / `FIRE` to start awarding points.
   - **Phase 2 — Live Tallying:** Transfers `+1` point per tick (`0.30s`) from `+PTS` into `PTS` with live rank-delta indicators (`+N` / `-N`) and smooth vertical row reordering as racers overtake each other in the standings. Press `Enter` / `A` / `FIRE` at any time to skip straight to the final totals.
   - **Phase 3 — Final Standings:** Saves championship progress (or clears the save after the final stage). Press `Enter` / `A` / `FIRE` to trigger a `2.0s` fade into the next stage — or into the Final Podium after the last stage.
   - **Scrolling (`19–30` Cars):** Use `Up` / `Down` (`D-Pad Up` / `Down` or digital `ACCELERATE` / `REVERSE`) to scroll row-by-row and `Left` / `Right` (`D-Pad Left` / `Right` or digital `LEFT` / `RIGHT`) to jump 6 rows at a time in any standings phase.

### Tie-Breaker Order

When two racers have the same total points, standings are broken in the following order:

1. **Total Points** (highest first)
2. **Race Wins** (`1st` place finishes, highest first)
3. **Best Single-Race Finish** (lowest rank number first)
4. **Most Recent Race Finish** (lowest rank number first)
5. **Roster Slot** (deterministic fallback)

---

## 6. Final Podium Ceremony

> For full technical details, `PODIUM_CONFIG` tuning knobs, and `-dev` preview hotkeys (`F8` / `LShift + F8`), see [PODIUM_SCENE.md](PODIUM_SCENE.md).

After the final stage's standings screen:

- RVGL returns to the active frontend (`levels/<frontend>`) and runs a **13-stage cinematic podium ceremony**:
  1. **Intro Glide & Cup Banner:** Smoothly glides from the Main Menu camera to `PODIUMSTART` and announces `"<Cup Name> Cup finished!"` (`4s`).
  2. **Sequential 3rd → 2nd → 1st Reveals:** Smoothly glides to `PODIUMVIEW3` → `PODIUMVIEW2` → `PODIUMVIEW1` (skipping 3rd place automatically if there are only 2 total racers). Each reveal displays RVGL's native big red `3rd` / `2nd` / `1st` graphic from `gfx/font.bmo` with the racer's borderless name below, drops their car naturally onto the podium step with celebratory sparks & fireworks (plus fanfare for 1st place), and lowers the 3D Cup trophy next to the champion.
  3. **Full Podium Showcase & Final Messages:** Pulls back to the wide `PODIUM` view (`30s` clean showcase with a subtle skip hint), then displays sequential centered victory / podium / encouragement messages tailored to the human players (including separate steps for 2nd/3rd-place podium finishers and 4th+ players, or a `"Better luck next time!"` screen if a CPU won). All 4 message categories can be customized with multiple lines in `mods/splitscreen_championship_data/podium_messages.txt` (`[winner]`, `[podium]`, `[below_podium]`, `[all_below_podium]`), with one line picked at random each cup.
  4. **Stage 11 — Full-Screen Final Standings:** Displays the complete single-column championship table (Rank, Carbox, Racer, Points, Wins, Best Finish — scrollable via `Up`/`Down` or `Left`/`Right` for `17–30` racers) over the live 3D podium background.
  5. **Stage 12 — Full-Screen All-Races Summary (2D-Scrollable):** Pressing `Enter` / `FIRE` on Stage 11 opens the detailed All-Cars × All-Races breakdown table with frozen left (`#`, Carbox, Racer) and right (`TOTAL` points) columns, per-track column headers showing `#1`..`#M`, track `gfx` thumbnail, and short track name, and cells displaying exact place + points (e.g. `1st (+25)` in green for scoring finishes, muted grey `(+0)` for zero points, and `SKIP` for skipped tracks). Scroll cars vertically (`Up`/`Down`) and tracks horizontally (`Left`/`Right`) when a cup exceeds screen size (`LShift` scrolls faster).
  6. **Smooth Return to Main Menu:** Glides the camera smoothly back to the Main Menu (`GUI 0`) and restores all frontend cars, objects, and settings cleanly.
- **Custom Frontends:** Any non-stock frontend automatically uses **2D Gold / Silver / Bronze podium cards** followed by the final messages, Final Standings, and All-Races Summary (leaving the custom frontend's camera and scene untouched).
- **Podium Controls:**
  - **`Enter` / `A` / `FIRE`:** Two-step smart skip — on multi-step stages (reveals & messages), the first press completes the current stage immediately and the second press advances; advances Stage 11 → Stage 12 → Main Menu.
  - **`Esc` / `B` / `Back` / `Start` / `PAUSE`:** Jumps directly from any cinematic stage (Stages 1–10) straight to Stage 11 (Final Standings) with all podium cars and trophy placed in the background, and exits straight to Main Menu from either Stage 11 or Stage 12.
  - **`UP` / `DOWN` / `LEFT` / `RIGHT` (or `D-Pad`):** Scrolls rows on Stage 11 when there are more than 18 racers, and performs full 2D scrolling (`Up`/`Down` = cars, `Left`/`Right` = tracks) on Stage 12.
  - **`S` (Keyboard, Stages 11 & 12):** Opens the **Save Cup Results to CSV** modal with an editable filename (pre-filled with an auto-numbered default such as `001_Platinum`, or a `YYYY-MM-DD_HH-MM-SS_` prefix if `os.date` is ever exposed). Pressing `Enter` saves two files into `mods/splitscreen_championship_data/cup_results/` and displays a 5-second skippable green-bordered confirmation box with their RVGL-relative paths:
    - `<name>.csv` — semicolon-delimited (`;`) table matching Stage 12 (`Racer;<Track 1 [M/R/MR]>;...;Total`), formatting human players as `PlayerName (Car Name)`, CPU racers as plain names, per-track points only (`0` for skipped tracks), and final total points.
    - `<name>_Details.txt` — companion metadata file listing `Points: ...`, `Cup`, `Game Mode`, `Point System`, `Mode`, and `Difficulty`, followed by a `Cup Configuration:` report covering `Tracks` and all 8 Pre-Start rules (`Number of cars`, `Laps`, `Point System`, `Pickups`, `Player Car Class`, `CPU Car Class`, `CPU Car Pool`, and `CPU Custom Skins`). Pressing `S` again during the same podium re-displays the saved paths without creating duplicate files.
