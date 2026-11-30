# RVGL Split-Screen Championship

Modyfikacja Lua dla **RVGL 23.1030a1 (win64)**, która dodaje pełny tryb wieloetapowych mistrzostw (Cup) dla lokalnego trybu **Split-Screen (2–4 graczy)** jako serię wyścigów Single Race z pełną integracją z natywnym interfejsem RVGL.

## Funkcje

- **Natywna integracja z menu RVGL:** Opcja **Championship / Mistrzostwa** dodawana bezpośrednio do ekranu wyboru trybu Split-Screen (`GUI 20`), bez konfliktów z innymi modami (np. `CargameMode`).
- **Puchary Vanilla oraz Custom Cups (`cups/`):** Korzysta z oryginalnego ekranu wyboru pucharu (`GUI 17`), tymczasowo odblokowując dostępne kompletne puchary i blokując puchary z brakującymi torami.
- **Natywny wybór trudności, nazw i pojazdów:** Pełny przepływ RVGL dla 2–4 graczy (włącznie ze skinami).
- **Ekran zasad przed startem (Pre-Start Settings):** Wypełniany domyślnymi danymi z pucharu (`NumCars`, `Points`, `Classes`, `Pickups`) z możliwością nadpisania liczby CPU, okrążeń, systemu punktacji (w tym własnych schematów z `mods/splitscreen_championship_data/point_schemes.txt`), broni, klasy aut CPU oraz puli `Stock Only` / `Stock + Custom`.
- **Stała lista rywali i odwrócona kolejność startowa:** Pojazdy CPU są losowane raz na cały puchar i zachowywane pomiędzy wyścigami (oraz przy restarcie); od 2. wyścigu kolejność na polach startowych jest odwrócona względem klasyfikacji generalnej.
- **Płynny ekran po wyścigu i animowane naliczanie punktów:** Natywne wyniki wyścigu z możliwością zakończenia nieukończonych CPU przyciskiem `Enter` / `FIRE` (z estymacją czasu), a następnie ekran klasyfikacji generalnej w stylu `CustomGuiUtility` z animowanym dodawaniem punktów i zmianą pozycji na żywo.
- **Zmodyfikowane menu pauzy:** Nielimitowany `Restart` oraz zamiana `Next Track` na `Skip Track` / `Pomiń tor` z potwierdzeniem (+0 pkt dla wszystkich).
- **Ceremonia podium:** Podium 3D na domyślnym frontendzie (`levels/frontend`) z użyciem 3 wincarów i kamerą + automatyczny tryb 2D (`CustomGuiUtility`) na niestandardowych frontendach oraz pełna tabela końcowa.
- **Zapis i wznawianie per profil:** Automatyczny zapis postępu w `mods/splitscreen_championship_data/save_state_<profil>.txt` z weryfikacją liczby graczy przy wznawianiu.

## Wymagania i potrzebne narzędzia (Needed Utilities)

1. **RVGL Build `23.1030a1` (win64)**
2. **[RVGL Lua Modloader](https://www.revoltworld.net/dl/rvgl-lua-modloader/)** (zainstalowany przed modem)
3. **Obowiązkowe narzędzie (Mandatory Utility): `CustomGuiUtility`**
   - Musi być zainstalowane osobno jako mod Lua w katalogu `mods/` RVGL (`mods/custom_gui_utility.lua` oraz `mods/images/spruwire_white.png`).

## Instalacja

1. Zainstaluj RVGL `23.1030a1` (win64), `RVGL Lua Modloader` oraz `CustomGuiUtility`.
2. Skopiuj `mods/splitscreen_championship.lua` bezpośrednio do folderu `mods/` gry RVGL — lub użyj skryptu pomocniczego:
   ```powershell
   .\scripts\deploy.ps1 -RvglDir "SCIEZKA_DO_RVGL" -RemoveLegacyMain
   ```
3. Usuń ewentualną starą kopię `mods/main.lua`, jeśli była wcześniej zainstalowana.

Szczegóły instalacji: [docs/INSTALLATION.md](docs/INSTALLATION.md)  
Instrukcja obsługi: [docs/USAGE.md](docs/USAGE.md)  
Plan techniczny: [docs/MODIFICATION_PLAN.md](docs/MODIFICATION_PLAN.md)

## Struktura projektu

```text
mods/
  splitscreen_championship.lua
scripts/
  deploy.ps1
docs/
  INSTALLATION.md
  USAGE.md
  MODIFICATION_PLAN.md
```

## Ograniczenia

- Tryb sieciowy nie jest obsługiwany (ograniczenie Modloadera).
- Etapy pucharów oznaczone jako `mirrored` lub `reversed` uruchamiają się w normalnym kierunku (brak odpowiednich parametrów w `ml.start_race()` Modloadera) — w podsumowaniu przed startem wyświetlana jest stosowna informacja.
- Przy wznawianiu zapisanego pucharu należy wybrać w menu Split-Screen taką samą liczbę graczy jak w zapisanym pucharze.
