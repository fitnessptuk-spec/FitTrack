**FitTrack — nutrition and training tracker for Omarchy**

A bar pill showing the day’s kcal count + a panel for: meals, macros, water, workouts, weight, streaks, goals (sliders), export/import and auto-backup. Plugin for Omarchy (Quickshell); the panel language follows the system language (pl/en). Zero dependencies beyond Omarchy itself.

**Installation (2 minutes)**

```bash
# 1. plugin into the plugins directory (the directory name is the plugin id — do not change it):
cp -r snax2.fittrack ~/.config/omarchy/plugins/

# 2. reload the shell:
omarchy restart shell

# 3. pill on the bar (or other --after / --section, see `omarchy bar --help`):
omarchy bar put snax2.fittrack --after omarchy.clock
```

Click the pill to open the panel. Right-click the pill to send a day summary as a notification. Data is stored in `~/.local/share/omarchy/plugins/snax2.fittrack/data.json` (auto-backup of the previous day in `data.json.bak`).

**Panel shortcuts:**  
`m` meal · `w` water · `g` weight · `j`/`k` change tab · `h`/`l` change days · `Tab` form fields · `Esc` close.

**Optional: water reminder**  
The script reads FitTrack data and once per hour (10:00–19:59) reminds you when the day is below the water goal. It is not part of the plugin:

```bash
install -m 0755 water-reminder/fittrack-water-reminder ~/.local/bin/
mkdir -p ~/.config/systemd/user
cp water-reminder/fittrack-water-reminder.{service,timer} ~/.config/systemd/user/
systemctl --user daemon-reload
systemctl --user enable --now fittrack-water-reminder.timer
```

Disable: `systemctl --user disable --now fittrack-water-reminder.timer`.

**Tests (optional)**  
```bash
node ~/.config/omarchy/plugins/snax2.fittrack/tests/model.test.js   # 91 assertions, pure JS
```

**Highlights**
- **Net kcal:** daily balance = eaten − burned; burning is calculated from workout minutes (fixed coefficient, “burned / min” slider in Goals).
- **Export/Import:** copy to `~/Downloads/fittrack-YYYY-MM-DD.json`; import = double-click the restore button (second click confirms overwrite).
- Your data is yours — the plugin sends nothing and downloads nothing.

Version 1.0.0 (2026-12-07). Author: SnaX.