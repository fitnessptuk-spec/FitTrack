# FitTrack — Omarchy plugin

Dumbbells on the bar + panel: meals, workouts, water, weight, macros, weekly summary, kcal trend, and day series. Works in Omarchy (Quickshell, Qt Quick).
The interface is in shell language — `pl` and `en` directories in `i18n/`.

Version: 1.1.0 (data schema **v3** — `days` + `archive`).

## Installation

1. Unzip to `~/.config/omarchy/plugins/` to create the directory `~/.config/omarchy/plugins/snax2.fittrack/` (the directory name must equal the `id` from `manifest.json`).

2. Enable the plugin:

```bash
omarchy plugin enable snax2.fittrack --section right
```

If the pill doesn't appear immediately: `omarchy-shell shell reloadPlugins`.
3. The data goes to `~/.local/share/omarchy/plugins/snax2.fittrack/data.json`,

and once a day, before the first save of the day, the panel creates `data.json.bak`.

If you want a custom prefix (e.g., `marek.fittrack`): change the directory name, `id` in `manifest.json`, `moduleName` and `ipcTarget` in `Panel.qml`, `moduleName` in `BarWidget.qml`, and the `dataDir` path in `Panel.qml`.

## Operation

- **left click** on the hantelek — panel; **right click** — notification with only numbers (without meal names);
- `j` / `k` or `↑` / `↓` — Today / Week / Goals pages, `Enter` or `Space`
opens the selected one;
- `h` / `l` or `←` / `→` — a day back / forward (the panel shows a week,
so a maximum of 6 days back);
- `m` / `w` / `g` — jumps directly to the meal / workout / weight form; `Tab`

walks around the form, `Enter` adds an entry;
- clicking on a row allows you to edit it (retaining the ID and time); a deleted row can be returned by pressing "Undo".

## Data: reading window and archive

- `days` — the last 120 days: these are used for charts, weeks, series, and quick add presets;

- `archive` — everything older, **stays in the same file**: reading and writing
do not delete anything;
- clearing the archive is a conscious decision — the third button on the Targets tab
(only visible when the archive contains something), armed with a second click in 10 seconds.
Before the archive disappears, the panel writes a **full** copy of the file to
`~/Downloads/fittrack-archive-<data-HHmm>.json`, and `Import` can
read it back (this is the same glob that imports);
- `Export` copies the current file to `~/Downloads/fittrack-<data>.json`,
`Import` loads the latest matching file — also after arming;
- the footer shows how many days are in the window, how many are in the archive, and when the save was made.

## Tests and checks

```bash
node tests/model.test.js # 108 model tests, without QML and without touching data
omarchy plugin validate <directory> # manifest and entry points
omarchy agent look plugin <directory> # render pills on the bar + QML errors
```

`PLAN.md` is the project notes (what's in the panel and why, errors made
in §6) — for those who want to dig into the code.