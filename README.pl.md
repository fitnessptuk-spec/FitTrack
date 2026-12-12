# FitTrack — plugin Omarchy

Hantelek na pasku + panel: posiłki, treningi, woda, waga, makra, tygodniowe
zestawienie, trend kcal i serie dni. Działa w Omarchy (Quickshell, Qt Quick).
Interfejs chodzi w języku powłoki — katalogi `pl` i `en` w `i18n/`.

Wersja: 1.1.1 (schemat danych **v3** — `days` + `archive`).

## Instalacja

1. Rozpakuj do `~/.config/omarchy/plugins/` tak, żeby powstał katalog
   `~/.config/omarchy/plugins/snax2.fittrack/` (nazwa katalogu musi być równa
   `id` z `manifest.json`).
2. Włącz plugin:

   ```bash
   omarchy plugin enable snax2.fittrack --section right
   ```

   Jeśli pigułka nie pojawi się od razu: `omarchy-shell shell reloadPlugins`.
3. Dane trafiają do `~/.local/share/omarchy/plugins/snax2.fittrack/data.json`,
   a raz dziennie przed pierwszym zapisem dnia panel robi `data.json.bak`.

Chcesz własny prefiks (np. `marek.fittrack`): zmień nazwę katalogu, `id` w
`manifest.json`, `moduleName` i `ipcTarget` w `Panel.qml`, `moduleName` w
`BarWidget.qml` oraz ścieżkę `dataDir` w `Panel.qml`.

## Obsługa

- **lewy klik** na hantelku — panel; **prawy klik** — powiadomienie z samymi
  liczbami (bez nazw posiłków);
- `j` / `k` albo `↑` / `↓` — strony Dziś / Tydzień / Cele, `Enter` lub `Spacja`
  otwiera zaznaczoną;
- `h` / `l` albo `←` / `→` — dzień wstecz / do przodu (panel pokazuje tydzień,
  więc najdalej 6 dni wstecz);
- `m` / `w` / `g` — skok prosto w formularz posiłku / treningu / wagi; `Tab`
  chodzi po formularzu, `Enter` dodaje wpis;
- klik w wiersz pozwala go edytować (z zachowaniem id i godziny), usunięty
  wiersz wraca przez „Cofnij".

## Nowe w 1.2

- **Przypomnienia o wodzie** liczone w pluginie (bez timera systemd): tylko w
  ustawionych godzinach (domyślnie 9–21), najwyżej co N minut (domyślnie 60),
  tylko gdy jesteś w tyle względem równego tempa na dziś (o ponad pół szklanki),
  i nie w ciągu 45 minut od ostatniego picia. Powiadomienie ma przyciski
  **Otwórz / +250 ml / Nie dziś**. Wszystko ustawiasz w **Cele → Przypomnienia**.
- **Produkty**: w polu posiłku wpisz 2+ litery — pod spodem podpowiedzi z
  Twojej biblioteki (gwiazdka) i z wbudowanej listy podstawowych produktów.
  Wybór → wpisujesz tylko gramy, panel liczy kcal i makro. Własne produkty
  (na 100 g) dodajesz w **Cele → Moje produkty**; ta sama nazwa aktualizuje wpis.
- **Siła** (strona Tydzień): ćwiczenie, kg, powtórzenia, serie. Chipy ostatnich
  ćwiczeń wypełniają formularz **propozycją progresji** (podwójna progresja
  5–8 powt.: po 8 powtórzeniach +2,5 kg / ~5 %, inaczej +1 powtórzenie), pod
  formularzem mini-wykres e1RM (Epley), rekordy oznaczone **PR** + powiadomienie.
- **Dzień treningowy**: w Celach bonus kcal i węgli dodawany w dni z treningiem
  lub serią siłową — hero pokazuje wtedy „dzień treningowy".
- **Waga**: kreska średniej kroczącej 7 dni na wykresie i w nagłówku.
- **Podsumowanie tygodnia** w niedzielę od 19:00 (raz): średnie kcal i białko,
  dni w celu, treningi, zmiana średniej wagi, dni z celem wody.
- **IPC**: `omarchy-shell snax2.fittrack showView week|today|goals`,
  `addWater 250`, `muteWater`, `checkReminders` (np. pod skrót klawiszowy).
- Schemat danych **v4** (`settings`, `foods`, `lifts`, `waterAt`, bonusy
  treningowe); starsze pliki migrują się same przy odczycie.

## Dane: okno odczytu i archiwum

- `days` — ostatnie 120 dni: z nich liczą się wykresy, tygodnie, serie i
  presety szybkiego dodawania;
- `archive` — wszystko starsze, **zostaje w tym samym pliku**: odczyt i zapis
  niczego nie kasują;
- czyszczenie archiwum to świadoma decyzja — trzeci przycisk na karcie Cele
  (widoczny tylko gdy archiwum coś zawiera), uzbrajany drugim kliknięciem w 10 s.
  Zanim archiwum zniknie, panel pisze **pełną** kopię pliku do
  `~/Downloads/fittrack-archive-<data-HHmmss>.json`, a `Import` potrafi ją
  wczytać z powrotem (to ten sam glob, który importuje). Usunięcie dochodzi
  tylko gdy zbiór danych jest nadal bajtowo identyczny z zapisaną kopią i ma
  tę samą rewizję, którą uzbroił pierwszy klik — każda zmiana w międzyczasie
  (posita, ręczna edycja) przerywa operację i zostawia archiwum w spokoju;
- `Eksport` kopiuje bieżący plik do `~/Downloads/fittrack-<data>.json`,
  `Import` wczytuje najnowszy pasujący plik — też po uzbrojeniu;
- stopka pokazuje, ile dni jest w oknie, ile w archiwum i kiedy był zapis.

## Testy i sprawdzki

```bash
node tests/model.test.js               # 116 testów modelu, bez QML i bez dotyku danych
omarchy plugin validate <katalog>      # manifest i punkty wejścia
omarchy agent look plugin <katalog>    # render pigułki na pasku + błędy QML
```

`PLAN.md` to notatki projektowe (co i dlaczego jest w panelu, popełnione błędy
w §6) — dla osoby chcącej grzebać w kodzie.
