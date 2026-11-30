# Instalacja

## Wymagania

- **RVGL Build `23.1030a1`** (win64).
- **[RVGL Lua Modloader](https://www.revoltworld.net/dl/rvgl-lua-modloader/)** zainstalowany w katalogu gry.
- **Obowiązkowe narzędzie (Mandatory Utility): `CustomGuiUtility`**:
  - `mods/custom_gui_utility.lua`
  - `mods/images/spruwire_white.png`

> `CustomGuiUtility` jest osobnym narzędziem współdzielonym przez inne mody Lua — nie jest kopiowane do tego repozytorium i musi być zainstalowane w folderze `mods/` gry.

## Instalacja ręczna

1. Upewnij się, że w folderze gry działają `RVGL Lua Modloader` oraz `CustomGuiUtility`.
2. Skopiuj plik `mods/splitscreen_championship.lua` do katalogu `<RVGL>/mods/`.
3. Jeśli wcześniej instalowałeś starszą wersję moda, usuń `<RVGL>/mods/main.lua`, aby uniknąć konfliktów.

## Instalacja / aktualizacja skryptem pomocniczym (PowerShell)

```powershell
.\scripts\deploy.ps1 -RvglDir "D:\Sciezka\Do\RVGL" -RemoveLegacyMain
```

Skrypt sprawdza obecność Modloadera i `CustomGuiUtility`, opcjonalnie usuwa stare `main.lua` i kopiuje `splitscreen_championship.lua`.

## Własne schematy punktacji (opcjonalne)

Możesz dodać własne schematy punktowe, tworząc plik:

```text
<RVGL>/mods/splitscreen_championship_data/point_schemes.txt
```

Format pliku (jedna linia na schemat, komentarze `#` lub `;`):

```text
# Nazwa=pkt1,pkt2,pkt3,...
Moje Punkty=12,9,7,5,4,3,2,1
Prosty Top 3=5,3,1
```

## Tryb deweloperski (`-dev`)

Uruchom `rvgl.exe -dev`. Po każdej podmianie pliku skryptu naciśnij `Ctrl + M` w grze, aby przeładować mody bez restartu RVGL. Logi diagnostyczne zapisują się w `<RVGL>/modloader.log`.
