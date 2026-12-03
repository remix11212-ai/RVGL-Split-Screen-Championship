# Obsługa Mistrzostw Split-Screen

## 1. Rozpoczęcie mistrzostw

1. W menu głównym przejdź przez:  
   `Start Race → Multi-Player → Split-Screen → Liczba graczy (2–4) → Rodzaj gry`
2. Wybierz natywną opcję **Championship / Mistrzostwa** na liście trybów.
   - Jeśli istnieje niedokończony zapis dla aktywnego profilu, pojawi się pytanie o **Wznowienie** lub rozpoczęcie **Nowego pucharu**.
   - Uwaga: przy wznawianiu wybrana liczba graczy Split-Screen musi zgadzać się z liczbą graczy z zapisu.
3. Wybierz dowolny puchar (Vanilla lub Custom z folderu `cups/`) na natywnym ekranie wyboru pucharu. Puchary z brakującymi torami pozostają zablokowane.
4. Przejdź przez natywny wybór trudności, nazw graczy oraz pojazdów (dla każdego z 2–4 graczy).

## 2. Ekran zasad przed startem (Pre-Start Settings)

Po zatwierdzeniu auta przez ostatniego gracza otwiera się panel podsumowania pucharu i ustawień (wszystkie wartości wstępnie wypełnione z danych pucharu):

- **CPU Opponents** — liczba rywali komputerowych (`0` do `16 - liczba graczy`).
- **Laps** — domyślna liczba okrążeń z pucharu (dla każdego toru osobno) lub wymuszona stała wartość (`1–20`).
- **Point System** — `Cup Default`, `Classic Re-Volt`, `Extended 12-Car`, `F1-Style` oraz własne schematy z `mods/splitscreen_championship_data/point_schemes.txt`.
- **Pickups** — włączenie/wyłączenie broni.
- **CPU Car Class** — `Cup Classes` (klasy z pliku pucharu), `Match Players` (dopasowane do graczy), `Any Rating (Wildcard)` albo wymuszenie konkretnej klasy: `Rookie`, `Amateur`, `Advanced`, `Semi-Pro`, `Pro`, opcjonalnie `Super Pro` (widoczne tylko przy `Stock + Custom` i obecności aut `Super Pro` w grze) oraz `Clockwork Carnage` (widoczne tylko, gdy w grze istnieje przynajmniej jedno auto z `Rating -221`; dla `Stock Only` losuje z 4 domyślnych `wincar`–`wincar4`, a dla `Stock + Custom` z wszystkich aut `-221` oraz `wincar`–`wincar4`, również z `CPUSelectable FALSE`).
- **CPU Car Pool** — `Stock Only` lub `Stock + Custom`.
- **Start Championship** — uruchamia pierwszy wyścig.

Sterowanie: `Góra/Dół` (wybór), `Lewo/Prawo` (zmiana wartości), `Enter` / `FIRE` (zatwierdzenie), `Esc` (powrót do wyboru aut).

## 3. Przebieg wyścigu i menu pauzy

- Od 2. wyścigu kolejność startowa na polach jest **odwrócona względem klasyfikacji generalnej** (lider startuje z tyłu).
- **Restart** w menu pauzy jest nielimitowany i zachowuje tę samą listę rywali oraz punkty sprzed wyścigu.
- **Skip Track / Pomiń tor** (zamiast `Next Track`) po potwierdzeniu przyznaje wszystkim uczestnikom `+0` punktów i przechodzi do tabeli przed kolejnym torem.
- **Quit to Main Menu** podczas wyścigu nie nalicza punktów za przerwany wyścig i zachowuje ostatni zapisany punkt kontrolny.

## 4. Meta, animowana tabela i podium

1. Gdy wszyscy gracze ukończą wyścig, widoczna jest standardowa tabela wyników RVGL.
2. Naciśnięcie `Enter` lub przycisku `FIRE` dowolnego gracza (po krótkim opóźnieniu zabezpieczającym) zatrzymuje ewentualne nieukończone CPU na aktualnych pozycjach (z estymowanym czasem) i otwiera tabelę mistrzostw.
3. Tabela pokazuje najpierw **poprzednie punkty** oraz punkty do przyznania (`+PTS`).
4. Kolejne naciśnięcie `Enter` / `FIRE` uruchamia **animowane naliczanie punktów na żywo** wraz ze zmianą pozycji w tabeli (ponowne naciśnięcie przyspiesza koniec animacji).
5. Ostatnie naciśnięcie `Enter` / `FIRE` uruchamia kolejny tor — albo wraca do menu głównego na **ceremonię podium** (podium 3D na domyślnym frontendzie lub 2D na własnych frontendach + pełna tabela końcowa).
