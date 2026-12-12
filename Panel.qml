import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

Panel {
  id: root
  moduleName: "snax2.fittrack"
  ipcTarget: "snax2.fittrack"
  // v4: this panel owns its IPC handler (open/close plus the water actions the
  // reminder's buttons call), and the handler doubles as the "one copy per
  // shell" token: every monitor builds its own panel, only the copy whose
  // handler is enabled sends notifications.
  manageIpc: false

  // Set by BarWidget.injectPanel so the panel anchors under its bar pill.
  property var anchorItem: null
  property var hostWidget: null
  readonly property var barIdentity: hostWidget || root

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }
  // Handed to child cards that take a `strings` property: inside such a card
  // the bare name `strings` would resolve to the card's own (null) property.
  readonly property var translations: strings





  // ---- state ----

  // Kept current so the day key, date label and week window roll over at
  // midnight without a shell restart. One 60s timer, negligible.
  property date now: new Date()
  Timer {
    interval: 60000
    running: true
    repeat: true
    onTriggered: {
      root.now = new Date()
      root.tickReminders()
    }
  }

  property var fitData: Model.emptyData()

  readonly property string todayKey: Model.dayKey(root.now)
  readonly property var todayDay: Model.dayAt(root.fitData, root.todayKey)
  readonly property var todayTotals: Model.dayTotals(root.todayDay, root.fitData.goals.burnPerMin)
  readonly property var week: Model.weekStats(root.fitData, root.todayKey, root.fitData.goals.burnPerMin)
  readonly property int streak: Model.streakDays(root.fitData, root.todayKey)
  // Longest run anywhere in the kept window, computed on read — see Model.js.
  readonly property int bestStreak: Model.bestStreakDays(root.fitData, root.todayKey)

  // ---- which day the panel is looking at (Faza 3) ----
  // 0 = today, 1 = yesterday, up to Model.DAY_NAV_MAX_OFFSET — a week back,
  // because that is all the panel can show: the meals list is one day, the
  // workouts and the weight chart are the last seven days. The Dziś page —
  // hero, macros, water, meals and both add-forms — follows selectedKey, so
  // back-dating a forgotten dinner never touches today. The bar pill and the
  // streak keep answering about the real today.
  property int dayOffset: 0

  readonly property string selectedKey: Model.shiftKey(root.todayKey, -root.dayOffset)
  readonly property var selectedDay: Model.dayAt(root.fitData, root.selectedKey)
  readonly property var selectedTotals: Model.dayTotals(root.selectedDay, root.fitData.goals.burnPerMin)
  // v4: the goals that apply to a day — base goals plus the training-day
  // bonus when that day has a workout or a lift. Everything that judges a day
  // reads these; the Cele sliders keep editing the base in fitData.goals.
  readonly property var todayGoals: Model.goalsFor(root.fitData.goals, root.todayDay)
  readonly property var selectedGoals: Model.goalsFor(root.fitData.goals, root.selectedDay)

  // Body-weight goal: 0 means unset, so every read of it is a comparison
  // against nothing rather than against 0 kg.
  readonly property bool hasWeightGoal: (root.fitData.goals.weightGoal || 0) > 0
  readonly property var latestWeight: Model.latestWeight(root.fitData, root.todayKey)
  // Signed distance from the latest logged weight to the goal; positive means
  // the scale is already above it.
  readonly property real weightToGoal: root.hasWeightGoal && root.latestWeight.weight !== null
    ? Math.round((root.latestWeight.weight - root.fitData.goals.weightGoal) * 10) / 10 : 0
  readonly property bool canGoBack: root.dayOffset < Model.DAY_NAV_MAX_OFFSET
  readonly property bool canGoForward: root.dayOffset > 0

  // h/l and the arrows walk this window: delta > 0 means "later".
  function shiftDay(delta) {
    var next = Model.clampDayOffset(root.dayOffset - delta)
    if (next === root.dayOffset) return
    root.dayOffset = next
    // The rows on screen belong to the day being left behind, so an open
    // inline editor goes with them. The undo chip is filtered by day instead
    // (canUndoMeals), so a Cofnij still works when the user steps back.
    root.cancelMealEdit()
    root.cancelWorkoutEdit()
  }

  // Date of the selected day, and the short badge that names how far back it
  // is: "dziś" / "wczoraj" / "3 dni temu". Kept next to the date so the day
  // being edited is never ambiguous.
  readonly property string selectedDate: Qt.formatDate(
    Model.parseDayKey(root.selectedKey) ? Model.parseDayKey(root.selectedKey) : root.now,
    "dddd, d MMMM")

  readonly property string selectedBadge: {
    if (root.dayOffset <= 0) return strings.t("dayNav.today")
    if (root.dayOffset === 1) return strings.t("dayNav.yesterday")
    return strings.t("dayNav.daysAgo").arg(root.fmt(root.dayOffset))
  }

  // The first card of the Dziś page is headed by the day it shows.
  readonly property string selectedCardTitle: {
    if (root.dayOffset <= 0) return strings.t("today.title")
    var date = Model.parseDayKey(root.selectedKey)
    if (!date) return strings.t("today.title")
    return Qt.formatDate(date, "dddd, d MMMM")
  }

  // ---- segment cursor (j / k, Up / Down) ----
  readonly property var segmentValues: ["today", "week", "goals"]
  property int segmentCursor: -1

  function moveSegmentCursor(dy) {
    var n = root.segmentValues.length
    var at = root.segmentCursor
    if (at < 0) at = root.segmentValues.indexOf(root.view)
    if (at < 0) at = 0
    root.segmentCursor = (at + dy + n) % n
  }

  function activateSegmentCursor() {
    if (root.segmentCursor < 0 || root.segmentCursor >= root.segmentValues.length) return
    root.view = root.segmentValues[root.segmentCursor]
  }

  // ---- quick-add presets (Faza 3) ----
  readonly property var presetMeals: Model.frequentMeals(root.fitData, 5)

  function addPresetMeal(preset) {
    if (!preset) return
    var meal = Model.makeMeal(preset.name, preset.kcal, preset.protein, preset.carbs,
      preset.fat, Model.nextTimeFor(root.fitData, root.selectedKey, root.nowTime()))
    if (!meal) {
      root.mealError = true
      mealErrorTimer.restart()
      return
    }
    commit(Model.withMeal(root.fitData, root.selectedKey, meal))
  }

  // ---- m / w / g: jump into a form ----
  // The deferral matters: the workout and weight fields live on another page,
  // and focus asked of an invisible item is dropped. Flipping `view` first and
  // focusing on the next tick lands the caret where the user is looking.
  function focusMealForm() {
    var content = panel.loadedContent
    if (!content) return
    root.view = "today"
    Qt.callLater(function() { content.mealNameField.forceActiveFocus() })
  }

  function focusWorkoutForm() {
    var content = panel.loadedContent
    if (!content) return
    root.view = "week"
    Qt.callLater(function() { content.workoutNameField.forceActiveFocus() })
  }

  function focusWeightForm() {
    var content = panel.loadedContent
    if (!content) return
    root.view = "week"
    Qt.callLater(function() { content.weightField.forceActiveFocus() })
  }

  // ---- view segments (Dziś / Tydzień / Cele) ----

  property string view: "today"

  // A half-typed editor does not survive a closed panel. The draft lives only in
  // memory, so reopening would show an editor sitting under the pointer with
  // values nobody typed any more; closing simply drops it.
  onOpenedChanged: if (!root.opened) {
    root.cancelMealEdit()
    root.cancelWorkoutEdit()
    // The cursor is a keyboard affordance; leaving it parked on a chip would
    // repaint a highlight nobody is holding.
    root.segmentCursor = -1
  }

  // ---- bar-facing ----

  // md-dumbbell (U+F01E6)
  readonly property string label: "󰇦"
  readonly property string barLabel: root.fmt(root.todayTotals.kcal)
  // The bar answers "how is today going" in net terms too: a training day
  // burns part of what was eaten, and that is the balance the goal is about.
  readonly property bool overGoal: root.todayGoals.kcal > 0 && root.todayTotals.net > root.todayGoals.kcal
  // Faza 6: the bar's pre-over state — the same 90 % threshold the hero's
  // progress bar uses (line with kcalFraction), keyed to today like the rest
  // of the pill, and read in net terms so a training day approaching its
  // balance lights up too.
  readonly property bool nearGoal: root.todayGoals.kcal > 0 && !root.overGoal
    && root.todayTotals.net >= 0.9 * root.todayGoals.kcal

  readonly property string tooltipText: {
    var goal = root.todayGoals.kcal
    var consumed = root.todayTotals.net
    if (goal <= 0) return strings.t("logged").arg(root.fmt(root.todayTotals.kcal))
    if (consumed > goal) return strings.t("over").arg(root.fmt(consumed - goal))
    return strings.t("remaining").arg(root.fmt(goal - consumed))
  }

  // ---- derived display data ----

  readonly property string barFont: root.bar ? root.bar.fontFamily : Style.font.family

  // The two-argument form on purpose: passing a QLocale into Qt.formatDate
  // throws "incompatible arguments" in this Quickshell build (and
  // QLocale.toString misformats), so the date follows the shell's startup
  // locale. root.now keeps it current across midnight.
  // Qt date tokens: "dddd" is the full weekday name ("EEEE" is a Java/.NET
  // token and renders literally — that was the "EEEE 5 December" bug).
  readonly property string todayDate: Qt.formatDate(root.now, "dddd, d MMMM")

  // The hero and its bar describe the day on screen; the bar pill (barLabel,
  // overGoal, tooltipText) keeps describing today.
  // The bar and the hero speak net (zjedzone − spalone); a net below zero just
  // leaves the bar empty instead of reading backwards.
  readonly property real kcalFraction: root.selectedGoals.kcal > 0
    ? Math.max(0, Math.min(root.selectedTotals.net / root.selectedGoals.kcal, 1)) : 0

  readonly property bool selectedOverGoal: root.selectedGoals.kcal > 0
    && root.selectedTotals.net > root.selectedGoals.kcal

  // Hero headline (plan §3.2.1): the big number is what is still left to eat;
  // the chip in the hero's trailing slot flips it to what has been eaten. Past
  // the goal the same pair reads the excess, so the plan's third state
  // (nadmiar) shows up on its own instead of as an option that is dead until
  // the user goes over. The bordered pill always carries the number the
  // headline is not.
  property string heroMetric: "left"

  readonly property bool heroHasGoal: root.selectedGoals.kcal > 0
  // kcal still available on the selected day, after the training burn.
  readonly property int kcalLeft: root.selectedGoals.kcal - root.selectedTotals.net

  readonly property string heroTitle: {
    var unit = " " + strings.t("kcalUnit")
    if (!root.heroHasGoal) return root.fmt(root.selectedTotals.kcal) + unit
    if (root.heroMetric === "eaten") return root.fmt(root.selectedTotals.kcal) + unit
    if (root.kcalLeft < 0) return "+" + root.fmt(-root.kcalLeft) + unit
    return root.fmt(root.kcalLeft) + unit
  }

  // The burned number is spelled out whenever the day has training, so the
  // net headline is never a mystery: 2034 kcal only happens because a session
  // took 270 out of the 937 eaten.
  readonly property string heroDetail: {
    var base = ""
    if (root.heroHasGoal) {
      if (root.heroMetric === "eaten")
        base = root.kcalLeft < 0
          ? strings.t("over").arg(root.fmt(-root.kcalLeft))
          : strings.t("remaining").arg(root.fmt(root.kcalLeft))
      else
        base = strings.t("logged").arg(root.fmt(root.selectedTotals.kcal))
    }
    if (root.selectedTotals.burned > 0) {
      var burn = strings.t("hero.burned").arg(root.fmt(root.selectedTotals.burned))
      return base === "" ? burn : base + "  ·  " + burn
    }
    return base
  }

  // The fire group shows the current streak, and adds the record only when it
  // is still ahead: "󰈸 1 / 30" reads as current / best, and the week page says
  // it in full words for anyone who has never seen the panel before.
  readonly property string streakText: {
    var current = strings.tn("streak.days", root.streak).arg(root.fmt(root.streak))
    return root.bestStreak > root.streak
      ? current + " / " + root.fmt(root.bestStreak) : current
  }

  function toggleHeroMetric() {
    root.heroMetric = root.heroMetric === "eaten" ? "left" : "eaten"
  }

  // The date — and the arrows that change it — live in the day row under the
  // hero, so the hero's small line carries only the goal.
  // On a training day with a bonus the goal line says so: "cel 3100 kcal ·
  // dzień treningowy", so a goal that moved by itself is never a mystery.
  readonly property string heroMeta: {
    if (root.selectedGoals.kcal <= 0) return ""
    var goal = strings.t("hero.goal").arg(root.fmt(root.selectedGoals.kcal))
    if (root.selectedGoals.training && (root.fitData.goals.trainingKcal > 0 || root.fitData.goals.trainingCarbs > 0))
      return goal + "  ·  " + strings.t("hero.trainingDay")
    return goal
  }

  readonly property var macroRows: [
    { label: strings.t("macro.protein"), value: root.selectedTotals.protein, goal: root.selectedGoals.protein },
    { label: strings.t("macro.carbs"), value: root.selectedTotals.carbs, goal: root.selectedGoals.carbs },
    { label: strings.t("macro.fat"), value: root.selectedTotals.fat, goal: root.selectedGoals.fat }
  ]

  // This week's workouts, newest day first, flattened for one list.
  readonly property var weekWorkouts: {
    var out = []
    var locale = Qt.locale(Commons.I18n.formatLocale)
    for (var i = root.week.days.length - 1; i >= 0; i--) {
      var entry = root.week.days[i]
      var date = Model.parseDayKey(entry.key)
      var dayLabel = date ? locale.standaloneDayName(date.getDay(), Locale.ShortFormat) : ""
      for (var j = 0; j < entry.workouts.length; j++) {
        var workout = entry.workouts[j]
        out.push({
          dayKey: entry.key,
          dayLabel: dayLabel,
          id: workout.id,
          name: workout.name,
          minutes: workout.minutes
        })
      }
    }
    return out
  }

  // This week's body weight, oldest first, with locale day labels.
  // Days of the kcal trend, newest label first is not wanted here: the chart
  // reads left to right like the weight chart, oldest first.
  readonly property var trendDays: {
    var locale = Qt.locale(Commons.I18n.formatLocale)
    var out = []
    for (var i = 0; i < root.week.days.length; i++) {
      var entry = root.week.days[i]
      var date = Model.parseDayKey(entry.key)
      out.push({
        key: entry.key,
        kcal: entry.kcal,
        net: entry.net,
        burned: entry.burned,
        hasFood: entry.meals > 0,
        dayLabel: date ? locale.standaloneDayName(date.getDay(), Locale.ShortFormat) : ""
      })
    }
    return out
  }

  readonly property var weekWeightDays: {
    var locale = Qt.locale(Commons.I18n.formatLocale)
    var out = []
    var weights = Model.weekWeights(root.fitData, root.todayKey)
    var averages = Model.weightAverages(root.fitData, root.todayKey, 7)
    for (var i = 0; i < weights.length; i++) {
      var date = Model.parseDayKey(weights[i].key)
      out.push({
        weight: weights[i].weight,
        avg: averages[i].avg,
        dayLabel: date ? locale.standaloneDayName(date.getDay(), Locale.ShortFormat) : ""
      })
    }
    return out
  }

  // ---- v4: lifts ----
  // This week's lifts, newest first, each marked when it beat every earlier
  // entry of its exercise (a PR at the time it was logged).
  readonly property var weekLifts: {
    var out = []
    var locale = Qt.locale(Commons.I18n.formatLocale)
    for (var i = root.week.days.length - 1; i >= 0; i--) {
      var key = root.week.days[i].key
      var day = Model.dayAt(root.fitData, key)
      var date = Model.parseDayKey(key)
      var dayLabel = date ? locale.standaloneDayName(date.getDay(), Locale.ShortFormat) : ""
      var lifts = day.lifts || []
      for (var j = lifts.length - 1; j >= 0; j--) {
        out.push({ dayKey: key, dayLabel: dayLabel, id: lifts[j].id, exercise: lifts[j].exercise,
          weight: lifts[j].weight, reps: lifts[j].reps, sets: lifts[j].sets,
          pr: Model.isLiftPR(Model.dataBefore(root.fitData, key, lifts[j].id), lifts[j]) })
      }
    }
    return out
  }

  property bool liftError: false
  Timer { id: liftErrorTimer; interval: 2600; onTriggered: root.liftError = false }

  function addLift(exercise, weight, reps, sets) {
    var lift = Model.makeLift(exercise, weight, reps, sets,
      Model.nextTimeFor(root.fitData, root.selectedKey, root.nowTime()))
    if (!lift) {
      root.liftError = true
      liftErrorTimer.restart()
      return
    }
    var next = Model.withLift(root.fitData, root.selectedKey, lift)
    commit(next)
    var content = panel.loadedContent
    if (content && content.liftsCard) content.liftsCard.clearNumbers()
    if (Model.isLiftPR(next, lift) && root.isLeader)
      root.notify(strings.t("notify.pr.title"),
        strings.t("notify.pr.body").arg(lift.exercise)
          .arg(Commons.I18n.formatNumber(lift.weight, lift.weight % 1 === 0 ? 0 : 1))
          .arg(root.fmt(lift.reps))
          .arg(Commons.I18n.formatNumber(Model.estimate1RM(lift.weight, lift.reps), 1)))
  }

  function removeLift(dayKey, entryId) {
    var day = Model.dayAt(root.fitData, dayKey)
    var index = entryIndex(day.lifts || [], entryId)
    if (index < 0) return
    root.lastRemoved = { kind: "lifts", dayKey: dayKey, entry: day.lifts[index], index: index }
    undoTimer.restart()
    commit(Model.withoutLift(root.fitData, dayKey, entryId))
  }
  readonly property bool canUndoLifts: root.lastRemoved !== null && root.lastRemoved.kind === "lifts"

  // ---- v4: food library + meal-form search ----
  property bool foodError: false
  Timer { id: foodErrorTimer; interval: 2600; onTriggered: root.foodError = false }

  function saveFood(values) {
    var next = Model.withFood(root.fitData, values)
    if (next === root.fitData) {
      root.foodError = true
      foodErrorTimer.restart()
      return
    }
    commit(next)
    var content = panel.loadedContent
    if (content && content.foodsCard) content.foodsCard.clear()
  }

  function removeFood(foodId) {
    commit(Model.withoutFood(root.fitData, foodId))
  }

  // What the meal name field holds, and the food picked from the suggestions.
  // A picked food swaps the kcal/macro fields for one grams field.
  property string mealQuery: ""
  property var pickedFood: null
  property string mealGrams: ""
  readonly property var foodMatches: root.pickedFood !== null ? []
    : Model.searchFoods(root.fitData, root.mealQuery, 5)
  readonly property var pickedPreview: root.pickedFood !== null
    ? Model.mealFromFood(root.pickedFood, root.mealGrams, "") : null

  function pickFood(food) {
    var content = panel.loadedContent
    if (!content || !food) return
    root.pickedFood = food
    content.mealNameField.text = food.name
    root.mealQuery = food.name
    Qt.callLater(function() {
      content.mealGramsField.forceActiveFocus()
      content.mealGramsField.selectAll()
    })
  }

  function clearPickedFood() {
    root.pickedFood = null
    root.mealGrams = ""
    var content = panel.loadedContent
    if (content) content.mealGramsField.text = ""
  }

  function nowTime() {
    return Qt.formatTime(new Date(), "HH:mm")
  }

  function fmt(value) {
    return Commons.I18n.formatNumber(value)
  }

  function fmt1(value) {
    return Commons.I18n.formatNumber(value, 1)
  }

  // "+1,1" / "-0,4" — the sign is what makes "do celu: 1,1 kg" readable at a
  // glance, so it is written here instead of relying on the locale's minus.
  readonly property string weightToGoalText: {
    var v = root.weightToGoal
    var text = root.fmt1(Math.abs(v))
    if (v > 0) return "+" + text
    if (v < 0) return "-" + text
    return text
  }

  // ---- form feedback ----

  property bool mealError: false
  property bool workoutError: false
  property bool weightError: false

  Timer { id: mealErrorTimer; interval: 2600; onTriggered: root.mealError = false }
  Timer { id: workoutErrorTimer; interval: 2600; onTriggered: root.workoutError = false }
  Timer { id: weightErrorTimer; interval: 2600; onTriggered: root.weightError = false }

  // ---- entry editing and undo (Faza 2) ----

  // Which row is in its inline editor, and the values typed so far. Both live
  // here rather than in the row: a commit rebuilds the Repeater delegates, and a
  // rebuilt delegate must come back with the same draft and the focus (the
  // tailscale panel's rename works the same way).
  property string editingMealId: ""
  property var mealDraft: null
  property string editingWorkoutId: ""
  property var workoutDraft: null

  // One undoable removal: the entry, the day it lived on and its index, so
  // "Cofnij" puts it back where it was instead of at the end of the list.
  property var lastRemoved: null
  Timer { id: undoTimer; interval: 5000; onTriggered: root.lastRemoved = null }

  // The chip sits under the meals list of the day being shown, so a removal
  // from another day must not offer to undo under a list it did not come from.
  readonly property bool canUndoMeals: root.lastRemoved !== null
    && root.lastRemoved.kind === "meals" && root.lastRemoved.dayKey === root.selectedKey
  readonly property bool canUndoWorkouts: root.lastRemoved !== null && root.lastRemoved.kind === "workouts"

  // The name is optional in an entry, so the chip falls back to the field's
  // placeholder instead of reading "Removed ".
  function removedLabel() {
    var rec = root.lastRemoved
    if (!rec || !rec.entry) return ""
    var name = String(rec.entry.name || rec.entry.exercise || "")
    if (name !== "") return name
    return strings.t(rec.kind === "meals" ? "meal.namePlaceholder" : "workout.namePlaceholder")
  }

  // ---- persistence ----

  readonly property string dataDir: Quickshell.env("HOME") + "/.local/share/omarchy/plugins/snax2.fittrack"
  readonly property string dataPath: root.dataDir + "/data.json"

  // One-shot: make sure the state directory exists before the first write.
  Process {
    id: ensureDirProc
    command: ["mkdir", "-p", root.dataDir]
    running: true
  }

  FileView {
    id: dataFile
    path: root.dataPath
    watchChanges: true
    atomicWrites: true
    printErrors: false
    onLoaded: {
      root.fitData = Model.parseData(text())
      root.refreshMtime()
      // The leader hears writes made by another monitor's copy through the
      // watcher. The very first load only records what is already reached, so
      // a shell restart does not congratulate again.
      root.checkMilestones(root.fitData, !root.firstLoadDone)
      root.firstLoadDone = true
    }
    onLoadFailed: root.fitData = Model.emptyData()
    onFileChanged: reload()
  }

  // Footer's "saved HH:MM". This FileView build does not expose the file's
  // mtime, so: `stat` once per load (the truth on restart) and a memory stamp
  // on every commit (instant for the session).
  property string lastSavedTime: ""
  property int footerDays: Model.dayCount(root.fitData)
  // History the charts do not cover but the file still keeps (see Model.js).
  property int archivedDays: Model.archiveCount(root.fitData)
  readonly property string footerText: {
    var parts = []
    if (root.footerDays > 0)
      parts.push(strings.tn("footer.days", root.footerDays).arg(root.fmt(root.footerDays)))
    if (root.archivedDays > 0)
      parts.push(strings.tn("footer.archived", root.archivedDays).arg(root.fmt(root.archivedDays)))
    if (root.lastSavedTime !== "")
      parts.push(strings.t("footer.saved").arg(root.lastSavedTime))
    parts.join("  ·  ")
  }
  Process {
    id: mtimeProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var t = text.trim() // "2026-12-07 05:44:12.34 +0100"
        if (t.length >= 16) root.lastSavedTime = t.substring(11, 16)
      }
    }
  }
  function refreshMtime() {
    mtimeProc.command = ["stat", "-c", "%y", root.dataPath]
    mtimeProc.running = true
  }
  function stampSaved() { root.lastSavedTime = Qt.formatTime(root.now, "HH:mm") }

  // Every mutation goes through here: update memory first so the UI is
  // instant, then write the file. The watcher (or the delayed reload) runs
  // the parse again, which is idempotent.
  function commit(next) {
    root.backupBeforeWrite()
    // Every write advances the revision. It is the identity the purge's
    // snapshot gate compares against and what the arm/purged messages show,
    // so it must advance on every path through commit — including imports,
    // whose own file may carry any revision or none.
    next.rev = (root.fitData && typeof root.fitData.rev === "number")
      ? root.fitData.rev + 1 : 1
    root.fitData = next
    dataFile.setText(Model.serialize(next))
    Qt.callLater(function() { dataFile.reload() })
    root.stampSaved()
    root.checkMilestones(next)
  }

  // ---- Faza 5: auto-backup (rotate 1) ----
  // The first write of a day copies the file as it was BEFORE that write: one
  // bad day of logging (or a bad import) can be rolled back to how the data
  // looked at the start of the day. One generation, one file, no cron.
  property string lastBackupDay: ""

  FileView {
    id: backupFile
    path: root.dataPath + ".bak"
    watchChanges: false
    atomicWrites: true
    printErrors: false
  }

  function backupSnapshot() {
    var snapshot = dataFile.text()
    if (snapshot === null || snapshot === undefined || snapshot === "") return
    backupFile.setText(snapshot)
  }
  function backupBeforeWrite() {
    if (root.lastBackupDay === root.todayKey) return
    root.lastBackupDay = root.todayKey
    backupSnapshot()
  }

  // ---- Faza 5: eksport / import ----
  readonly property string downloadsDir: Quickshell.env("HOME") + "/Downloads"
  readonly property string exportName: "fittrack-" + root.todayKey + ".json"
  readonly property string exportPath: root.downloadsDir + "/" + root.exportName

  Process {
    id: ensureDownloadsProc
    command: ["mkdir", "-p", root.downloadsDir]
    running: true
  }

  // One status line under the two buttons, cleared on a timer so a stale
  // message never masquerades as fresh when the Cele page opens again.
  property string dataStatusMsg: ""
  property bool dataStatusBad: false
  Timer {
    id: statusTimer
    interval: 8000
    onTriggered: { root.dataStatusMsg = ""; root.dataStatusBad = false }
  }
  // `pluralCount` asks for a plural form (strings.tn) instead of the plain one:
  // the archive messages count days and Polish needs the right form. `arg2`
  // fills the second placeholder (the purge messages carry a revision next to
  // the day count or the copy's name).
  function setStatus(key, arg, bad, pluralCount, arg2) {
    var msg = pluralCount === undefined || pluralCount === null
      ? strings.t(key)
      : strings.tn(key, pluralCount)
    if (arg !== undefined && arg !== null && arg !== "") msg = msg.arg(arg)
    if (arg2 !== undefined && arg2 !== null && arg2 !== "") msg = msg.arg(arg2)
    root.dataStatusMsg = msg
    root.dataStatusBad = bad === true
    statusTimer.restart()
  }

  // Export = byte-for-byte copy of the file. commit() keeps the file in step
  // with memory, so a copy cannot drift from what the user actually has.
  Process {
    id: exportProc
    onExited: function(code) {
      if (code === 0) root.setStatus("data.exported", root.exportName)
      else root.setStatus("data.exportFail", "", true)
    }
  }
  function exportNow() {
    exportProc.command = ["cp", root.dataPath, root.exportPath]
    exportProc.running = true
  }

  // Import source: the newest fittrack-*.json in Downloads. This Quickshell
  // build has no DirView type, so listing goes through `ls -1t` (newest
  // first); the shell glob keeps the path quoting in one place ($0). The kit
  // pattern for reading output is StdioCollector + waitForEnd + the finished
  // stream, not exitCode-then-read.
  Process {
    id: listProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var candidate = text.trim()
        if (candidate === "") {
          root.setStatus("data.importNone", "", true)
          return
        }
        importFile.path = candidate
        Qt.callLater(function() { importFile.reload() })
      }
    }
  }

  // Two-click import: first click reads + validates (parseData is forgiving,
  // which is wrong for an explicit import, hence Model.validateImport),
  // second click overwrites. The parsed candidate lives in memory, so the
  // overwrite never re-reads a file that may have changed between clicks.
  // The arm expires after 10 s — an old confirmation click must not be able
  // to wipe data later.
  property var pendingImport: null
  Timer {
    id: armTimer
    interval: 10000
    onTriggered: {
      if (root.pendingImport === null) return
      root.pendingImport = null
      root.setStatus("data.importTimeout", "", true)
    }
  }

  FileView {
    id: importFile
    path: ""
    watchChanges: false
    printErrors: false
    onLoaded: {
      var parsed = Model.validateImport(text())
      if (parsed === null) {
        root.pendingImport = null
        root.setStatus("data.importFail", "", true)
        return
      }
      root.pendingImport = parsed
      armTimer.restart()
      // This FileView build does not promise name()/displayName(); the path
      // is ours, so the basename is trivial.
      root.setStatus("data.importArm", importFile.path.split("/").pop())
    }
    onLoadFailed: {
      // path "" at start-up never loads; that must not paint an error chip.
      if (importFile.path === "") return
      root.setStatus("data.importFail", "", true)
    }
  }

  function importClicked() {
    if (root.pendingImport !== null) {
      var data = root.pendingImport
      root.pendingImport = null
      armTimer.stop()
      backupSnapshot() // rotate-1 bak becomes the pre-import state
      root.commit(data)
      root.setStatus("data.imported", root.fmt(Model.dayCount(data)))
      return
    }
    // Listing is async; listProc.onExited feeds the candidate to importFile
    // (or reports "none").
    listProc.command = ["sh", "-c", "ls -1t -d \"$0\"/fittrack-*.json 2>/dev/null | head -1", root.downloadsDir]
    listProc.running = true
  }

  // ---- archive: history is kept, deleting it is a decision ----
  // Model.js moves days older than the read window into `archive` inside the
  // same file, so a read followed by a write can no longer quietly delete them
  // (the old `pruneDays` dropped them on load, and the next commit made it
  // permanent). Emptying the archive stays possible but deliberate: the button
  // arms for 10 s like the import does, and the purge first writes a full copy
  // of the file to ~/Downloads under the fittrack-*.json glob — so Import, one
  // click, puts the archived days back. The delete then only completes while
  // the live dataset is still byte-identical to that copy: a change in between
  // (a logged meal, a watcher reload of a hand edit) aborts it and keeps
  // everything — see Model.matchesSnapshot.
  property bool pendingPurge: false
  // The revision the arm stamped ties the confirmation to one dataset.
  property int pendingPurgeRev: -1
  // A confirmed write in flight. Its name, path and byte-exact snapshot are
  // owned by that one write: the arm window (purgeTimer) never touches them,
  // and no new arm/confirm is accepted until the write reports back. Without
  // that, a timeout could clear the state mid-write, a later confirmation
  // could install its own snapshot, and the first write's late onSaved would
  // purge against a copy that is not on disk yet.
  property bool purgeWriteInFlight: false
  property string inFlightDumpName: ""
  property string inFlightDumpPath: ""
  property string inFlightSnapshotText: ""
  // Stamp of the last recovery file and how many were written in that second,
  // so two writes in one second still get distinct files.
  property string lastDumpStamp: ""
  property int lastDumpSeq: 0
  Timer {
    id: purgeTimer
    interval: 10000
    onTriggered: {
      // Only the unconfirmed arm expires; a confirmed write is finished by
      // its own onSaved / onSaveFailed.
      if (!root.pendingPurge || root.purgeWriteInFlight) return
      root.clearPendingPurge()
      root.setStatus("data.purgeTimeout", "", true)
    }
  }
  function clearPendingPurge() {
    root.pendingPurge = false
    root.pendingPurgeRev = -1
    purgeTimer.stop()
  }
  function finishPurgeWrite() {
    root.purgeWriteInFlight = false
    root.inFlightDumpName = ""
    root.inFlightDumpPath = ""
    root.inFlightSnapshotText = ""
  }
  // Unique recovery file name. Built from the date parts, not Qt.formatDate,
  // so it stays ASCII in every locale; seconds plus a per-second sequence
  // keep two writes from ever replacing each other's copy.
  function nextDumpName() {
    var when = new Date()
    function two(n) { var t = String(n); return t.length < 2 ? "0" + t : t }
    var stamp = Model.dayKey(when) + "-"
      + two(when.getHours()) + two(when.getMinutes()) + two(when.getSeconds())
    if (stamp === root.lastDumpStamp) {
      root.lastDumpSeq++
    } else {
      root.lastDumpStamp = stamp
      root.lastDumpSeq = 1
    }
    var suffix = root.lastDumpSeq > 1 ? "-" + root.lastDumpSeq : ""
    return "fittrack-archive-" + stamp + suffix + ".json"
  }

  // The copy is written from memory through its own FileView (same pattern as
  // the daily .bak) instead of `cp`: a `cp` would race the write that follows
  // and could dump the already-purged file.
  FileView {
    id: archiveDumpFile
    path: ""
    watchChanges: false
    atomicWrites: true
    printErrors: false
    // The archive is emptied only once the copy is provably on disk AND the
    // live dataset is still identical to it — an unwritable ~/Downloads must
    // turn the click into an error, not a deletion, and a dataset that moved
    // while the copy was being written must abort, not purge.
    onSaved: {
      if (!root.purgeWriteInFlight || archiveDumpFile.path !== root.inFlightDumpPath) return
      var name = root.inFlightDumpName
      var snapshot = root.inFlightSnapshotText
      root.finishPurgeWrite()
      if (!Model.matchesSnapshot(root.fitData, snapshot)) {
        root.setStatus("data.purgeAborted", "", true)
        return
      }
      root.commit(Model.clearArchive(root.fitData))
      root.setStatus("data.purged", name)
    }
    onSaveFailed: {
      if (!root.purgeWriteInFlight || archiveDumpFile.path !== root.inFlightDumpPath) return
      root.finishPurgeWrite()
      root.setStatus("data.purgeFail", "", true)
    }
  }

  function purgeArchiveClicked() {
    if (root.archivedDays === 0) return
    // One write at a time: clicks while the copy is being saved are ignored,
    // so they can neither arm nor replace the in-flight snapshot.
    if (root.purgeWriteInFlight) return
    var rev = (root.fitData && typeof root.fitData.rev === "number") ? root.fitData.rev : 0
    if (!root.pendingPurge) {
      root.pendingPurge = true
      // The arm stamps the revision the user is about to confirm against.
      root.pendingPurgeRev = rev
      purgeTimer.restart()
      root.setStatus("data.purgeArm", root.fmt(root.archivedDays), false, root.archivedDays)
      return
    }
    // Confirm: if the dataset moved since the arm (a logged meal, a hand
    // edit), the confirmation the user saw is stale — abort; the next click
    // arms fresh against the current state.
    if (rev !== root.pendingPurgeRev) {
      root.clearPendingPurge()
      root.setStatus("data.purgeStale", "", true)
      return
    }
    // The confirmation landed inside the window: the arm is consumed and the
    // write now owns the operation until onSaved / onSaveFailed.
    root.clearPendingPurge()
    // The newest file is also what Import picks, so recovery is one click.
    var name = root.nextDumpName()
    root.inFlightDumpName = name
    root.inFlightDumpPath = root.downloadsDir + "/" + name
    // The snapshot is the byte-exact copy about to be written; onSaved
    // compares the live dataset against it before emptying the archive.
    root.inFlightSnapshotText = Model.serialize(root.fitData)
    root.purgeWriteInFlight = true
    archiveDumpFile.path = root.inFlightDumpPath
    archiveDumpFile.setText(root.inFlightSnapshotText)
  }


  // ---- v4: IPC ----
  // omarchy-shell snax2.fittrack addWater 250 · muteWater · open
  ShellIpc {
    id: ipc
    target: "snax2.fittrack"

    function open(): void { root.open() }
    function close(): void { root.close() }
    function show(): void { root.open() }
    function hide(): void { root.close() }
    function toggle(): void { root.toggle() }
    // Open straight on a page: today | week | goals (bindable to a hotkey).
    function showView(name: string): void {
      if (root.segmentValues.indexOf(name) < 0) return
      root.view = name
      root.open()
    }
    function addWater(ml: string): void { root.addWaterToday(Number(ml)) }
    function muteWater(): void { root.mutedWaterDay = root.todayKey }
    function checkReminders(): void { root.tickReminders(true) }
  }

  // Only the copy that answers IPC is the one speaking; the others stay quiet.
  readonly property bool isLeader: ipc.enabled

  // ---- v4: water reminder ----
  // Decided by Model.waterReminderDecision every minute: inside the window,
  // below the goal, behind the even pace, not right after a drink, and at most
  // once per `waterEvery` minutes. The clock starts at shell start, so a
  // restart does not fire a reminder straight away.
  property real lastWaterReminderMs: Date.now()
  property string mutedWaterDay: ""

  function addWaterToday(ml) {
    var delta = Math.round(Number(ml) || 0)
    if (delta <= 0 || delta > 2000) return
    var current = root.todayDay.water || 0
    var next = Math.min(current + delta, Model.LIMITS.waterMax)
    if (next === current) return
    commit(Model.withWater(root.fitData, root.todayKey, next, root.nowTime()))
  }

  function tickReminders(force) {
    if (!root.isLeader) return
    var now = new Date()
    var decision = Model.waterReminderDecision(root.fitData, now,
      force === true ? 0 : root.lastWaterReminderMs, root.mutedWaterDay)
    if (decision.remind) {
      root.lastWaterReminderMs = now.getTime()
      root.sendWaterReminder(decision)
    }
    if (Model.summaryDue(root.fitData, now)) root.sendWeeklySummary(now)
  }

  function sendWaterReminder(d) {
    var step = Model.LIMITS.waterStep
    // md-water (U+F058C). Clicking the card opens the panel; the two buttons
    // log a glass or mute the rest of the day. All words are our own literals.
    Util.execArgv(["omarchy-notification-send", "-g", "\u{F058C}",
      strings.t("remind.water.title"),
      strings.t("remind.water.body").arg(root.fmt(d.water)).arg(root.fmt(d.goal)).arg(root.fmt(d.behind)),
      "--action", strings.t("remind.water.open"), "omarchy-shell", "-q", "snax2.fittrack", "open",
      "--action", "+" + root.fmt(step) + " ml", "omarchy-shell", "-q", "snax2.fittrack", "addWater", String(step),
      "--action", strings.t("remind.water.mute"), "omarchy-shell", "-q", "snax2.fittrack", "muteWater"])
  }

  // ---- v4: weekly summary (Sunday from 19:00, once) ----
  function sendWeeklySummary(now) {
    var sum = Model.weeklySummary(root.fitData, root.todayKey)
    var lines = []
    if (sum.foodDays > 0)
      lines.push(strings.t("summary.food").arg(root.fmt(sum.avgKcal)).arg(root.fmt(sum.avgProtein))
        .arg(root.fmt(sum.onTarget)).arg(root.fmt(sum.foodDays)))
    lines.push(strings.tn("summary.training", sum.sessions).arg(root.fmt(sum.sessions)).arg(root.fmt(sum.lifts)))
    if (sum.weightNow !== null)
      lines.push(sum.weightDelta === null
        ? strings.t("summary.weight").arg(root.fmt1(sum.weightNow))
        : strings.t("summary.weightDelta").arg(root.fmt1(sum.weightNow))
            .arg((sum.weightDelta > 0 ? "+" : "") + root.fmt1(sum.weightDelta)))
    lines.push(strings.t("summary.water").arg(root.fmt(sum.waterDays)))
    var settings = Object.assign({}, root.fitData.settings)
    settings.summarySent = Model.dayKey(now)
    commit(Model.withSettings(root.fitData, settings))
    root.notify(strings.t("summary.title"), lines.join("\n"))
  }

  function setSetting(key, value) {
    var settings = Object.assign({}, root.fitData.settings)
    settings[key] = value
    commit(Model.withSettings(root.fitData, settings))
  }

  // One-shot congratulations. Keyed by day and fired from memory, so reaching
  // the goal once does not send a message on every later write that day; a
  // shell restart may repeat the greeting once, which is cheaper than storing
  // notification flags inside the user's data.
  property string notifiedKcalDay: ""
  property string notifiedWaterDay: ""

  function notify(headline, body) {
    // md-dumbbell (U+F01E6) as the notification's glyph
    Util.execArgv(["omarchy-notification-send", "-g", "\u{F01E6}", headline, body])
  }

  property bool firstLoadDone: false

  function checkMilestones(data, silent) {
    if (!root.isLeader) return
    var key = root.todayKey
    if (data === null || data === undefined) return
    var day = Model.dayAt(data, key)
    var totals = Model.dayTotals(day, data.goals.burnPerMin)
    var dayGoals = Model.goalsFor(data.goals, day)
    if (dayGoals.kcal > 0 && totals.net >= dayGoals.kcal && root.notifiedKcalDay !== key) {
      root.notifiedKcalDay = key
      if (silent !== true) root.notify(strings.t("notify.kcal.title"),
        strings.t("notify.kcal.body")
          .arg(root.fmt(totals.kcal)).arg(root.fmt(totals.net)).arg(root.fmt(dayGoals.kcal)))
    }
    var waterGoal = data.goals.water || 0
    if (waterGoal > 0 && (day.water || 0) >= waterGoal && root.notifiedWaterDay !== key) {
      root.notifiedWaterDay = key
      if (silent !== true) root.notify(strings.t("notify.water.title"),
        strings.t("notify.water.body").arg(root.fmt(day.water || 0)))
    }
  }

  function addMeal() {
    var content = panel.loadedContent
    if (!content) return
    // v4: a picked product + grams is the whole meal.
    if (root.pickedFood !== null) {
      var portion = Model.mealFromFood(root.pickedFood, content.mealGramsField.text,
        Model.nextTimeFor(root.fitData, root.selectedKey, root.nowTime()))
      if (!portion) {
        root.mealError = true
        mealErrorTimer.restart()
        content.mealGramsField.forceActiveFocus()
        return
      }
      commit(Model.withMeal(root.fitData, root.selectedKey, portion))
      root.clearPickedFood()
      content.mealNameField.text = ""
      root.mealQuery = ""
      content.mealNameField.forceActiveFocus()
      return
    }
    // A known product name with no numbers typed: pick it and ask for grams
    // instead of complaining that there is nothing to save.
    if (content.mealKcalField.text === "" && content.mealProteinField.text === ""
        && content.mealCarbsField.text === "" && content.mealFatField.text === "") {
      var known = Model.findFood(root.fitData, content.mealNameField.text)
      if (known) {
        root.pickFood(known)
        return
      }
    }
    var meal = Model.makeMeal(
      content.mealNameField.text, content.mealKcalField.text,
      content.mealProteinField.text, content.mealCarbsField.text,
      content.mealFatField.text,
      // An hour after the last entry of that day when the day already has
      // some: logging a whole evening in a row should not stamp every dish at
      // the minute it happened to be typed.
      Model.nextTimeFor(root.fitData, root.selectedKey, root.nowTime()))
    if (!meal) {
      root.mealError = true
      mealErrorTimer.restart()
      return
    }
    commit(Model.withMeal(root.fitData, root.selectedKey, meal))
    content.mealNameField.text = ""
    content.mealKcalField.text = ""
    content.mealProteinField.text = ""
    content.mealCarbsField.text = ""
    content.mealFatField.text = ""
    content.mealNameField.forceActiveFocus()
  }

  function addWorkout() {
    var content = panel.loadedContent
    if (!content) return
    var workout = Model.makeWorkout(
      content.workoutNameField.text, content.workoutMinutesField.text,
      Model.nextTimeFor(root.fitData, root.selectedKey, root.nowTime()))
    if (!workout) {
      root.workoutError = true
      workoutErrorTimer.restart()
      return
    }
    commit(Model.withWorkout(root.fitData, root.selectedKey, workout))
    content.workoutNameField.text = ""
    content.workoutMinutesField.text = ""
    content.workoutNameField.forceActiveFocus()
  }

  function findMeal(dayKey, entryId) {
    var meals = Model.dayAt(root.fitData, dayKey).meals
    for (var i = 0; i < meals.length; i++) if (meals[i].id === entryId) return meals[i]
    return null
  }

  function findWorkout(dayKey, entryId) {
    var workouts = Model.dayAt(root.fitData, dayKey).workouts
    for (var i = 0; i < workouts.length; i++) if (workouts[i].id === entryId) return workouts[i]
    return null
  }

  function entryIndex(list, entryId) {
    for (var i = 0; i < list.length; i++) if (list[i].id === entryId) return i
    return -1
  }

  function removeMeal(entryId) {
    var day = Model.dayAt(root.fitData, root.selectedKey)
    var index = entryIndex(day.meals, entryId)
    if (index < 0) return
    root.lastRemoved = { kind: "meals", dayKey: root.selectedKey, entry: day.meals[index], index: index }
    undoTimer.restart()
    commit(Model.withoutMeal(root.fitData, root.selectedKey, entryId))
  }

  // The workout list covers the whole week, so removal — and the undo — has to
  // address the day the entry actually sits on, not today.
  function removeWorkout(dayKey, entryId) {
    var day = Model.dayAt(root.fitData, dayKey)
    var index = entryIndex(day.workouts, entryId)
    if (index < 0) return
    root.lastRemoved = { kind: "workouts", dayKey: dayKey, entry: day.workouts[index], index: index }
    undoTimer.restart()
    commit(Model.withoutWorkout(root.fitData, dayKey, entryId))
  }

  function undoRemove() {
    var rec = root.lastRemoved
    if (!rec || !rec.entry) return
    undoTimer.stop()
    root.lastRemoved = null
    if (rec.kind === "meals")
      commit(Model.withMealRestored(root.fitData, rec.dayKey, rec.entry, rec.index))
    else if (rec.kind === "lifts")
      commit(Model.withLiftRestored(root.fitData, rec.dayKey, rec.entry, rec.index))
    else
      commit(Model.withWorkoutRestored(root.fitData, rec.dayKey, rec.entry, rec.index))
  }

  function editMealRow(entryId) {
    root.editingWorkoutId = ""
    root.workoutDraft = null
    root.editingMealId = entryId
    root.mealDraft = null
  }

  function cancelMealEdit() {
    root.editingMealId = ""
    root.mealDraft = null
  }

  // An edit that leaves no number at all keeps the editor open and flags the
  // card: the old values are still on disk, nothing was destroyed.
  function saveMealEdit(entryId, values) {
    var existing = findMeal(root.selectedKey, entryId)
    var edited = Model.editMeal(existing, values.name, values.time, values.kcal,
      values.protein, values.carbs, values.fat)
    if (!edited) {
      root.mealError = true
      mealErrorTimer.restart()
      return
    }
    cancelMealEdit()
    commit(Model.withMealEdited(root.fitData, root.selectedKey, entryId, edited))
  }

  function editWorkoutRow(entryId) {
    root.editingMealId = ""
    root.mealDraft = null
    root.editingWorkoutId = entryId
    root.workoutDraft = null
  }

  function cancelWorkoutEdit() {
    root.editingWorkoutId = ""
    root.workoutDraft = null
  }

  function saveWorkoutEdit(dayKey, entryId, values) {
    var existing = findWorkout(dayKey, entryId)
    var edited = Model.editWorkout(existing, values.name, values.time, values.minutes)
    if (!edited) {
      root.workoutError = true
      workoutErrorTimer.restart()
      return
    }
    cancelWorkoutEdit()
    commit(Model.withWorkoutEdited(root.fitData, dayKey, entryId, edited))
  }

  function changeWater(delta) {
    var current = root.selectedDay.water || 0
    var next = Math.max(0, Math.min(current + delta, Model.LIMITS.waterMax))
    if (next === current) return
    // Only a drink logged on today stamps the time: back-dating yesterday's
    // water says nothing about whether the user drank just now.
    commit(Model.withWater(root.fitData, root.selectedKey, next,
      root.selectedKey === root.todayKey ? root.nowTime() : ""))
  }

  function saveWeight() {
    var content = panel.loadedContent
    if (!content) return
    var kg = Number(String(content.weightField.text).replace(",", "."))
    if (isNaN(kg) || kg < Model.LIMITS.weightMin || kg > Model.LIMITS.weightMax) {
      root.weightError = true
      weightErrorTimer.restart()
      return
    }
    commit(Model.withWeight(root.fitData, root.selectedKey, Math.round(kg * 10) / 10))
    content.weightField.text = ""
    content.weightField.forceActiveFocus()
  }

  function setGoal(key, value) {
    var goals = Object.assign({}, root.fitData.goals)
    goals[key] = value
    commit(Model.withGoals(root.fitData, goals))
  }

  // ---- panel ----

  KeyboardPanel {
    id: panel
    anchorItem: root.anchorItem
    owner: root.barIdentity
    bar: root.bar
    open: root.opened
    centerOnBar: false
    focusTarget: panel.loadedContent
    // 520, not the kit's usual 470: three macro columns + water chips need the
    // room and the bar label column had slack anyway.
    contentWidth: panel.fittedContentWidth(Style.space(520))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight)

    content: PanelKeyCatcher {
      id: keyCatcher
      implicitHeight: mainColumn.implicitHeight
      // Root-scope functions reach the form fields through these aliases:
      // ids declared inside the content component are NOT visible from the
      // Panel root's scope — referencing them there throws "is not defined".
      property alias mealNameField: mealNameField
      property alias mealKcalField: mealKcalField
      property alias mealProteinField: mealProteinField
      property alias mealCarbsField: mealCarbsField
      property alias mealFatField: mealFatField
      property alias workoutNameField: workoutNameField
      property alias workoutMinutesField: workoutMinutesField
      property alias weightField: weightField
      property alias mealGramsField: mealGramsField
      property alias liftsCard: liftsCard
      property alias foodsCard: foodsCard

      // Tab / Shift+Tab walk one form at a time. Qt's implicit focus chain
      // would wander out of the form into the rows and the segment chips, and
      // the panel's own Tab means "switch panel", so a form has to own its
      // cycle. Enter still adds the entry.
      readonly property var mealFormFields: root.pickedFood !== null
        ? [mealNameField, mealGramsField]
        : [mealNameField, mealKcalField, mealProteinField, mealCarbsField, mealFatField]
      readonly property var workoutFormFields: [workoutNameField, workoutMinutesField]

      function walkFields(fields, from, step) {
        var at = fields.indexOf(from)
        if (at < 0) return
        var next = fields[(at + step + fields.length) % fields.length]
        next.forceActiveFocus()
        next.selectAll()
      }
      // While a form field or spinbox has the keyboard, forward every key to
      // it instead of handling panel shortcuts here.
      blocked: mealNameField.activeFocus || mealKcalField.activeFocus
        || mealProteinField.activeFocus || mealCarbsField.activeFocus
        || mealFatField.activeFocus || workoutNameField.activeFocus
        || workoutMinutesField.activeFocus || weightField.activeFocus
        || goalsBlock.anyFieldFocused
        || mealGramsField.activeFocus || liftsCard.anyFieldFocused
        || foodsCard.anyFieldFocused || remindersBlock.anyFieldFocused
        // The inline row editors hold fields the root cannot see by id, so
        // being in edit mode is enough to hand the keyboard over to them.
        || root.editingMealId !== "" || root.editingWorkoutId !== ""
      onCloseRequested: {
        // Esc first walks the cursor off the chips, then closes the panel.
        if (root.segmentCursor >= 0) {
          root.segmentCursor = -1
          return
        }
        root.close()
      }
      onTabRequested: function(direction) { root.switchPanel(direction) }
      // j / k and up / down walk the segment chips, Enter or Space opens the
      // one under the cursor; h / l and left / right step the day shown.
      onMoveRequested: function(dx, dy) {
        if (dy !== 0) root.moveSegmentCursor(dy)
        if (dx !== 0) root.shiftDay(dx)
      }
      onActivateRequested: function(modifiers) {
        if (modifiers === 0) root.activateSegmentCursor()
      }
      // m / w / g jump straight into a form, so logging a meal is two keys.
      onTextKey: function(text, modifiers) {
        if (modifiers !== 0) return
        if (text === "m") root.focusMealForm()
        else if (text === "w") root.focusWorkoutForm()
        else if (text === "g") root.focusWeightForm()
      }

      Flickable {
        id: scroll
        anchors.fill: parent
        contentWidth: width
        contentHeight: mainColumn.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height

        Column {
          id: mainColumn
          width: scroll.width
          spacing: Style.space(12)

          // ===== header block: hero, kcal bar, segments =====
          Column {
            width: parent.width
            spacing: Style.space(8)

            PanelHero {
              width: parent.width
              foreground: root.barForeground
              fontFamily: root.barFont
              // md-dumbbell (U+F01E6)
              iconComponent: Component {
                Text {
                  textFormat: Text.PlainText
                  text: root.label
                  color: Commons.Color.accent
                  font.family: root.barFont
                  font.pixelSize: Style.font.display
                }
              }
              title: root.heroTitle
              meta: root.heroMeta
              detail: root.heroDetail
              trailingControl: Component {
                Row {
                  spacing: Style.space(8)

                  Button {
                    visible: root.heroHasGoal
                    // Names what the headline currently shows; click flips it.
                    text: root.heroMetric === "eaten"
                      ? strings.t("hero.mode.eaten") : strings.t("hero.mode.left")
                    tooltipText: strings.t("hero.mode.tip")
                    foreground: Qt.darker(root.barForeground, 1.4)
                    fontFamily: root.barFont
                    fontSize: Style.font.bodySmall
                    bordered: true
                    onClicked: root.toggleHeroMetric()
                  }

                  Row {
                    spacing: Style.space(4)
                    visible: root.streak > 0
                    // md-fire (U+F0238)
                    Text {
                      textFormat: Text.PlainText
                      text: "󰈸"
                      color: Commons.Color.warning
                      font.family: root.barFont
                      font.pixelSize: Style.font.body
                    }
                    Text {
                      textFormat: Text.PlainText
                      text: root.streakText
                      color: Qt.darker(root.barForeground, 1.4)
                      font.family: root.barFont
                      font.pixelSize: Style.font.body
                    }
                  }
                }
              }
            }

            // ---- day window (Faza 3) ----
            // The date of the day everything below describes, with arrows into
            // the week the panel can show. The keyboard route is the same keys
            // the panel cursor uses: h / l and left / right (moveRequested).
            RowLayout {
              width: parent.width
              spacing: Style.space(4)

              PanelActionButton {
                // md-chevron-left (U+F0141); mirrored in RTL
                iconText: Commons.I18n.rightToLeft ? "󰅂" : "󰅁"
                tooltipText: strings.t("dayNav.prev")
                enabled: root.canGoBack
                foreground: root.barForeground
                fontFamily: root.barFont
                size: Style.space(20) | 1
                onClicked: root.shiftDay(-1)
              }

              Text {
                textFormat: Text.PlainText
                text: root.selectedDate
                color: root.barForeground
                font.family: root.barFont
                font.pixelSize: Style.font.body
                font.bold: true
                elide: Text.ElideRight
                Layout.alignment: Qt.AlignVCenter
              }

              Text {
                visible: root.dayOffset > 0
                textFormat: Text.PlainText
                text: root.selectedBadge
                color: Commons.Color.warning
                font.family: root.barFont
                font.pixelSize: Style.font.caption
                font.italic: true
                Layout.alignment: Qt.AlignVCenter
              }

              PanelActionButton {
                // md-chevron-right (U+F0142); the pair is mirrored in RTL, the
                // arrows never share a glyph or the week reads as one direction
                iconText: Commons.I18n.rightToLeft ? "󰅁" : "󰅂"
                tooltipText: strings.t("dayNav.next")
                enabled: root.canGoForward
                foreground: root.barForeground
                fontFamily: root.barFont
                size: Style.space(20) | 1
                onClicked: root.shiftDay(1)
              }

              Item {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
              }
            }

            // kcal progress: accent under 90 %, warning to the goal, urgent over
            Rectangle {
              width: parent.width
              height: Style.space(6)
              radius: height / 2
              color: Util.alpha(root.barForeground, 0.10)

              Rectangle {
                width: parent.width * root.kcalFraction
                height: parent.height
                radius: height / 2
                color: root.selectedOverGoal ? Commons.Color.urgent
                  : (root.kcalFraction >= 0.9 ? Commons.Color.warning : Commons.Color.accent)
                Behavior on width {
                  NumberAnimation {
                    duration: Style.duration(180)
                    easing.type: Easing.OutCubic
                  }
                }
              }
            }

            ButtonGroup {
              id: viewGroup
              options: [
                { value: "today", label: strings.t("view.today") },
                { value: "week", label: strings.t("view.week") },
                { value: "goals", label: strings.t("view.goals") }
              ]
              value: root.view
              foreground: root.barForeground
              fontFamily: root.barFont
              // The panel cursor (j / k, up / down) lands on a chip; hovering
              // with the mouse moves the same cursor, so one highlight covers
              // both ways of pointing at a segment.
              cursorIndex: root.segmentCursor
              onHovered: function(index, isHovered) {
                if (isHovered) root.segmentCursor = index
                else if (root.segmentCursor === index) root.segmentCursor = -1
              }
              onChanged: function(v) { root.view = v }
            }
          }

          // ===== segmented views =====
          // Pages are plain Columns switched by visibility rather than a
          // StackLayout behind a measured wrapper Item. A positioner skips a
          // child whose height resolves to 0 and leaves it at y=0, so the
          // wrapper (height 0 before its binding settled) stacked every
          // section under the header and left mainColumn too short for the
          // panel to size by. Invisible children are skipped by a Column, so
          // mainColumn.implicitHeight follows the active page.
          // ----- Dziś: macros + water, meals -----
          Column {
            id: todayColumn
            visible: root.view === "today"
            width: parent.width
            spacing: Style.space(12)

            SectionCard {
              width: parent.width
              foreground: root.barForeground

              Text {
                textFormat: Text.PlainText
                text: root.selectedCardTitle
                color: root.barForeground
                font.family: root.barFont
                font.pixelSize: Style.font.bodySmall
                font.bold: true
              }

              MacroRow {
                width: parent.width
                rows: root.macroRows
                foreground: root.barForeground
                fontFamily: root.barFont
                unitText: strings.t("grams")
              }

              WaterBlock {
                width: parent.width
                water: root.selectedDay.water || 0
                goal: root.fitData.goals.water
                step: Model.LIMITS.waterStep
                foreground: root.barForeground
                fontFamily: root.barFont
                unitText: strings.t("water.unit")
                subTooltip: strings.t("water.sub")
                addTooltip: strings.t("water.add")
                addBigTooltip: strings.t("water.addBig")
                onAdjust: function(delta) { root.changeWater(delta) }
              }
            }

            SectionCard {
              width: parent.width
              foreground: root.barForeground

              Text {
                textFormat: Text.PlainText
                text: strings.t("meals.title")
                color: root.barForeground
                font.family: root.barFont
                font.pixelSize: Style.font.bodySmall
                font.bold: true
              }

              Text {
                visible: root.selectedDay.meals.length === 0
                textFormat: Text.PlainText
                text: strings.t("meal.empty")
                color: Qt.darker(root.barForeground, 1.5)
                font.family: root.barFont
                font.pixelSize: Style.font.caption
                font.italic: true
              }

              Repeater {
                model: root.selectedDay.meals

                MealRow {
                  required property var modelData
                  width: parent.width
                  meal: modelData
                  editing: root.editingMealId === modelData.id
                  draft: root.editingMealId === modelData.id ? root.mealDraft : null
                  foreground: root.barForeground
                  fontFamily: root.barFont
                  namePlaceholder: strings.t("meal.namePlaceholder")
                  timePlaceholder: strings.t("meal.timePlaceholder")
                  kcalUnit: strings.t("kcalUnit")
                  kcalPlaceholder: strings.t("meal.kcalPlaceholder")
                  proteinPlaceholder: strings.t("meal.proteinPlaceholder")
                  carbsPlaceholder: strings.t("meal.carbsPlaceholder")
                  fatPlaceholder: strings.t("meal.fatPlaceholder")
                  removeTooltip: strings.t("remove")
                  editTooltip: strings.t("edit")
                  saveTooltip: strings.t("edit.save")
                  cancelTooltip: strings.t("edit.cancel")
                  onEditRequested: root.editMealRow(modelData.id)
                  onCancelled: root.cancelMealEdit()
                  onDrafted: function(v) { root.mealDraft = v }
                  onSaved: function(v) { root.saveMealEdit(modelData.id, v) }
                  onRemove: function(id) { root.removeMeal(id) }
                }
              }

              // Quick-add (Faza 3): the five most-logged meals. One click adds
              // another copy with the macros of the newest entry under that
              // name; the full name and how often it was logged ride in the
              // tooltip, which keeps the chips short enough to fit a row.
              Flow {
                width: parent.width
                spacing: Style.space(6)
                visible: root.presetMeals.length > 0

                Repeater {
                  model: root.presetMeals

                  Button {
                    required property var modelData
                    text: modelData.name.length > 16
                      ? modelData.name.slice(0, 15) + "…" : modelData.name
                    tooltipText: strings.t("meal.preset.tip")
                      .arg(modelData.name).arg(root.fmt(modelData.count))
                    foreground: Qt.darker(root.barForeground, 1.3)
                    fontFamily: root.barFont
                    fontSize: Style.font.caption
                    bordered: true
                    onClicked: root.addPresetMeal(modelData)
                  }
                }
              }

              // v4: product suggestions for what is being typed. A click (or
              // Enter on an exact name) picks the product; the form then asks
              // only for grams and shows what the portion adds up to.
              Flow {
                width: parent.width
                spacing: Style.space(6)
                visible: root.foodMatches.length > 0

                Repeater {
                  model: root.foodMatches

                  Button {
                    required property var modelData
                    text: (modelData.name.length > 22 ? modelData.name.slice(0, 21) + "…" : modelData.name)
                      + "  " + root.fmt(modelData.kcal)
                    tooltipText: strings.t("food.pickTip")
                      .arg(modelData.name).arg(root.fmt(modelData.kcal))
                      .arg(Commons.I18n.formatNumber(modelData.protein, 1))
                      .arg(Commons.I18n.formatNumber(modelData.carbs, 1))
                      .arg(Commons.I18n.formatNumber(modelData.fat, 1))
                    // md-star (U+F04CE) marks the user's own products
                    iconText: modelData.builtin === true ? "" : "󰓎"
                    foreground: Qt.darker(root.barForeground, 1.2)
                    fontFamily: root.barFont
                    fontSize: Style.font.caption
                    bordered: true
                    onClicked: root.pickFood(modelData)
                  }
                }
              }

              // add-meal form
              RowLayout {
                width: parent.width
                spacing: Style.space(6)

                TextField {
                  id: mealNameField
                  Layout.fillWidth: true
                  placeholderText: strings.t("meal.namePlaceholder")
                  onTextChanged: {
                    root.mealQuery = text
                    if (root.pickedFood !== null && text !== root.pickedFood.name) root.clearPickedFood()
                  }
                  foreground: root.barForeground
                  font.family: root.barFont
                  horizontalPadding: Style.space(8)
                  verticalPadding: Style.space(6)
                  Keys.onTabPressed: keyCatcher.walkFields(keyCatcher.mealFormFields, self, 1)
                  Keys.onBacktabPressed: keyCatcher.walkFields(keyCatcher.mealFormFields, self, -1)
                  Keys.onReturnPressed: root.addMeal()
                  Keys.onEscapePressed: {
                    text = ""
                    keyCatcher.forceActiveFocus()
                  }
                }
                TextField {
                  id: mealKcalField
                  visible: root.pickedFood === null
                  Layout.preferredWidth: Style.space(62)
                  placeholderText: strings.t("meal.kcalPlaceholder")
                  foreground: root.barForeground
                  font.family: root.barFont
                  horizontalPadding: Style.space(8)
                  verticalPadding: Style.space(6)
                  inputMethodHints: Qt.ImhFormattedNumbersOnly
                  validator: IntValidator { bottom: 1; top: Model.LIMITS.kcalMax }
                  Keys.onTabPressed: keyCatcher.walkFields(keyCatcher.mealFormFields, self, 1)
                  Keys.onBacktabPressed: keyCatcher.walkFields(keyCatcher.mealFormFields, self, -1)
                  Keys.onReturnPressed: root.addMeal()
                  Keys.onEscapePressed: {
                    text = ""
                    keyCatcher.forceActiveFocus()
                  }
                }
                TextField {
                  id: mealProteinField
                  visible: root.pickedFood === null
                  Layout.preferredWidth: Style.space(44)
                  placeholderText: strings.t("meal.proteinPlaceholder")
                  foreground: root.barForeground
                  font.family: root.barFont
                  horizontalPadding: Style.space(6)
                  verticalPadding: Style.space(6)
                  inputMethodHints: Qt.ImhFormattedNumbersOnly
                  validator: IntValidator { bottom: 0; top: Model.LIMITS.macroMax }
                  Keys.onTabPressed: keyCatcher.walkFields(keyCatcher.mealFormFields, self, 1)
                  Keys.onBacktabPressed: keyCatcher.walkFields(keyCatcher.mealFormFields, self, -1)
                  Keys.onReturnPressed: root.addMeal()
                  Keys.onEscapePressed: {
                    text = ""
                    keyCatcher.forceActiveFocus()
                  }
                }
                TextField {
                  id: mealCarbsField
                  visible: root.pickedFood === null
                  Layout.preferredWidth: Style.space(44)
                  placeholderText: strings.t("meal.carbsPlaceholder")
                  foreground: root.barForeground
                  font.family: root.barFont
                  horizontalPadding: Style.space(6)
                  verticalPadding: Style.space(6)
                  inputMethodHints: Qt.ImhFormattedNumbersOnly
                  validator: IntValidator { bottom: 0; top: Model.LIMITS.macroMax }
                  Keys.onTabPressed: keyCatcher.walkFields(keyCatcher.mealFormFields, self, 1)
                  Keys.onBacktabPressed: keyCatcher.walkFields(keyCatcher.mealFormFields, self, -1)
                  Keys.onReturnPressed: root.addMeal()
                  Keys.onEscapePressed: {
                    text = ""
                    keyCatcher.forceActiveFocus()
                  }
                }
                TextField {
                  id: mealFatField
                  visible: root.pickedFood === null
                  Layout.preferredWidth: Style.space(44)
                  placeholderText: strings.t("meal.fatPlaceholder")
                  foreground: root.barForeground
                  font.family: root.barFont
                  horizontalPadding: Style.space(6)
                  verticalPadding: Style.space(6)
                  inputMethodHints: Qt.ImhFormattedNumbersOnly
                  validator: IntValidator { bottom: 0; top: Model.LIMITS.macroMax }
                  Keys.onTabPressed: keyCatcher.walkFields(keyCatcher.mealFormFields, self, 1)
                  Keys.onBacktabPressed: keyCatcher.walkFields(keyCatcher.mealFormFields, self, -1)
                  Keys.onReturnPressed: root.addMeal()
                  Keys.onEscapePressed: {
                    text = ""
                    keyCatcher.forceActiveFocus()
                  }
                }
                TextField {
                  id: mealGramsField
                  visible: root.pickedFood !== null
                  Layout.preferredWidth: Style.space(70)
                  placeholderText: strings.t("food.grams")
                  foreground: root.barForeground
                  font.family: root.barFont
                  horizontalPadding: Style.space(8)
                  verticalPadding: Style.space(6)
                  inputMethodHints: Qt.ImhDigitsOnly
                  validator: IntValidator { bottom: 1; top: Model.LIMITS.gramsMax }
                  onTextChanged: root.mealGrams = text
                  Keys.onTabPressed: keyCatcher.walkFields(keyCatcher.mealFormFields, self, 1)
                  Keys.onBacktabPressed: keyCatcher.walkFields(keyCatcher.mealFormFields, self, -1)
                  Keys.onReturnPressed: root.addMeal()
                  Keys.onEscapePressed: {
                    root.clearPickedFood()
                    mealNameField.forceActiveFocus()
                  }
                }
                PanelActionButton {
                  // md-plus (U+F0415)
                  iconText: "󰐕"
                  tooltipText: strings.t("meal.add")
                  foreground: Commons.Color.accent
                  fontFamily: root.barFont
                  onClicked: root.addMeal()
                }
              }

              Text {
                visible: root.pickedFood !== null
                textFormat: Text.PlainText
                text: root.pickedPreview !== null
                  ? strings.t("food.preview").arg(root.fmt(root.pickedPreview.kcal))
                      .arg(root.fmt(root.pickedPreview.protein)).arg(root.fmt(root.pickedPreview.carbs))
                      .arg(root.fmt(root.pickedPreview.fat))
                  : strings.t("food.per100").arg(root.fmt(root.pickedFood ? root.pickedFood.kcal : 0))
                color: Commons.Color.accent
                font.family: root.barFont
                font.pixelSize: Style.font.caption
              }

              Text {
                visible: root.mealError
                textFormat: Text.PlainText
                text: root.pickedFood !== null ? strings.t("food.needGrams") : strings.t("meal.needData")
                color: Commons.Color.urgent
                font.family: root.barFont
                font.pixelSize: Style.font.caption
              }

              // Undo chip: one removal at a time, five seconds to rethink it.
              RowLayout {
                width: parent.width
                spacing: Style.space(6)
                visible: root.canUndoMeals

                Text {
                  textFormat: Text.PlainText
                  text: strings.t("undo.removed").arg(root.removedLabel())
                  color: Qt.darker(root.barForeground, 1.5)
                  font.family: root.barFont
                  font.pixelSize: Style.font.caption
                  font.italic: true
                  elide: Text.ElideRight
                  Layout.fillWidth: true
                  Layout.alignment: Qt.AlignVCenter
                }

                Button {
                  text: strings.t("undo")
                  foreground: Commons.Color.accent
                  fontFamily: root.barFont
                  fontSize: Style.font.bodySmall
                  bordered: true
                  Layout.alignment: Qt.AlignVCenter
                  onClicked: root.undoRemove()
                }
              }
            }
          }

          // ----- Tydzień: workouts, weight -----
          Column {
            id: weekColumn
            visible: root.view === "week"
            width: parent.width
            spacing: Style.space(12)

            SectionCard {
              width: parent.width
              foreground: root.barForeground

              Text {
                textFormat: Text.PlainText
                text: strings.t("trend.title")
                color: root.barForeground
                font.family: root.barFont
                font.pixelSize: Style.font.bodySmall
                font.bold: true
              }

              TrendChart {
                width: parent.width
                foreground: root.barForeground
                fontFamily: root.barFont
                days: root.trendDays
                goalKcal: root.fitData.goals.kcal
                avgKcal: root.week.avgKcal
                goalLegend: root.fitData.goals.kcal > 0
                  ? strings.t("hero.goal").arg(root.fmt(root.fitData.goals.kcal)) : ""
                avgLegend: strings.t("trend.avgLegend").arg(root.fmt(root.week.avgKcal))
              }
            }

            SectionCard {
              width: parent.width
              foreground: root.barForeground

              Text {
                textFormat: Text.PlainText
                text: strings.t("training")
                color: root.barForeground
                font.family: root.barFont
                font.pixelSize: Style.font.bodySmall
                font.bold: true
              }

              Text {
                textFormat: Text.PlainText
                text: strings.tn("week.summary", root.week.sessions)
                  .arg(root.fmt(root.week.sessions)).arg(root.fmt(root.week.minutes))
                color: Qt.darker(root.barForeground, 1.4)
                font.family: root.barFont
                font.pixelSize: Style.font.body
              }

              Text {
                textFormat: Text.PlainText
                text: strings.t("week.netSummary")
                  .arg(root.fmt(root.week.kcal)).arg(root.fmt(root.week.burned))
                  .arg(root.fmt(root.week.net)).arg(root.fmt(root.week.avgKcal))
                color: Qt.darker(root.barForeground, 1.5)
                font.family: root.barFont
                font.pixelSize: Style.font.caption
                width: parent.width
                wrapMode: Text.WordWrap
              }

              Text {
                visible: root.bestStreak > root.streak
                textFormat: Text.PlainText
                text: strings.t("week.streakRecord")
                  .arg(strings.tn("streak.days", root.streak).arg(root.fmt(root.streak)))
                  .arg(strings.tn("streak.days", root.bestStreak).arg(root.fmt(root.bestStreak)))
                color: Qt.darker(root.barForeground, 1.5)
                font.family: root.barFont
                font.pixelSize: Style.font.caption
                font.italic: true
              }

              Text {
                visible: root.weekWorkouts.length === 0
                textFormat: Text.PlainText
                text: strings.t("workout.empty")
                color: Qt.darker(root.barForeground, 1.5)
                font.family: root.barFont
                font.pixelSize: Style.font.caption
                font.italic: true
              }

              Repeater {
                model: root.weekWorkouts

                WorkoutRow {
                  required property var modelData
                  width: parent.width
                  workout: modelData
                  dayLabel: modelData.dayLabel
                  editing: root.editingWorkoutId === modelData.id
                  draft: root.editingWorkoutId === modelData.id ? root.workoutDraft : null
                  foreground: root.barForeground
                  fontFamily: root.barFont
                  namePlaceholder: strings.t("workout.namePlaceholder")
                  timePlaceholder: strings.t("meal.timePlaceholder")
                  minutesUnit: strings.t("minutesUnit")
                  minutesPlaceholder: strings.t("workout.minutesPlaceholder")
                  removeTooltip: strings.t("remove")
                  editTooltip: strings.t("edit")
                  saveTooltip: strings.t("edit.save")
                  cancelTooltip: strings.t("edit.cancel")
                  onEditRequested: root.editWorkoutRow(modelData.id)
                  onCancelled: root.cancelWorkoutEdit()
                  onDrafted: function(v) { root.workoutDraft = v }
                  onSaved: function(v) { root.saveWorkoutEdit(modelData.dayKey, modelData.id, v) }
                  onRemove: function(id) { root.removeWorkout(modelData.dayKey, id) }
                }
              }

              // add-workout form
              RowLayout {
                width: parent.width
                spacing: Style.space(6)

                TextField {
                  id: workoutNameField
                  Layout.fillWidth: true
                  placeholderText: strings.t("workout.namePlaceholder")
                  foreground: root.barForeground
                  font.family: root.barFont
                  horizontalPadding: Style.space(8)
                  verticalPadding: Style.space(6)
                  Keys.onTabPressed: keyCatcher.walkFields(keyCatcher.workoutFormFields, self, 1)
                  Keys.onBacktabPressed: keyCatcher.walkFields(keyCatcher.workoutFormFields, self, -1)
                  Keys.onReturnPressed: root.addWorkout()
                  Keys.onEscapePressed: {
                    text = ""
                    keyCatcher.forceActiveFocus()
                  }
                }
                TextField {
                  id: workoutMinutesField
                  Layout.preferredWidth: Style.space(56)
                  placeholderText: strings.t("workout.minutesPlaceholder")
                  foreground: root.barForeground
                  font.family: root.barFont
                  horizontalPadding: Style.space(8)
                  verticalPadding: Style.space(6)
                  inputMethodHints: Qt.ImhFormattedNumbersOnly
                  validator: IntValidator { bottom: 1; top: Model.LIMITS.minutesMax }
                  Keys.onTabPressed: keyCatcher.walkFields(keyCatcher.workoutFormFields, self, 1)
                  Keys.onBacktabPressed: keyCatcher.walkFields(keyCatcher.workoutFormFields, self, -1)
                  Keys.onReturnPressed: root.addWorkout()
                  Keys.onEscapePressed: {
                    text = ""
                    keyCatcher.forceActiveFocus()
                  }
                }
                PanelActionButton {
                  // md-plus (U+F0415)
                  iconText: "󰐕"
                  tooltipText: strings.t("workout.add")
                  foreground: Commons.Color.accent
                  fontFamily: root.barFont
                  onClicked: root.addWorkout()
                }
              }

              Text {
                visible: root.workoutError
                textFormat: Text.PlainText
                text: strings.t("workout.needData")
                color: Commons.Color.urgent
                font.family: root.barFont
                font.pixelSize: Style.font.caption
              }

              // Undo chip: one removal at a time, five seconds to rethink it.
              RowLayout {
                width: parent.width
                spacing: Style.space(6)
                visible: root.canUndoWorkouts

                Text {
                  textFormat: Text.PlainText
                  text: strings.t("undo.removed").arg(root.removedLabel())
                  color: Qt.darker(root.barForeground, 1.5)
                  font.family: root.barFont
                  font.pixelSize: Style.font.caption
                  font.italic: true
                  elide: Text.ElideRight
                  Layout.fillWidth: true
                  Layout.alignment: Qt.AlignVCenter
                }

                Button {
                  text: strings.t("undo")
                  foreground: Commons.Color.accent
                  fontFamily: root.barFont
                  fontSize: Style.font.bodySmall
                  bordered: true
                  Layout.alignment: Qt.AlignVCenter
                  onClicked: root.undoRemove()
                }
              }
            }

            SectionCard {
              width: parent.width
              foreground: root.barForeground

              LiftsCard {
                id: liftsCard
                width: parent.width
                fitData: root.fitData
                weekLifts: root.weekLifts
                strings: root.translations
                error: root.liftError
                foreground: root.barForeground
                fontFamily: root.barFont
                onAdd: function(exercise, weight, reps, sets) { root.addLift(exercise, weight, reps, sets) }
                onRemove: function(dayKey, id) { root.removeLift(dayKey, id) }
              }

              RowLayout {
                width: parent.width
                spacing: Style.space(6)
                visible: root.canUndoLifts

                Text {
                  textFormat: Text.PlainText
                  text: strings.t("undo.removed").arg(root.removedLabel())
                  color: Qt.darker(root.barForeground, 1.5)
                  font.family: root.barFont
                  font.pixelSize: Style.font.caption
                  font.italic: true
                  elide: Text.ElideRight
                  Layout.fillWidth: true
                  Layout.alignment: Qt.AlignVCenter
                }

                Button {
                  text: strings.t("undo")
                  foreground: Commons.Color.accent
                  fontFamily: root.barFont
                  fontSize: Style.font.bodySmall
                  bordered: true
                  Layout.alignment: Qt.AlignVCenter
                  onClicked: root.undoRemove()
                }
              }
            }

            SectionCard {
              width: parent.width
              foreground: root.barForeground

              Text {
                textFormat: Text.PlainText
                text: strings.t("weight")
                color: root.barForeground
                font.family: root.barFont
                font.pixelSize: Style.font.bodySmall
                font.bold: true
              }

              Text {
                visible: !root.hasWeightGoal
                textFormat: Text.PlainText
                text: strings.t("weight.goalOff")
                color: Qt.darker(root.barForeground, 1.5)
                font.family: root.barFont
                font.pixelSize: Style.font.caption
                font.italic: true
              }

              WeightChart {
                width: parent.width
                days: root.weekWeightDays
                goalWeight: root.fitData.goals.weightGoal || 0
                goalText: root.hasWeightGoal
                  ? strings.t("weight.toGoal").arg(root.weightToGoalText) : ""
                foreground: root.barForeground
                fontFamily: root.barFont
                unitText: strings.t("unit.kg")
                trendFormat: strings.t("weight.trend")
                avgFormat: strings.t("weight.avg")
              }

              // today's weight entry
              RowLayout {
                width: parent.width
                spacing: Style.space(6)

                TextField {
                  id: weightField
                  Layout.preferredWidth: Style.space(90)
                  placeholderText: strings.t("weight.placeholder")
                  foreground: root.barForeground
                  font.family: root.barFont
                  horizontalPadding: Style.space(8)
                  verticalPadding: Style.space(6)
                  inputMethodHints: Qt.ImhFormattedNumbersOnly
                  // No validator: DoubleValidator's locale property is broken
                  // in this build (QLocale→QString), and a C-locale validator
                  // would block the comma Polish users type. saveWeight()
                  // sanitizes and range-checks on submit instead.
                  Keys.onReturnPressed: root.saveWeight()
                  Keys.onEscapePressed: {
                    text = ""
                    keyCatcher.forceActiveFocus()
                  }
                }
                Text {
                  visible: root.todayDay.weight !== null && root.todayDay.weight !== undefined
                  textFormat: Text.PlainText
                  text: strings.t("weight.today").arg(root.fmt1(root.todayDay.weight))
                  color: Qt.darker(root.barForeground, 1.4)
                  font.family: root.barFont
                  font.pixelSize: Style.font.bodySmall
                  Layout.alignment: Qt.AlignVCenter
                }
                Item { Layout.fillWidth: true }
                PanelActionButton {
                  // md-check (U+F012C)
                  iconText: "󰄬"
                  tooltipText: strings.t("weight.save")
                  foreground: Commons.Color.accent
                  fontFamily: root.barFont
                  onClicked: root.saveWeight()
                }
              }

              Text {
                visible: root.weightError
                textFormat: Text.PlainText
                text: strings.t("weight.needData")
                color: Commons.Color.urgent
                font.family: root.barFont
                font.pixelSize: Style.font.caption
              }
            }
          }

          // ----- Cele -----
          Column {
            id: goalsColumn
            visible: root.view === "goals"
            width: parent.width
            spacing: Style.space(12)

            SectionCard {
              width: parent.width
              foreground: root.barForeground

              GoalsBlock {
                id: goalsBlock
                width: parent.width
                goals: root.fitData.goals
                foreground: root.barForeground
                fontFamily: root.barFont
                bar: root.bar
                kcalLabel: strings.t("goal.kcal")
                proteinLabel: strings.t("goal.protein")
                carbsLabel: strings.t("goal.carbs")
                fatLabel: strings.t("goal.fat")
                waterLabel: strings.t("goal.water")
                burnLabel: strings.t("goal.burnPerMin")
                weightGoalLabel: strings.t("goal.weightGoal")
                trainingKcalLabel: strings.t("goal.trainingKcal")
                trainingCarbsLabel: strings.t("goal.trainingCarbs")
                onModified: function(key, value) { root.setGoal(key, value) }
              }

              // Faza 5: data tools. Glyphs are from the set the shell kit
              // renders (copy / restore); the tooltip carries the meaning.
              RowLayout {
                width: parent.width
                spacing: Style.space(8)

                PanelActionButton {
                  iconText: "󰆤"
                  tooltipText: strings.t("data.exportTip")
                  foreground: root.barForeground
                  onClicked: root.exportNow()
                }
                PanelActionButton {
                  iconText: "󰑐"
                  tooltipText: strings.t("data.importTip")
                  foreground: root.barForeground
                  onClicked: root.importClicked()
                }
                // Only shown when there is archived history to delete: the
                // default state is "everything is kept". md-delete (F01B4),
                // the glyph and the urgent hover the clipboard panel uses for
                // its destructive action; the arm state is spelled out in the
                // status line, exactly as Import does it.
                PanelActionButton {
                  visible: root.archivedDays > 0
                  iconText: "󰆴"
                  hoverColor: Commons.Color.urgent
                  tooltipText: strings.t("data.purgeTip")
                  foreground: root.barForeground
                  onClicked: root.purgeArchiveClicked()
                }
                Text {
                  Layout.fillWidth: true
                  Layout.alignment: Qt.AlignVCenter
                  visible: root.dataStatusMsg !== ""
                  textFormat: Text.PlainText
                  text: root.dataStatusMsg
                  color: root.dataStatusBad ? Commons.Color.warning : Qt.darker(root.barForeground, 1.25)
                  font.family: root.barFont
                  font.pixelSize: Style.font.bodySmall
                  elide: Text.ElideRight
                }
              }
            }
          }

          // ----- Cele (v4): reminders + food library -----
          Column {
            visible: root.view === "goals"
            width: parent.width
            spacing: Style.space(12)

            SectionCard {
              width: parent.width
              foreground: root.barForeground

              Text {
                textFormat: Text.PlainText
                text: strings.t("remind.title")
                color: root.barForeground
                font.family: root.barFont
                font.pixelSize: Style.font.bodySmall
                font.bold: true
              }

              Toggle {
                width: parent.width
                label: strings.t("remind.water.toggle")
                description: strings.t("remind.water.desc")
                checked: root.fitData.settings.waterReminder
                foreground: root.barForeground
                fontFamily: root.barFont
                titleSize: Style.font.bodySmall
                onClicked: root.setSetting("waterReminder", !root.fitData.settings.waterReminder)
              }

              GoalsBlock {
                id: remindersBlock
                width: parent.width
                visible: root.fitData.settings.waterReminder
                values: root.fitData.settings
                foreground: root.barForeground
                fontFamily: root.barFont
                bar: root.bar
                rows: [
                  { key: "waterEvery", label: strings.t("remind.every"), from: Model.LIMITS.waterEveryMin,
                    to: Model.LIMITS.waterEveryMax, step: 15 },
                  { key: "waterFrom", label: strings.t("remind.from"), from: 0, to: 23, step: 1 },
                  { key: "waterTo", label: strings.t("remind.to"), from: 1, to: 24, step: 1 }
                ]
                onModified: function(key, value) { root.setSetting(key, value) }
              }

              Toggle {
                width: parent.width
                label: strings.t("remind.summary.toggle")
                description: strings.t("remind.summary.desc")
                checked: root.fitData.settings.weeklySummary
                foreground: root.barForeground
                fontFamily: root.barFont
                titleSize: Style.font.bodySmall
                onClicked: root.setSetting("weeklySummary", !root.fitData.settings.weeklySummary)
              }
            }

            SectionCard {
              width: parent.width
              foreground: root.barForeground

              FoodsCard {
                id: foodsCard
                width: parent.width
                foods: root.fitData.foods
                strings: root.translations
                error: root.foodError
                foreground: root.barForeground
                fontFamily: root.barFont
                onSave: function(values) { root.saveFood(values) }
                onRemove: function(id) { root.removeFood(id) }
              }
            }
          }

          // Leftover from §3.2.10: one small line for every page — how much
          // history exists and when the file was last written. The export and
          // import controls live in the Cele card (§4.11), so the footer
          // names the state instead of duplicating buttons.
          Text {
            width: parent.width
            visible: root.footerDays > 0 || root.archivedDays > 0 || root.lastSavedTime !== ""
            textFormat: Text.PlainText
            text: root.footerText
            color: Qt.darker(root.barForeground, 1.35)
            font.family: root.barFont
            font.pixelSize: Style.font.bodySmall
            elide: Text.ElideRight
          }
        }
      }
    }
  }
}
