# FitTrack — analiza i plan udoskonaleń

Analiza: 2026-12-06 · plugin `snax2.fittrack` v1.0.0 (BarWidget.qml, Panel.qml 1181 linii, Model.js, i18n en/pl)

> **STATUS 2026-12-07 (koniec planu):** Fazy 0–6 oraz ogon (stopka §3.2.10 +
> przypomnienie o wodzie jako timer systemd-user) ZROBIONE i sprawdzone na
> żywo. Cały PLAN zamknięty — dalsze prace tylko na nowe życzenia.
> **2026-12-08 (po planie):** naprawiona cicha utrata historii — schemat v3 z
> `archive`, okno odczytu zamiast retencji, świadome czyszczenie archiwum z
> kopią do odzyskania. Szczegóły i dowody w §7.
> Kolejność dni: 0 cleanup → 1 layout → 2 edycja/undo → 3 nawigacja/presety/
> klawiatura → 4 inteligencja/powiadomienia → 5 eksport/import/backup →
> 6 stan warning baru → ogon.
> Faza 4: net kcal (współczynnik spalania w `goals`, migracja v1→v2), trend kcal
> w Tygodniu, cel wagi + suwaki §3.2.8 (`GoalsBlock`), rekord streaka,
> powiadomienia jednorazowe, godzina wpisu — dowody przy każdej pozycji w §4.
> **Przy okazji zmiana layoutu (zgłoszona przez użytkownika):** panel
> `contentWidth` 470→520 px, a procent makra przeniósł się do linii etykiety —
> jedna linia `value / goal g · NN %` przy limicie `goalMacroMax` 2 000 g to
> 22 glify i `ElideRight` ucinał procent na żywo (OCR: `106 / 297 g · 3`).
> Historycznie z Fazy 1: strony jako `Column`+`visible` (nie `StackLayout` —
> powód i pomiar w §6), pierścień §3.2.2 odpuszczony. Do zrobienia: Fazy 5–6
> i opcjonalny hook „przypomnienie o wodzie" (osobny skrypt, nie plugin).

---

## 1. Stan obecny — co jest dobre

- **Model.js** jest wzorowy: czyste funkcje, pełna defensywność (clamp, limity,
  normalizacja), immutable writes, okno odczytu 120 dni + archiwum w pliku
  (§7 — od 2026-12-08 nic nie znika przy odczycie). Nie ruszać architektury.
- Bezpieczeństwo UI: wszędzie `textFormat: Text.PlainText`, sanityzacja komunikatu
  powiadomienia (usuniętych cytat/metaznaków), walidacja liczby przed zapisem.
- Ruch już respektuje konwencję Omarchy (`Style.duration(180)`, `Easing.OutCubic`).
- i18n: pełne katalogi `en` + `pl` z poprawnymi klauzulami liczebnymi (pl: one/few/many).
- Widget na barze: glif 󰇦 + etykieta kcal, tooltip (pozostało/nadmiar/zalogowane),
  PPM = powiadomienie podsumowujące, stan `active` przy przekroczeniu celu.

## 2. Długi techniczne — do wyczyszczenia PRZED redesignem (Faza 0)

| # | Problem | Gdzie | Działanie |
|---|---------|-------|-----------|
| 1 | Kod debugowy „TEMPORARY": `actionLog`, `logAction`, `actionLogFile`, `debugMeal()`, `debugMealTimer`, logi „NO CONTENT" | Panel.qml ~198–330 | Usunąć całość; to artefakt diagnostyczny |
| 2 | `manageIpc: false` + własny `ShellIpc` dublujący IPC bazowego Panelu (komentarz mówi: tymczasowe, bo kolizja z debug) | Panel.qml 13–16, 332–340 | Po usunięciu debugMeal przywrócić IPC bazowego Panelu |
| 3 | Panel.qml to monolog 1181 linii | Panel.qml | Rozbić na komponenty w podkatalogu `components/` (QML w podkatalogach pluginu jest ładowany normalnie): `KcalHero.qml`, `MacroRow.qml`, `WaterRow.qml`, `MealRow.qml`, `WorkoutRow.qml`, `WeightChart.qml`, `GoalsSection.qml`, `SectionCard.qml` |
| 4 | Dwie kopie glifa dumbbell (BarWidget + Panel), Litera `label`/`barLabel` | oba pliki | Zostawić w jednym miejscu (Model.js lub stała w Panel) |
| 5 | Data formatowana `Qt.formatDate` (locale startu powłoki) — znany limitation tego buildu | Panel.qml 67–73 | Zostawić z komentarzem; ewentualnie spróbować `Qt.locale(Commons.I18n.formatLocale).toString(...)` i porównać — jeśli działa, poprawić |
| 6 | `dataDir` tworzony przez `Process mkdir` za każdym startem | Panel.qml 172–176 | OK, ale można to scalić z pierwszym zapisem; niski priorytet |

**Weryfikacja Fazy 0:** `omarchy plugin validate` + `omarchy agent look plugin` +
test na żywo (dodać posiłek, usunąć, woda, waga, cele) — brak zmian wizualnych.

---

## 3. Nowoczesny layout — propozycja

Panele Omarchy są pionowe, ~470 px szerokości, z `PanelSeparator` między sekcjami.
Proponuję przejście od „płaskiej listy z separatorami" do **kart/sekcji z hero** —
to ten sam język wizualny co reszta powłoki (keyboard panels), tylko nowocześniejszy.

### 3.1 Siatka docelowa (jeden panel, sekcje-karty)

```
┌──────────────────────────────────────────────┐
│  󰇦  FITTRACK                    🔥 12 dni    │  ← PanelHero + chip streak
│      sobota, 6 grudnia        [Dziś|Tydz|Cele]│  ← ButtonGroup (segmenty)
├──────────────────────────────────────────────┤
│ ┌─ KARTA: DZISIAJ ─────────────────────────┐ │
│ │  1 420 / 2 971 kcal                      │ │  ← duży hero kcal + pierścień
│ │  ▰▰▰▰▰▰▱▱▱▱  (+481 po treningu)          │ │  ← pasek/postęp + net kcal
│ │  Białko  ▰▰▰▱ 88/222 g   Węgle ▰▰▰▱ ...  │ │  ← 3 kolumny, kolorowe paski
│ │  Woda   󰖌 250/2500 ml   [−250][+250][+500]│ │
│ ├─ Posiłki (3) ────────────────────────────┤ │
│ │  10:07  test1                      413 kcal│ │  ← wiersze z chipem godziny
│ │  …                          [usuń]       │ │
│ │  [+ Dodaj posiłek …]  (formularz pod listą)│
│ └──────────────────────────────────────────┘ │
│ ┌─ KARTA: TRENING ─────────────────────────┐ │
│ │  4 treningi · 210 min w tym tygodniu     │ │
│ │  pon  Push 45 min   [usuń]               │ │
│ └──────────────────────────────────────────┘ │
│ ┌─ KARTA: WAGA ────────────────────────────┐ │
│ │  82,0 kg   (−0,4 kg / 7 dni)  ▁▂▃▅▆      │ │  ← wykres + trend
│ └──────────────────────────────────────────┘ │
└──────────────────────────────────────────────┘
```

### 3.2 Konkretne zmiany wizualne

1. **Hero kcal** — zamiast samego `Style.font.title` użyć `PanelHero`
   (jest w kit: `qs.Ui`, ma `iconComponent`, `title`, `meta`, `detail`,
   `trailingControl`):
   - `title`: duża liczba **pozostałych kcal** (domyślnie) z przełącznikiem
     „zjedzone / zostało / nadmiar" (mały `ButtonGroup` lub klik w liczbę),
   - `meta`: „/ 2 971 kcal · cel",
   - `trailingControl`: chip streaka (󰈸 + liczba) — zwalnia nagłówek.
2. **Pierścień postępu kcal** (Canvas, łuk 270°) wokół glifa lub obok hero —
   kolor: `accent` < 90 %, `warning` 90–100 %, `urgent` > 100 %.
   Animacja: `Style.duration(200)` + `Style.easeOut`. Jeśli Canvas okaże się
   zbyt kosztowny, zostaje poszerzony pasek z gradientem `accent → warning`.
3. **Karty sekcji** — zamiast `PanelSeparator`: `Rectangle` o `radius:
   Style.space(8)`, `color: Util.alpha(barForeground, 0.04)`, cienka ramka
   `Util.alpha(barForeground, 0.08)`, padding `Style.space(10)`. Sekcje:
   Dziś / Trening / Waga / Cele. Nagłówki kart mniejsze niż dziś
   (`Style.font.bodySmall`, `muted`), treść контраstem wyżej.
4. **Makro** — trzy kolumny zachowane, ale:
   - paski w kolorach semantycznych: białko `accent`, węgle `warning`,
     tłuszcze `urgent`-adjacent (np. `Qt.tint(Commons.Color.warning, 0.5)`) —
     natychmiast czytelne distinction;
   - procent celu w miejscu „g" (`88/222 g · 40 %`) — `Commons.I18n.formatNumber`.
5. **Woda** — chipy szybkego dodawania: `−250 · +250 · +500` jako `ButtonGroup`
   stylu chips (kit ma `ButtonGroup` z obsługą klawiatury h/l/strzałki);
   wypełnienie paska w kolorze `accent` z animacją; po osiągnięciu celu
   jednorazowe powiadomienie (Faza 4).
6. **Wiersze posiłków/treningów** — czytelniejsze:
   - godzina jako „chip" (zaokrąglone tło `Util.alpha(barForeground, 0.06)`),
   - kcal/minuty wyrównane do prawej, `muted`,
   - przycisk usuń widoczny tylko na hover (dziś zawsze widoczny — śmieci),
   - hover wiersza: tło `Util.alpha(barForeground, 0.05)`.
7. **Wykres wagi** — zachować słupki, ale:
   - etykieta trendu nad wykresem: „82,0 kg · +0,4 kg / 7 dni" (strzałka
     ▲/▼/—; **wzrost = dobry (masa)**: wzrost w `accent`, spadek w `warning`,
     brak danych = neutralna kreska),
   - opcjonalna linia celu wagi (gdy cel zdefiniowany, Faza 4),
   - słupki zaokrąglone `radius: height/2` zamiast `Math.min(3, width/2)`.
8. **Cele** — sekcja „Cele" jako karta z `PanelSlider` (kit ma slider z
   supportem dragging i notches) zamiast samych `NumberField` — nowoczesne
   uczucie; `NumberField` zostaje jako precyzyjny input obok suwaka
   (slider = szybka regulacja, pole = dokładna wartość). Układ 2 kolumny.
9. **Segmenty widoku** — `ButtonGroup` pod hero: **Dziś | Tydzień | Cele**
   (potwierdzone). „Dziś" = żywność + woda + posiłki; „Tydzień" = treningi +
   wykres wagi + podsumowania; „Cele" = cele + eksport. Przełączenie bez
   animacji (otwiera się wiele razy dziennie — zgodnie z zasadą motion).
10. **Stopka** — mała linia: „Zapisano · eksport / import" (Faza 5) +
    liczba dni danych.

### 3.3 Ruch (zgodnie z konwencją)

- Wejścia kart/hero: brak animacji przy otwarciu (keyboard panel już rośnie i
  fade-uje — to za nas).
- Pasek postępu kcal/makro/woda: `Behavior` 180 ms `OutCubic` — już jest,
  utrzymać i dodać do nowych pasków.
- Pierścień Canvas: animowany `frac` przez `NumberAnimation` 200 ms.
- Hover wierszy: natychmiastowy (bez animacji).
- Usunięcie wiersza: znikanie 120 ms (`Style.duration(120)`).

---

## 4. Propozycje ulepszeń funkcji (kolejność wg wartości)

### Faza 2 — edycja i cofanie (najczęstsze bóle) ✅ ZAMKNIĘTE 2026-12-06
0. **Animacja usunięcia wiersza** (120 ms, §3.3) — ✅ `MealRow` / `WorkoutRow`
   składają się same (`height` + `opacity` przez `Behavior`, potem sygnał
   `remove`), karta zamyka lukę. Pomiary offscreen: wiersz 23→0 px,
   opacity 1→0, następny wiersz `y` 54→23, karta 97→66 px.
1. **Edycja wpisu** — ✅ klik w wiersz otwiera inline-edit w tym samym miejscu
   (ołówko 󰏫 pojawia się na hover w zarezerwowanym slocie, jak w tailscale);
   ✔ 󰄬 zapisuje, ✖ 󰅖 i Esc anulują, ↵ zapisuje. `Model.editMeal` /
   `editWorkout` trzymają `id` i godzinę wpisu, wracają `null` gdy edycja nie
   zostawia żadnej liczby → panel sygnalizuje kartę błędem i NIE nadpisuje
   wiersza. Draft żyje w `root.mealDraft` / `workoutDraft`, więc przełączenie
   segmentu nie gubi wpisanych wartości w obrębie tego samego wpisu.
   Przy okazji naprawiony stary błąd: `removeWorkout` / `saveWorkoutEdit`
   szukały wpisu w `todayKey`, a treningi tygodnia leżą na swoich `dayKey`.
2. **Undo usunięcia** — ✅ chip „Usunięto: <nazwa> / Cofnij" pod listą przez 5 s
   (`lastRemoved` + `undoTimer`), `Model.withMealRestored` /
   `withWorkoutRestored` wstawiają wpis na stare miejsce (indeks klampowany).
   Na żywo: chip rysuje się z poprawną nazwą, znika po 5 s.
   **Świadome kompromisy:** nie ma anulowania przy utracie fokusu (✔ jest
   obok pól — kasowanie draftu pod kursorkiem przy kliknięciu ✔ byłoby gorsze);
   zamknięcie panelu (`onOpenedChanged`) cicho porzuca otwarty edytor.
   Przeniesione do Fazy 3: **Tab / Shift+Tab między polami edytora**.
   Weryfikacja: 25 testów jednostkowych `Model.js` (`tests/model.test.js`),
   harness offscreen na sygnały + animację, OCR na żywo (edytor, chip, gasnięcie
   chipa). Klawiszy nie da się wcisnąć zdalnie — `wtype` nie trafia w layer
   panel Hyprlandu, więc ścieżka Esc/↵ sprawdzona tylko w harnessie (§6).

### Faza 3 — logowanie w czasie i quick-add ✅ ZAMKNIĘTE 2026-12-06
3. **Wsteczna nawigacja dni** — ✅ wiersz pod hero: `‹  niedziela, 6 grudnia  [wczoraj]  ›`.
   `root.dayOffset` + `selectedKey = Model.shiftKey(todayKey, -offset)`; cały
   Dziś-page (hero, pasek kcal, makra, woda, posiłki, oba formularze, waga)
   idzie za wybranym dniem, więc dopisywanie wczorajszej kolacji nie dotyka
   dziś. **Decyzja:** pigółka na barze i streak zostają przy prawdziwym dziś —
   odpowiadają na „jak idzie dzisiaj", nie „jak poszło wtedy".
   Zakres: `Model.DAY_NAV_MAX_OFFSET = 6` (7 dni), bo tyle panel umie pokazać;
   strzałki są `enabled: false` na brzegach, a badge „X dni temu" (`warning`)
   pokazuje się od wczoraj. Tytuł pierwszej karty zmienia się na datę dnia.
   Chip `Cofnij` przy posiłkach jest filtrowany po `dayKey` (`canUndoMeals`),
   żeby nie kusił cofnięciem wpisu z dnia, którego lista właśnie jest pod nim.
4. **Szybkie wpisy (presety)** — ✅ `Model.frequentMeals(data, 5)` (top po
   liczbie użyć, w razie remisu najnowszy dzień, potem nazwa; makra z NAJNOWSZEGO
   wpisu o tej nazwie, bez nazwy = nie nadaje się do powtórki) → Flow chipów
   między listą posiłków a formularzem; jeden klik dopisuje kopię z bieżącą
   godziną. Nazwy skracane do 16 znaków, pełna nazwa + „dotąd N×" w tooltipie.
5. **Skróty klawiszowe** — ✅ `m` / `w` / `g` → focus odpowiedniego pola przez
   `PanelKeyCatcher.textKey`. Przerzucenie segmentu i fokus w `Qt.callLater`:
   fokus żądany od niewidocznego elementu jest odrzucany, więc bez callLater `w` i `g`
   nie stawiają kursora.
6. **Segmenty z klawiatury** — ✅ kursor panelu: `j`/`k`, `↑`/`↓`
   (`moveRequested(dy)`) chodzi po Dziś/Tydzień/Cele z zawijaniem, `Enter`/`Spacja`
   otwiera chip (`activateRequested`), `Esc` najpierw zdejmuje kursor z chipów,
   potem zamyka panel. `hovered(index, isHovered)` z `ButtonGroup` przenosi kursor
   na to, nad czym jest mysz, więc jeden highlight obsługuje oba sposoby.
   `h`/`l` i `←`/`→` (`moveRequested(dx)`) chodzą po dniach — te same strzałki.
   Model klawiszy: **h/l = dni, j/k = segmenty, Enter = otwórz, m/w/g = formularz,
   Tab = pole w formularzu, Esc = cofnij kursor → zamknij.**
7. **Tab w edytorze wiersza** — ✅ `Keys.onTabPressed` / `onBacktabPressed` +
   `walkFields(self, ±1)` w `MealRow` / `WorkoutRow` (`self` = pole, obsługujące
   klawisz; kolejność w `fieldOrder`). To samo dostają formularze dodawania
   (`keyCatcher.walkFields(mealFormFields, self, ±1)`), bo niewidzialny łańcuch
   fokusu Qt wyprowadzałby Tab poza formularz. Zawija na obu końcach i zaznacza
   całość, więc kolejną liczbę wpisuje się przez starą.
   Przy okazji naprawiony **błąd strukturalny z Fazy 2**: `Text` komunikatu
   błędu nie miał domknięcia, więc `RowLayout` chipa wpadał do jego
   `default property data` (pojawiały się dwa zdublowane egzemplarze — QML to łyka,
   pozycjoner nie). Po naprawie: jeden chip na kartę, `Text` zamknięty.
   Przeniesione do Fazy 4: **godzina wpisu** (patrz niżej).

### Faza 4 — inteligencja i powiadomienia ✅ ZAMKNIĘTE 2026-12-06
6. **Net kcal** — ✅ `Model.BURN_KCAL_PER_MIN = 6`; `dayTotals(day, perMin)` i
   `weekStats` zwracają `burned = Σ minutes × perMin` i `net = kcal − burned`;
   współczynnik żyje w `goals.burnPerMin` (schemat **v2**, migracja z v1 daje
   domyślne: `burnPerMin = 6`, `weightGoal = 0` — testy migracji w `model.test.js`).
   Hero: pigułka „zalogowano N kcal · M kcal spalone" gdy dzień ma trening.
   Na żywo (937 kcal + 20 min treningu): `burned 120 / net 817`, OCR hero
   „937 kcal logged · 120 kcal burned". Suwak strojenia w Celach.
7. **Tygodniowy trend kcal** — ✅ `weekStats` rozszerzony o kcal/net/średnie;
   `TrendChart.qml`: słupki 7 dni + linia celu i średniej z legendą pod osią.
   OCR Tygodnia: „kcal trend", „— goal 2971 kcal — average 937 kcal",
   „eaten 937 · burned 120 · balance 817 · average 937 kcal/day".
8. **Cel wagi** — ✅ `goals.weightGoal` (0 = brak celu); `WeightChart`: linia
   celu w skali słupków + badge stanu, a gdy cel niezdefiniowany sekcja Wagi
   podpowiada „set a weight goal in Goals" (OCR ✅); etykieta „do celu" liczona
   w panelu. **§3.2.8 zrobione przy okazji:** `GoalsBlock.qml` — 7 wierszy
   (kcal, B/C/F, woda, burnPerMin, cel wagi), każdy `PanelSlider` pełnej
   szerokości + `NumberField`; drag pisze plik dopiero na `released`, fokus
   pola wycisza `PanelKeyCatcher` (`anyFieldFocused`). OCR Celów: wszystkie
   etykiety na miejscu. (Odstępstwo od §3.2.8 „2 kolumny": suwak 190 px to
   suwak obok którego się obok trafia — pełna szerokość czytelniejsza.)
9. **Rekord streaka** — ✅ `Model.bestStreakDays` (najdłuższy bieg, nie
   ostatni); chip „🔥 N · rekord M" w hero i w Tygodniu, rysowany tylko gdy
   `bestStreak > streak` — przy jednym dniu danych poprawnie niewidoczny.
10. **Powiadomienia** — ✅ `checkMilestones()` w `commit()`: jednorazowe
    „Cel kcal osiągnięty" (warunek po **net**, nie po samych zjedzonych) i
    „Woda: cel osiągnięty"; flagi dzienne w pamięci (restart może powtórzyć
    gratulację raz — świadome). Probe IPC na realnych danych z obniżonymi
    celami: `{"kcalFired":true,"waterFired":true}`, flagi po probe czyste.
    **Zostaje na koniec:** opcjonalny hook „przypomnienie o wodzie"
    (`omarchy hook install`, osobny skrypt poza pluginem).
- **Godzina wpisu** (przesunięte z Fazy 3) — ✅ `Model.normalizeTime`
  (`HH:mm` 0–23; połowiczna godzina odrzucana, stara wartość zostaje),
  `Model.nextTimeFor` = ostatni wpis dnia +1 h (klamp < 24:00; pusty dzień →
  zegar systemowy) w formularzach; inline-edytor ma własne pole godziny, edycja
  **dzisiejszego** wpisu celowo zachowuje jego starą godzinę. 6 nowych asercji.

**Weryfikacja Fazy 4:** 86 testów `Model.js` (było 40); probe IPC (state /
setView / probeNotify) + grim/OCR na żywo Dziś / Tydzień / Cele po
`omarchy restart shell`; `omarchy agent look plugin` OK (pigłka „937");
probe usunięty → `Target not found.` **Uboczny fix layoutu (prośba
użytkownika):** panel 470→520 px, procent makra w linii etykiety — patrz
STATUS i §6.

### Faza 5 — dane i dojrzałość ✅ ZAMKNIĘTE 2026-12-07
11. **Eksport/import JSON** — ✅ w sekcji Cele wiersz pod suwakami: dwa
    `PanelActionButton` (󰆤 kopia / 󰑐 przywróć) + linia statusu.
    Eksport = `cp data.json ~/Downloads/fittrack-YYYY-MM-DD.json` (bajt w
    bajt; commit() trzyma plik w synchronizacji z pamięcią). Import =
    DWUKLIK: pierwszy klik czyta najnowszy `fittrack-*.json` z Downloads
    (`ls -1t` — ten Quickshell NIE ma DirView), drugi nadpisuje; kandydat
    walidowany `Model.validateImport` (JSON + `days` + `goals`, inaczej
    odmowa — `parseData` jest zbyt wybaczający, by nadawał się do
    świadomego nadpisania), sparsowany trzymany w pamięci (między klikami
    plik może się zmienić), arm wygasa po 10 s. Statusy i18n en+pl
    (`data.*`). Na żywo probe'em: eksport identyczny bajtowo; pętla
    eksport→wipe→import → dane identyczne (porównanie znormalizowane
    `parseData`, plik migruje v1→v2 po drodze). Edge casey: śmieciowy plik
    odrzucony, dane nietknięte; timeout armu; brak plików → komunikat.
12. **Auto-backup** — ✅ `commit()` przed pierwszym zapisem dnia kopiuje
    plik sprzed zapisu do `data.json.bak` (rotate 1); sam import też wymusza
    snapshot przed nadpisaniem. Na żywo: po wipe .bak trzymał dzień
    sprzed skasowania.
13. **Migracja schematu** — zrobione przy Fazie 4: `version` 1→2 z domyślnymi
    `burnPerMin`/`weightGoal` (testy w `model.test.js`); przy następnej zmianie
    schematu dokładać kolejny krok w `parseData`.
14. **i18n** — docelowo więcej języków (fallback na `en` działa); na teraz
    OK en+pl.

### Ogon („na koniec") ✅ ZAMKNIĘTE 2026-12-07
- **Stopka (§3.2.10)** — ostatnia linia `mainColumn`, wspólna dla stron:
  `N dni danych · zapisano HH:MM`. „zapisano" = znacznik z `commit()`
  (pamięć, natychmiastowy) + przy starcie `stat -c %y` pliku (FileView tego
  builda nie daje mtime); ukryta, gdy brak danych i brak zapisu. Liczebniki
  pl przez `strings.tn` (`footer.days` one/few/many). Przyciski eksport/import
  zostały w karcie Cele (§4.11) — stopka opisuje stan, nie dubluje sterowania.
  OCR na żywo: `1 day of data · saved 05:44`.
- **„Przypomnienie o wodzie"** — ZAMIENIONE na timer systemd-user: katalogi
  hooków Omarchy znają tylko zdarzenia (battery-low, post-boot, theme-set…),
  nie mają zdarzenia czasowego, więc `omarchy hook install` odpada.
  `~/.local/bin/fittrack-water-reminder` (osobny skrypt, NIE w pluginie:
  tylko czyta `data.json`) + `fittrack-water-reminder.{service,timer}` w
  `~/.config/systemd/user/`, `OnCalendar=*-*-* 10..19:*:00` z RandomizedDelaySec.
  Decision testy: poza oknem → cicho; cel osiągnięty → cicho; brak celu →
  cicho; realny deficyt → powiadomienie z glifem 󰖌. Timer włączony
  (`systemctl --user enable --now`), następne strzały co godzinę 10–19.

### Faza 6 — widget na barze ✅ ZAMKNIĘTE 2026-12-07
15. **Etykieta kcal zostaje** (potwierdzone) — bez pierścienia na barze.
16. **Stan kolorystyczny** — ✅ `Panel.nearGoal` (net ≥ 90 % celu i brak
    przekroczenia; ten sam próg 0.9 co w pasku hero) + w `BarWidget`:
    `active: overGoal || nearGoal`, `activeColor` = `bar.urgent` tylko przy
    przekroczeniu, w przedziale 90–100 % `Commons.Color.warning` (bar ma
    tylko `urgent`, paleta ma `warning` — wzór nadpisywania `activeColor`
    jest w indicatorach kitu). Weryfikacja bez myszy i klawiatury:
    `omarchy agent look plugin` renderuje pigułkę od nowa z dysku i czyta
    `data.json`, więc podkładanie plików przez watcher daje trzy stany;
    histogram pikseli (`magick … histogram:info` + awk na jasne kolory):
    normal #979EC0 (foreground), warning #C49A5E (≈paleta #c4a35a),
    urgent #D9697F (`bar.active`) — progi 90 i 100 działają, dokładnie 100 %
    jeszcze warning (urgent dopiero powyżej celu, zgodnie z planem).
    **Pułapka:** w pliku bez `import … as Commons` goły `Color` wiążę się z
    typem koloru QtQuick, nie z singletonem palety (`Unable to assign
    [undefined] to QColor`) — stąd alias w `BarWidget.qml`.
17. **Pierścień kcal na panelu (§3.2.2) — odpuszczone.** Zostaje pasek z progami
    90/100 %; plan dopuszczał rezygnację z Canvasu, a pomiar pokazał, że pasek
    jest czytelny i nie kosztuje renderu przy każdym odświeżeniu panelu.

---

## 5. Plan akcji —fazy i weryfikacja

| Faza | Zakres | Ryzyko | Weryfikacja |
|------|--------|--------|-------------|
| 0 | Cleanup: debug code, IPC, rozbić Panel.qml na `components/` | niskie | validate + look + test na żywo, identyczny wygląd |
| 1 | Layout: hero (PanelHero), karty sekcji, kolory makro, chipy wody, hover wierszy, segmenty (jeśli confirmed) | średnie | `omarchy agent look plugin … --set` dla stanów: pusto / partial / over-goal |
| 2 | Edycja wpisów + undo ✅ **zrobione 2026-12-06** | średnie | test: dodać → edytować → usunąć → cofnąć; zrobione: 25 testów `Model.js` + harness (animacja, sygnały) + OCR na żywo |
| 3 | Nawigacja dni + presety + skróty ✅ **zrobione 2026-12-06** | średnie | 40 testów `Model.js`; na żywo: ‹ › przez IPC + OCR (dzień, badge, zero wpisów), kursor segmentów, chipy preseta; klik chipa i Tab sprawdzony tylko kodowo/harnessowo |
| 4 | Net kcal, trendy, cel wagi, rekord, powiadomienia ✅ **zrobione 2026-12-06** | niskie | zrobione: 86 testów `Model.js` + probe IPC + OCR na żywo trzech stron; fix makro 470→520 px po OCR |
| 5 | Eksport/import, backup, migracja ✅ **zrobione 2026-12-07** | niskie | zrobione: 91 testów `Model.js`; pętla eksport→wipe→import probe'em IPC, dane identyczne; śmieci odrzucone, timeout armu, brak plików — OCR wiersza narzędzi |
| 6 | Bar widget: stan warning 90–100 % ✅ **zrobione 2026-12-07** | niskie | zrobione: render pigułki w 3 stanach (look plugin + podkładane `data.json`) + histogram pikseli |

**Zasady przez cały czas (z konwencji Omarchy):**
- cały tekst użytkowy przez `strings.t()` w bindingach (żywa zmiana języka),
  liczby przez `Commons.I18n.formatNumber`, daty przez `Commons.I18n.formatLocale`;
- `textFormat: Text.PlainText` dla wszystkiego; dane z pliku traktować jak
  dziś — limity z `Model.LIMITS`;
- animacje tylko przez `Style.duration()` / `Style.easeOut`, < 300 ms;
- nie nazywać właściwości kolidująco z `state/visible/enabled/width/opacity`;
- po każdej Fazie: `omarchy plugin validate ~/.config/omarchy/plugins/snax2.fittrack`
  i `omarchy agent look plugin` (render z aktualnym motywem + lista błędów QML);
  **uwaga na reload** — zapis pliku pluginu NIE podmienia kodu w pracującym
  shellu (patrz §6); po każdej zmianie QML trzeba `omarchy restart shell`.

**Decyzje potwierdzone (2026-12-06):**
1. ✅ **Segmenty Dziś / Tydzień / Cele** — adoptowane (`ButtonGroup` pod hero,
   przełączenie bez animacji).
2. ✅ **Net kcal: automatycznie z minut** — kontekst: trening silowy na masę.
   Propozycja implementacji: stały współczynnik w `Model.js`
   (`BURN_KCAL_PER_MIN = 6`, do strojenia w sekcji Cele jako suwak),
   `weekStats`/`dayTotals` zwracają `burned = Σ minutes × coefficient`;
   hero pokazuje bilans „zjedzone − spalone". Współczynnik zapisywany w
   `goals` (wersja schematu v2 — migracja z v1 przez domyślne wartości).
3. ✅ **Trend wagi: wzrost = dobry (masa)** — strzałka/wzrost w `accent`,
   spadek w `warning`, brak danych = neutralnie (em dash).
4. ✅ **Bar: etykieta kcal zostaje** — bez pierścienia na barze; stan
   `warning` przy 90–100 % celu dodany jako jedyna zmiana widgetu (Faza 6).
---

## 6. Warsztat weryfikacji (ustalone 2026-12-06)

- **Reload.** Zapis `BarWidget.qml` ani `Panel.qml` NIE podmienia kodu w pracującym
  shellu. Shell loguje „Local plugin changed", ale pełny `reloadPlugins()` nie
  wchodzi ścieżką, która odświeżyłaby widgety, a dokument wczytany przez
  `Loader { source: … }` zostaje w cache silnika QML. Dowiezione markerami
  (`barLabel: "FTOK"`, `title: "FTMARK7"`, dodatkowy `ShellIpc`): po 7 minutach
  panel nadal rysował stary kod i nie było nowego targetu IPC; po
  `omarchy restart shell` — oba działały. **Reguła: każda zmiana QML →
  `omarchy restart shell`** (~2 s, pasek mignie).
- **`omarchy agent look plugin`** renderuje tylko pigułkę na barze (panel to
  `PanelWindow`, potrzebuje layer shell), więc panel sprawdzamy na żywo:
  - `omarchy-shell snax2.fittrack open` / `close` — otwarcie bez myszy;
  - `grim /tmp/x.png`, a potem OCR (`tesseract … --psm 6`) — agent nie widzi
    obrazów, OCR czytelnikowi wystarczy do potwierdzenia, że sekcje są;
  - obrys panelu: `magick closed.png open.png -compose difference -composite
    -colorspace gray -threshold 6% -morphology Dilate Disk:3 -trim -format "%@" info:`.
- **Harness offscreen do pomiaru układu** (bez layer shella): katalog roboczy z
  symlinkami `$OMARCHY_PATH/shell/*` i komponentów pluginu + własny `shell.qml`
  (`FloatingWindow` + `Qt.createComponent("probe.qml")` + `grabToImage`); start
  `QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software quickshell -p config`.
  Dump `x/y/width/height/implicitHeight` każdego węzła. Tak wypunktowano
  winę otoczki `StackLayout` (h=0) i tak mierzyć przed każdą zmianą layoutu.
- **Tymczasowy IPC do pomiarów** (usunąć po użyciu): `ShellIpc { target:
  "snax2.fittrack.debug" }` w `Panel.qml` z `dump()` chodzącym po
  `panel.loadedContent` — zwraca całe drzewo geometrii. id-y zadeklarowane w
  `content:` NIE są widoczne z zakresu roota (stąd wędrówka od `loadedContent`).
- **Testy jednostkowe `Model.js` poza QML** — `tests/model.test.js`
  (`node tests/model.test.js`): czysty JS z `Model.js` wyciąga się przez
  `new Function(src + ";return {…}")` i testuje edycję, limity, restore na
  wskazany indeks. 25 asercji, zero powiązań z QML — najszybsza weryfikacja
  logiki przy Fazie 4 (net kcal, średnie, migracja `goals`).
- **Klawiatura: fizyczna tak, wstrzykiwana nie.** Użytkownik potwierdził, że
  Esc i ↵ w panelu działają z prawdziwej klawiatury. `wtype`/`xdotool` nie
  docierają do panelu (Hyprland nie oddaje layer-surfaceowi fokusu klawiatury),
  więc zdalnie da się sterować tylko myszą → nie ma. Skutki: skrótów (`m/w/g`,
  `j/k`, `h/l`, Tab) i Esc/↵ NIE sprawdzę sam — sprawdzam je przez wywołanie
  tych samych handlerów (`moveCursor`, `activateCursor`, `shiftDay`) tymczasowym
  `ShellIpc` i przez harness offscreen, a przy klawiaturze zawsze proszę
  użytkownika o kliknięcie kilku klawiszy.
- **Tańszy probe na żywo niż `dump()`** — `ShellIpc { target:
  "snax2.fittrack.debug" }` z `state()` zwracającym `JSON.stringify({opened,
  view, editMeal, editWorkout, undoKind, panelH, meals, workouts})` oraz
  metodami `editFirstMeal()`, `showUndoChip()`. Stan + wysokość panelu wystarcza,
  żeby udowodnić otwarcie edytora (408→413) i chipa (+37 px, potem z powrotem
  po 5 s); geometrię drzewa zostaw dla zmian layoutu. **Usuń przed końcem fazy**
  i sprawdź `omarchy-shell snax2.fittrack.debug state` → „Target not found."
- **QML — pułapki potwierdzone pomiarami:**
  - pozycjoner pomija dziecko z `height == 0` i zostawia je w `y=0`; `Item` z samą
    `implicitHeight` dostaje wysokość z implicit i jest OK, ale `Item` z jawnym
    `height:` resolving do 0 znika z układu;
  - `StackLayout.implicitHeight` = max po stronach → panel stale najwyższej strony;
  - `PanelKeyCatcher` nie zjada kliknięć, więc `ButtonGroup` dostaje mysz;
    klawiatura w panelu: `cursorIndex` + `hovered(index, isHovered)` z
    `ButtonGroup` i `moveRequested`/`activateRequested`/`textKey` z catcher;
  - parę strzałek ‹ › przepisano z kitu dosłownie: `Commons.I18n.rightToLeft ? R : L`
    włożone w **oba** przyciski → oba rysują `‹` (zauważył użytkownik, nie agent).
    Ternarny RTL wybiera glyph dla *jednego* przycisku; dla drugiego musi być
    odwrócony (`? L : R`). Dowód na żywo: ten sam crop, przed naprawą OCR czyta
    `<`, po naprawie `>`. Pixel-diff dwóch cropów nie działa jako dowód, dopóki
    jeden z przycisków jest `enabled: false` (wygaszony glyph = inny bitmap);
    - `Item`-y (np. `Text`) mają `default property data` przyjmujące każdy `Item`,
    więc niezamknięty blok `Text {` połknie następny komponent i QML NIE
    zgłosi błędu — komponent zniknie z pozycjonera, a w drzewie zostaną dwie
    jego kopie. `omarchy plugin validate` też nie pomaga; widać to dopiero po
    liczbie linii i po geometrii;
  - `ElideRight` cicho zjada końcówki: jednolinijkowy `value / goal g · NN %`
    w kolumnie 1/3 panelu 470 px ucinał procent (OCR: `106 / 297 g · 3`).
    Projektować długość tekstu po **najgorszym** wartości z `LIMITS`
    (`2 000 / 2 000 g · 100 %` = 22 glify), nie po aktualnych danych;
  - goły `Color` w QML (import `qs.Commons` bez aliasu) wiążę się z typem
    koloru QtQuick, nie z singletonem palety — przypisanie daje ciche
    `Unable to assign [undefined] to QColor`; zawsze `Commons.Color.*` przez
    `import qs.Commons as Commons`;
  - stan pigułki baru da się testować bez myszy i klawiatury: `omarchy agent
    look plugin` tworzy NOWY instancję widgetu (czyta `data.json` z dysku),
    a żywy panel reaguje na podkładany plik przez watcher — trzy stany
    koloru weryfikuje się histogramem pikseli zrzutu;
  - ten Quickshell NIE eksportuje `DirView` ani `StdoutCollector`
    (`WARN scene: … is not a type` — QML łyka to ostrzeżeniem, a panel nie
    ładuje się w całości i znika jego IPC: `omarchy-shell <plugin> open`
    też „Target not found"). Listing plików: `Process` + `ls -1t`;
    odczyt stdout: `StdioCollector { waitForEnd: true; onStreamFinished: text }`
    (wzór z kitu `Commons/Style.qml`); `FileView` tego builda daje gwarancję
    tylko `text()`/`data()` — nazwę pliku brać ze ścieżki, nie z `name()`;
  - wiersz z animacją usunięcia żyje dalej po `height: 0` (to `Behavior`, nie
    `visible`), więc pozycjoner zamknie lukę, a `Repeater` dostanie nowy model
    dopiero po sygnale `remove` emitowanym przez `Timer` po `fadeMs`.

---

## 7. Poprawka 2026-12-08 — cicha utrata historii (średni priorytet)

**Objaw.** `Model.pruneDays` (Model.js 206–236) przy każdym odczycie `data.json`
wyrzucał dni starsze niż 120 dni. Panel zapisuje cały stan przy każdej zmianie
(`Panel.commit` → `dataFile.setText(Model.serialize(next))`, Panel.qml 466–470),
więc pierwsze logowanie po przekroczeniu progu utrwalało okrojoną historię —
użytkownik tracił ją nie „na żądanie", tylko przy okazji wpisywania obiadu.

**Rozwiązanie (oba warianty ze zgłoszenia naraz).**

- przy odczycie **nic nie znika**: dni poza oknem trafiają do `archive` w tym
  samym pliku (schemat **v3**: obok `days` pojawia się `archive`);
- **okno odczytu** `WINDOW_DAYS = 120` (zastąpiło `MAX_DAYS_KEPT`) ogranicza to,
  co trafia do liczenia: `weekStats`, `weekWeights`, `latestWeight`,
  `streakDays`, `bestStreakDays` i `frequentMeals` czytają tylko `days`, więc
  koszt nie rośnie z latami historii, a streak „najdłuższa seria" pozostaje
  liczony po oknie — inaczej rósłby sam, bo archiwum tylko dochodzi;
- **usunięcie staje się decyzją**: w karcie Cele jest trzeci przycisk
  (md-delete `F01B4`, `hoverColor: Commons.Color.urgent` jak przy czyszczeniu
  schowka), widoczny tylko gdy archiwum coś zawiera; uzbraja się 10 s dokładnie
  jak import. Zanim archiwum zostanie puste, panel pisze **pełną** kopię pliku do
  `~/Downloads/fittrack-archive-<data-HHmmss>.json` — to ten sam glob, który czyta
  import, więc odzyskanie to jeden klik (Import wybiera najnowszy).
  Czyszczenie dzieje się w `onSaved`, przy `onSaveFailed` nie znika nic.

**Migracja i odporność.** v1/v2 → v3 przy odczycie: stare dni przesiadują do
`archive` i są normalizowane tak samo jak zwykłe; `cloneData` kopiuje `archive`
(to było sedno błędu — zapis, który nie zabrał archiwum, skasowałby historię).
Ten sam dzień w obu mapach rozwiązuje się na korzyść `days`, a dzień, który
znów znalazł się w oknie, sam wraca z `archive` do `days`. Nazwa pliku kopii ma
godzinę, żeby dwie czystki tego samego dnia nie nadpisały sobie kopii.

**Stopka.** `footer.days` liczy okno, `footer.archived` dokleja archiwum:
„120 dni danych · 300 dni w archiwum · zapisano 21:10".

**Weryfikacja.** `node tests/model.test.js` → 108 przechodzi (17 nowych testów:
archiwizacja zamiast usuwania, zapis zachowuje `archive` i nie wpycha go z
powrotem do `days`, wykresy/presety/streaky nie zaglądają do archiwum, merge
duplikatów, samonaprawa, import zachowuje archiwum, `clearArchive` nie rusza
`days`); `omarchy plugin validate` — OK; `omarchy agent look plugin` — render
bez błędów QML, a w journalu (`Loader` w BarWidget tworzy Panel.qml od startu,
czyli reload przeładowuje cały panel) po każdej zmianie pliku tylko
`Local plugin changed`, żadnego `ERROR`; symulacja na kopii prawdziwego
`data.json` z doklejoną kartą sprzed 400 i 250 dni: 3 dni w oknie + 2 w
archiwum, po `withWater` + zapisie + odczycie nadal 3 + 2, w pliku `version: 3`.


## §8 — v1.2 (2026-12-11): modernizacja + nowe funkcje

Zgłoszenie: „unowocześnić, więcej funkcji, zmienić częstotliwość powiadomień o
wodzie". Przyczyna nękania: timer `fittrack-water-reminder.timer` miał
`OnCalendar=*-*-* 10..19:*:00` = **co minutę** (`systemd-analyze calendar`
potwierdził 12:06, 12:07, 12:08…), a nie co godzinę jak w komentarzu.

- **Przypomnienia w pluginie** zamiast systemd (timer wyłączony
  `systemctl --user disable --now`; unit i `~/.local/bin/fittrack-water-reminder`
  zostały na dysku, do usunięcia ręcznie). Decyzja czysta w
  `Model.waterReminderDecision` (okno godzin, interwał, tempo, 45 min ciszy po
  piciu, „nie dziś"), panel tylko odpytuje co minutę. Wysyła wyłącznie kopia
  panelu będąca liderem IPC (`ShellIpc.enabled`) — każdy monitor ma własną
  kopię. Gratulacje celów też tylko lider; pierwszy odczyt po starcie je
  „cicho odhacza", więc restart nie powtarza.
- **IPC** (własny `ShellIpc`, `manageIpc: false`): open/close/show/hide/toggle,
  `showView`, `addWater`, `muteWater`, `checkReminders`.
- **Schemat v4**: `settings`, `foods` (na 100 g), `day.lifts`, `day.waterAt`,
  `goals.trainingKcal/trainingCarbs`. Kolejność kluczy (kontrakt snapshotu
  purge'a): version, rev, goals, settings, foods, days, archive.
- **Produkty**: `BUILTIN_FOODS` + biblioteka użytkownika, wyszukiwanie bez
  polskich znaków (`foldText`), `mealFromFood` zaokrągla raz na wyniku.
- **Siła**: `LiftsCard.qml`, Epley e1RM, PR liczony „w chwili wpisu"
  (`dataBefore`), podwójna progresja 5–8.
- **Waga**: `weightAverages` (średnia krocząca 7 dni) w `WeightChart`.
- **Podsumowanie tygodnia**: niedziela ≥19:00, `settings.summarySent`.
- Poprawki przy okazji: glify powiadomień `"\U000F…"` → `"\u{F…}"` (QML JS nie
  zna `\U`, w powiadomieniu wychodził tekst „0F058C"); `GoalsBlock` przyjmuje
  `rows`/`values` (te same suwaki dla przypomnień).
- Pułapki z wdrożenia: właściwość `data` w komponencie nadpisuje listę dzieci
  `Item` (karta renderowała się pusta); `strings: strings` w elemencie wiąże
  się do własnej właściwości (stąd `root.translations`); hot-reload shella
  potrafi nie złapać zmian — `omarchy-restart-shell` pomaga.
- Testy: 116 → 184 (`node tests/model.test.js`).
- **Nie zrobione**: pełne rozbicie `Panel.qml` (nowe funkcje są w osobnych
  komponentach, stary kod został), pierścień kcal (świadomie odpuszczony w §3).
