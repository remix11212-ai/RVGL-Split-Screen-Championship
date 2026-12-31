# Installation Guide

## Prerequisites

1. **Standalone RVGL Build `23.1030a1` (win64)**
   > **Warning — Standalone RVGL Only:** This mod (and RVGL Lua Modloader) is **not compatible with RVGL Launcher** installations that split game assets across `packs/`. Modloader functions such as `ml.draw_game_sprite_text()`, `ml.draw_image()`, and `ml.read_file()` resolve paths strictly relative to `rvgl.exe`'s directory. Running under RVGL Launcher causes invisible sprite text (`gfx/font.bmp` not found), missing carboxes, and unreadable `cups/*.txt` metadata.
2. **[RVGL Lua Modloader](https://www.revoltworld.net/dl/rvgl-lua-modloader/)**
   - Installed into the standalone RVGL root directory (`SDL2.dll` proxy alongside `SDL2_real.dll`).
3. **Mandatory Utility Dependency: `CustomGuiUtility`**
   - Must be installed separately in `<RVGL>/mods/`:
     - `<RVGL>/mods/custom_gui_utility.lua`
     - `<RVGL>/mods/images/spruwire_white.png`
   - `CustomGuiUtility` is a shared utility used across RVGL Lua mods and is loaded at runtime via `--@require custom_gui_utility.lua` and `ml.get_shared_function(...)`. It is not bundled inside this repository.

---

## Manual Installation

1. Verify that **RVGL Lua Modloader** and **CustomGuiUtility** are installed and working in your standalone RVGL directory.
2. Copy `mods/splitscreen_championship.lua` into `<RVGL>/mods/`.
3. Launch RVGL. On startup, `modloader.log` should contain:
   ```text
   [splitscreen_championship] Split-Screen Championship loaded cleanly (CustomGuiUtility & gfx/font.bmp ready).
   ```

---

## PowerShell Deployment Helper

You can deploy the script and automatically verify prerequisites (`SDL2.dll`, `SDL2_real.dll`, and `CustomGuiUtility`) using `scripts/deploy.ps1`:

```powershell
.\scripts\deploy.ps1 -RvglDir "D:\Path\To\RVGL"
```

If an older conflicting `mods/main.lua` exists in the target RVGL folder, the script warns you and supports `-RemoveLegacyMain` to clean it up:

```powershell
.\scripts\deploy.ps1 -RvglDir "D:\Path\To\RVGL" -RemoveLegacyMain
```

---

## Optional: Custom Point Schemes

You can define additional custom point tables that appear alongside the built-in presets in the Pre-Start **Point System** selector.

An example file is included in this repository at `mods/splitscreen_championship_data/point_schemes.txt` (deployed automatically by `scripts/deploy.ps1` if not already present, without overwriting your customizations). Copy or edit it at:

```text
<RVGL>/mods/splitscreen_championship_data/point_schemes.txt
```

### File Format

- One scheme per line in the format `Scheme Name=p1,p2,p3,...`
- Empty lines and comments starting with `#`, `;`, or `--` are ignored.
- Any positive or negative integers separated by commas (or whitespace) are parsed into rank points (`1st`, `2nd`, `3rd`, ...). Positions beyond the list receive `0` points.

### Example

```text
# Custom point schemes (Name=1st,2nd,3rd,...)
Grand Prix 8=12,9,7,5,4,3,2,1
Podium Only=5,3,1
Endurance 16=20,17,15,13,11,10,9,8,7,6,5,4,3,2,1,0
```

---

## Optional: Custom Car Classes (Player & CPU)

You can define additional custom **Car Class** options shared by **both** the Pre-Start **Player Car Class** and **CPU Car Class** selectors (appearing at the end of each selector in file order).

An example file is included in this repository at `mods/splitscreen_championship_data/custom_car_classes.txt` (deployed automatically by `scripts/deploy.ps1` if not already present, without overwriting your edits), including `[Toyeca Cup]`, `[They're here!]` (`ufo`), `[Shopping time!]` (`trolley`), and `[Adeon vs Zipper]`. Edit it at:

```text
<RVGL>/mods/splitscreen_championship_data/custom_car_classes.txt
```

> **Legacy Filename Compatibility:** If `custom_car_classes.txt` is not present, the mod automatically falls back to reading legacy `custom_cpu_classes.txt` (logging a deprecation note in `modloader.log`).

### File Format

- INI-style sections: start each class with `[Class Name]`, followed by car folder names from `<RVGL>/cars/` and/or class preset keywords (case-insensitive), one per line or comma-separated.
- **Class Preset Keywords** (can be mixed freely with other keywords and explicit car folders; duplicates are merged automatically):
  - `Rookie`, `Amateur`, `Advanced`, `Semi-Pro`, `Pro`, `SuperPro` — expands to all `CPUSelectable` cars in that rating class (for CPU, non-stock keywords respect the Pre-Start **CPU Car Pool** toggle; for Players, non-stock keywords always allow Stock + Custom cars; `SuperPro` contains custom cars only).
  - `RookieStock`, `AmateurStock`, `AdvancedStock`, `Semi-ProStock`, `ProStock` — expands strictly to vanilla Re-Volt stock cars (`model_id <= 27`) in that rating class, for both Players and CPUs (even when **CPU Car Pool** is set to `Stock + Custom`).
- Empty lines and comments starting with `#`, `;`, or `--` (including inline comments on car lines) are ignored.
- All listed cars and keywords are validated **once at startup** against RVGL's loaded car catalog:
  - **All entries resolved:** Class appears normally at the end of the **Player Car Class** and **CPU Car Class** lists.
  - **Some entries missing (or keyword matched 0 cars):** Class appears with a red **`(MISSING CARS)`** tag next to it, missing entries are ignored during selection, and details are logged to `modloader.log`.
  - **All entries missing:** Class is omitted from the selection screen and logged to `modloader.log`.
- Explicit car folders bypass `CPUSelectable` (so special cars like `ufo` and `trolley` work cleanly for both Players and CPUs), while class preset keywords respect `CPUSelectable` (matching built-in rating classes so hidden cars never leak into standard tiers).
- For **CPU Car Class**, **CPU Car Pool** (`Stock Only` vs `Stock + Custom`) is respected for mixed classes; if all valid cars in a custom class are custom cars (e.g. `SuperPro` alone or custom-only folders), **CPU Car Pool** is automatically forced to `Stock + Custom`.
- Selecting a custom class (or any restricted **Player Car Class** other than `Any Car`) prevents saving in `Original revolt cup` (`.txt`) format (highlighted red inside the Save Cup window), while **`Mod custom cup save` (`.modcup`)** embeds the full `[CustomPlayerClass]` and/or `[CustomCpuClass]` definitions inside the cup file so the cup works identically on any PC even without a matching entry in `custom_car_classes.txt`.

### Example

```ini
[Ufo]
ufo

[Adeon vs Zipper]
adeon
tc1

[Classic Low Tiers]
RookieStock
AmateurStock

[Stock Pro + Ufo]
ProStock
ufo

[Advanced + Toyeca]
Advanced
toyeca
```

---

## Optional: Custom Podium Messages (Stage 9)

You can customize and randomize the 4 end-of-cup message categories shown during Podium Stage 9 (`FINAL_MESSAGES`) via a single language-independent file:

```text
<RVGL>/mods/splitscreen_championship_data/podium_messages.txt
```

An example file is included at `mods/splitscreen_championship_data/podium_messages.txt` (deployed automatically by `scripts/deploy.ps1` if not already present, without overwriting your edits).

### File Format

- Group messages under 4 section headers (`[winner]`, `[podium]`, `[below_podium]`, `[all_below_podium]`), with one message per line.
- Empty lines and comments starting with `#`, `;`, or `--` are ignored.
- Each completed cup randomly selects one message from each applicable section. The file is reloaded automatically whenever a podium ceremony begins (no RVGL restart needed).
- Polish UTF-8 diacritics (`ą ć ę ł ń ó ś ź ż`) are automatically converted to ASCII for RVGL's sprite font.
- If the file is missing or a section has no lines, the mod falls back to its built-in localized default (English or active external language file). The top `"Congratulations!"` header remains localized via `Locale`.

### Example

```ini
[winner]
You are the champion!
Undisputed king of the track!

[podium]
Great podium finish!
So close to the top step!

[below_podium]
Better luck next time!
Time for a rematch!

[all_below_podium]
Better luck next time, everyone!
The CPUs took over the podium!
```

---

## Custom Languages (`language_strings/`)

**English** is hardcoded inside `mods/splitscreen_championship.lua` as the default language (zero external file I/O when English is selected) and as the automatic fallback for any missing or invalid entry.

Any other RVGL language can be translated by placing a `.txt` file inside:

```text
<RVGL>/mods/splitscreen_championship_data/language_strings/
```

### Filename Convention & On-Demand Loading

- Name your file **`cc_mod_<languagename>.txt`**, where `<languagename>` matches the corresponding language file in **`<RVGL>/strings/`** (for example: `<RVGL>/strings/polish.txt` → **`cc_mod_polish.txt`**, `german.txt` → `cc_mod_german.txt`, `french.txt` → `cc_mod_french.txt`, `spanish.txt` → `cc_mod_spanish.txt`, `czech.txt` → `cc_mod_czech.txt`).
- The mod automatically reads RVGL's `<RVGL>/strings/*.txt` `\LN` headers (with a built-in fallback map for stock RVGL languages) so both official and user-added RVGL languages resolve cleanly. As a secondary fallback, filenames matching the native display name (e.g. `cc_mod_polski.txt`) are also accepted case-insensitively.
- **On-demand only:** Only the single file matching RVGL's currently selected language is loaded into memory. Switching languages in RVGL Options automatically unloads the previous language and loads the new one.
- **Bundled Polish (`cc_mod_polish.txt`):** Included in `mods/splitscreen_championship_data/language_strings/cc_mod_polish.txt` and automatically updated to the latest version by `scripts/deploy.ps1` (which also preserves any custom `cc_mod_*.txt` files you add).
- **Translator Template (`_english_template.txt`):** Copy `language_strings/_english_template.txt` (ignored by the loader) to `cc_mod_<languagename>.txt` and translate the values after `=`.

### File Format & Validation

- Plain UTF-8 text with one `key = value` pair per line (split on the first `=`).
- Empty lines and comments starting with `#`, `;`, or `--` are ignored.
- Wrap a value in double quotes (`"..."`) if you need to preserve intentional leading/trailing whitespace (e.g. `cpu_pool_preview = "Pula CPU (%d): "`).
- Keep all `%d` and `%s` format placeholders in the exact same count and order as in English. On load, every line is validated against hardcoded English — any line with a mismatched placeholder is rejected (logged with its exact line number in `modloader.log`) and falls back safely to English.
- Set `ordinal_style` to `en` (`1st`/`2nd`/`3rd`/`4th`), `dot` (`1.`/`2.`/`3.`/`4.`), or a custom `%d` format (e.g. `%do`) for All-Races Summary rank labels.
- Common European UTF-8 diacritics (Polish, German, French, Spanish, Czech, Slovak, Portuguese, Hungarian, Romanian, Lithuanian, Turkish, Swedish, etc.) are transliterated automatically when rendered with RVGL's `gfx/font.bmp` bitmap sprite font.
- Run RVGL with **`-dev`** to see detailed `[DEV]` missing-key and unknown/stale-key diagnostics in `modloader.log`.

> **Maintainer Note:** Whenever any UI text key is added, modified, or removed in `mods/splitscreen_championship.lua` (`STRINGS.English`), update `mods/splitscreen_championship_data/language_strings/cc_mod_polish.txt` and `mods/splitscreen_championship_data/language_strings/_english_template.txt` to match (`scripts/deploy.ps1` runs an automatic key & placeholder parity check on deploy).

---

## Runtime Data Files

At runtime, the mod stores its files under `<RVGL>/mods/splitscreen_championship_data/` (created automatically when saving). If the mod data directory (`DATA_DIR`) is ever renamed or moved, update `DATA_DIR`, save dialog descriptions, `scripts/deploy.ps1`, and the documentation to match:

| File / Directory | Purpose |
| :--- | :--- |
| `saves/cup_ss_<profile>.txt` | Automatic per-profile Split-Screen championship checkpoint inside `saves/` (cleared upon completion or when starting a New Cup). |
| `saves/cup_sp_<profile>.txt` | Automatic per-profile Single-Player championship checkpoint inside `saves/` (isolated from Split-Screen checkpoints; `saves/` is also the shared directory for future progress saves such as `progress_<profile>.txt`, created by `deploy.ps1` and automatically on save). |
| `mod_cups/<file>.txt` | User-saved cups exported via **`Original revolt cup`** in 100% standard RVGL `.txt` format (appears under `Original Cups` tab; copy into `<RVGL>/cups/` for vanilla RVGL). |
| `mod_cups/<file>.modcup` | User-saved cups exported via **`Mod custom cup save`** in the custom INI-based `.modcup` format (`FormatVersion = 1`) storing `GameMode = Championship` (missing `GameMode` defaults to `"Championship"` only in `FormatVersion = 1`; it will become mandatory in future `FormatVersion = 2`), all 8 rules (including `PlayerCarClass`), `Obtain`, `NumTries`, `QualifyPos`, `UnlockPos`, stages (up to 50), embedded custom points, and embedded `[CustomPlayerClass]` / `[CustomCpuClass]` definitions (appears under `Mod Custom Cups` tab; `.modcup` files placed in `<RVGL>/cups/` also load automatically). |
| `mod_cups/_DELETED_FILES.txt` | Auto-maintained list of soft-deleted cup files in `mod_cups/` (created when using `Del` in Cup Selection; cleaned up automatically by `CLEANUP_REMOVED_CUPS_WINDOWS.bat` / `CLEANUP_REMOVED_CUPS_LINUX.sh`). |
| `cup_results/<name>.csv` & `<name>_Details.txt` | Exported end-of-cup results (semicolon-delimited CSV + companion details/points `.txt`) saved by pressing `S` on Podium Stage 11 (`FINAL_STANDINGS`) or Stage 12 (`FINAL_RACE_SUMMARY`). |
| `point_schemes.txt` | Optional user-defined point systems. |
| `custom_car_classes.txt` | Optional user-defined **Player Car Class** & **CPU Car Class** car pools (`[Class Name]` sections; automatically falls back to legacy `custom_cpu_classes.txt` if absent). |
| `podium_messages.txt` | Optional language-independent randomized Stage 9 podium messages (`[winner]`, `[podium]`, `[below_podium]`, `[all_below_podium]`). |
| `language_strings/cc_mod_<languagename>.txt` | External language translations (matches `<RVGL>/strings/<languagename>.txt`; ships with `cc_mod_polish.txt`, loaded **only** when that language is selected, with automatic per-key English fallback). |
| `language_strings/_english_template.txt` | Reference template listing all English keys for community translators (ignored by the loader; updated and parity-checked by `scripts/deploy.ps1`). |

---

## Development & Hot-Reload (`-dev`)

For development and testing:

1. Launch RVGL with the `-dev` flag:
   ```powershell
   .\rvgl.exe -dev
   ```
2. After updating `<RVGL>/mods/splitscreen_championship.lua` (e.g. via `scripts/deploy.ps1`), press **`Ctrl + M`** in-game to hot-reload Lua scripts without restarting RVGL.
3. Inspect `<RVGL>/modloader.log` for diagnostic output prefixed with `[splitscreen_championship]`.
