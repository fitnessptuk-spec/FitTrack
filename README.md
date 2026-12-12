# FitTrack — Omarchy plugin

A dumbbell on the bar plus a panel: meals, workouts, water, weight, macros, a
weekly summary, a kcal trend and day streaks. Runs on Omarchy (Quickshell, Qt
Quick). The interface follows the shell's language — `pl` and `en` catalogs
live in `i18n/`.

Version: 1.2.0 (data schema **v3** — `days` + `archive`).

## Installation

1. Unzip into `~/.config/omarchy/plugins/` so that the directory
   `~/.config/omarchy/plugins/snax2.fittrack/` exists (the directory name must
   equal the `id` in `manifest.json`).
2. Enable the plugin:

   ```bash
   omarchy plugin enable snax2.fittrack --section right
   ```

   If the pill does not show up right away: `omarchy-shell shell reloadPlugins`.
3. Data lives in `~/.local/share/omarchy/plugins/snax2.fittrack/data.json`.
   Once a day, before the first write of the day, the panel also makes
   `data.json.bak` — the file as it looked at the start of that day.

Want your own prefix (e.g. `marek.fittrack`)? Change the directory name, the
`id` in `manifest.json`, `moduleName` and `ipcTarget` in `Panel.qml`,
`moduleName` in `BarWidget.qml`, and the `dataDir` path in `Panel.qml`.

## Using it

- **left click** on the dumbbell — the panel; **right click** — a notification
  with just the numbers (no meal names);
- `j` / `k` or `↑` / `↓` — walk the Today / Week / Goals segments, `Enter` or
  `Space` opens the selected one;
- `h` / `l` or `←` / `→` — step the day back / forward (the panel shows a week,
  so at most 6 days back);
- `m` / `w` / `g` — jump straight into the meal / workout / weight form, so
  logging is two keys; `Tab` walks the form's fields, `Enter` adds the entry;
- clicking a row edits it in place (keeping its id and time); a removed row
  comes back through **Undo** (a 5 s chip).

## Water intake

- the **Today** page carries a water block: a glyph, today's intake against the
  goal in ml, quick chips **−250 / +250 / +500 ml**, and a thin animated
  progress bar;
- the daily goal is set on the **Goals** page (`Water (ml)`); a goal of `0`
  hides the block's progress and never notifies;
- reaching the goal fires a one-shot notification ("Water goal reached") — at
  most once per day, so later writes that day stay quiet;
- **reminders** (1.2) run inside the plugin, no systemd timer: only within the
  set hours (default 9–21), at most every N minutes (default 60), only when you
  are more than half a glass behind an even pace for the day, and never within
  45 minutes of the last drink. The notification carries **Open / +250 ml /
  Not today**; everything is set under **Goals → Reminders**;
- every tap is clamped to the valid range (0–20000 ml) and written to
  `data.json` like any other entry: a day's water survives restarts, lands in
  the daily backup, and is exported and imported with everything else.

## New in 1.2

- **Foods**: type 2+ letters in the meal name — suggestions come from your own
  library (starred) and a built-in list of basics. Pick one and enter only the
  grams; kcal and macros are computed. Your own foods (per 100 g) live under
  **Goals → My foods**; saving the same name updates it.
- **Strength** (Week page): exercise, kg, reps, sets. Recent-exercise chips fill
  the form with a **progression suggestion** (double progression 5–8 reps: after
  8 reps +2.5 kg / ~5 %, otherwise +1 rep), an e1RM (Epley) mini chart, **PR**
  marks and a record notification.
- **Training days**: a kcal and carbs bonus (Goals) applied on days with a
  workout or a lift; the hero says "training day".
- **Weight**: a 7-day moving-average tick on the chart and in its header.
- **Weekly summary** on Sunday from 19:00, once.
- **IPC**: `omarchy-shell snax2.fittrack showView week|today|goals`,
  `addWater 250`, `muteWater`, `checkReminders`.
- Data schema **v4**; older files migrate on read.

## Data: read window and archive

- `days` — the last 120 days: charts, weeks, streaks and quick-add presets all
  read from here;
- `archive` — everything older, **kept in the same file**: reading and writing
  never delete anything;
- emptying the archive is a deliberate decision — a third button on the Goals
  page (visible only while the archive holds something), armed by a second
  click within 10 s. Before the archive disappears, the panel writes a **full**
  copy of the file to `~/Downloads/fittrack-archive-<date-HHmmss>.json`, and
  `Import` can read it back (the same glob Import uses, so recovery is one
  click). The delete only goes through while the live dataset is still
  byte-identical to that copy and carries the same revision the first click
  armed — any change in between (a logged meal, a hand edit) aborts the
  operation and leaves the archive alone;
- `Export` copies the current file to `~/Downloads/fittrack-<date>.json`;
  `Import` reads the newest matching file — also after arming, and validated
  before it overwrites anything;
- the footer shows how many days are in the window, how many in the archive,
  and when the last save happened.

## Tests and checks

```bash
node tests/model.test.js               # 116 model tests, no QML, no touch of data
omarchy plugin validate <directory>    # manifest and entry points
omarchy agent look plugin <directory>  # renders the pill on a bar + QML errors
```

`PLAN.md` holds the design notes (what is in the panel and why, mistakes made
in §6) — for anyone willing to dig into the code. A Polish README is kept
alongside as `README.pl.md`.
