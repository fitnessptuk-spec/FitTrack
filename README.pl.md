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

## Dane: okno odczytu i archiwum

- `days` — ostatnie 120 dni: z nich liczą się wykresy, tygodnie, serie i
  presety szybkiego dodawania;
- `archive` — wszystko starsze, **zostaje w tym samym pliku**: odczyt i zapis
  niczego nie kasują;
- czyszczenie archiwum to świadoma decyzja — trzeci przycisk na karcie Cele
  (widoczny tylko gdy archiwum coś zawiera), uzbrajany drugim kliknięciem w 10 s.
  Zanim archiwum zniknie, panel pisze **pełną** kopię pliku do
  `~/Downloads/fittrack-archive-<data-HHmm>.json`, a `Import` potrafi ją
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
