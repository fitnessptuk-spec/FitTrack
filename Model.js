// Data model for snax2.fittrack. Pure functions over one plain JSON object;
// Panel.qml owns the file and the UI, everything here is side-effect free.
//
// data.json shape (version 3):
// {
//   "version": 3,
//   "goals": { "kcal": 2500, "protein": 150, "carbs": 280, "fat": 85, "water": 2500 },
//   "days":    { "2026-12-05": { …} },   // the rolling WINDOW_DAYS window
//   "archive": { "2026-03-01": { …} },   // everything older, kept in the file
// }
// A day is one object:
//   { "meals":    [ { "id": "…", "time": "08:30", "name": "…",
//                     "kcal": 450, "protein": 20, "carbs": 60, "fat": 12 } ],
//     "workouts": [ { "id": "…", "time": "18:05", "name": "…", "minutes": 65 } ],
//     "water": 1750,
//     "weight": 78.4 }
//
// `days` is what the panel reads: charts, streaks and presets never look at
// `archive`. Nothing is ever deleted by a read — an old day moves from `days`
// to `archive` and back into `days` on its own, so the file keeps the whole
// history and only an explicit user action (Cele → Usuń archiwum) empties the
// archive, after writing a restorable copy.
//
// Every read path is defensive: a hand-edited, truncated, or hostile file
// yields the empty shape (or the parts that are sane), never an exception and
// never unbounded values. Strings are length-capped; the UI displays them as
// PlainText regardless.

// How far back the panel looks: `days` holds this many days (today included),
// everything older sits in `archive` in the same file. It is a read window, not
// a retention limit — see the header.
var WINDOW_DAYS = 120
var SCHEMA_VERSION = 3

// Strength training on a bulk: the workout burn is estimated, not measured, so
// it is a single tunable coefficient (kcal per logged training minute) that
// lives in goals.burnPerMin. 0 means "do not subtract anything".
var BURN_KCAL_PER_MIN = 6

var LIMITS = {
  nameMax: 80,
  timeMax: 5,
  idMax: 32,
  kcalMax: 20000,
  macroMax: 2000,
  minutesMax: 1440,
  goalKcalMax: 20000,
  goalBurnPerMinMax: 60,
  goalWeightMax: 400,
  goalMacroMax: 2000,
  waterMax: 20000,
  waterStep: 250,
  weightMin: 20,
  weightMax: 400,
  revMax: 1000000000
}

function defaultGoals() {
  return { kcal: 2500, protein: 150, carbs: 280, fat: 85, water: 2500,
    burnPerMin: BURN_KCAL_PER_MIN, weightGoal: 0 }
}

function emptyData() {
  return { version: SCHEMA_VERSION, rev: 0, goals: defaultGoals(), days: {}, archive: {} }
}

// Number coercion with clamping. Empty / non-numeric input yields `fallback`
// rather than 0, so "kcal left blank" is distinguishable from "kcal 0".
function clampInt(value, min, max, fallback) {
  if (value === "" || value === null || value === undefined) return fallback
  var n = Number(value)
  if (!isFinite(n)) return fallback
  n = Math.round(n)
  if (n < min) return min
  if (n > max) return max
  return n
}

// Body weight keeps one decimal. Out-of-range or garbage yields `fallback`
// (null for weight), it is never clamped into a plausible-but-wrong number.
function normalizeWeight(raw) {
  if (raw === null || raw === undefined || raw === "") return null
  var v = Number(raw)
  if (!isFinite(v)) return null
  v = Math.round(v * 10) / 10
  if (v < LIMITS.weightMin || v > LIMITS.weightMax) return null
  return v
}

function cleanText(value, max) {
  if (typeof value !== "string") return ""
  var t = value.replace(/^\s+|\s+$/g, "")
  if (t.length > max) t = t.slice(0, max)
  return t
}

function cleanId(value) {
  if (typeof value !== "string" || value === "") return newId()
  return value.slice(0, LIMITS.idMax)
}

function newId() {
  return Date.now().toString(36) + Math.random().toString(36).slice(2, 8)
}

// ---- day keys ("yyyy-MM-dd", local time) ----

function dayKey(date) {
  var y = date.getFullYear()
  var m = String(date.getMonth() + 1)
  if (m.length < 2) m = "0" + m
  var d = String(date.getDate())
  if (d.length < 2) d = "0" + d
  return y + "-" + m + "-" + d
}

function todayKey() {
  return dayKey(new Date())
}

var KEY_RE = /^(\d{4})-(\d{2})-(\d{2})$/

function isValidKey(key) {
  return KEY_RE.test(String(key || ""))
}

function parseDayKey(key) {
  var m = KEY_RE.exec(String(key || ""))
  if (!m) return null
  var d = new Date(Number(m[1]), Number(m[2]) - 1, Number(m[3]))
  return isNaN(d.getTime()) ? null : d
}

function shiftKey(key, days) {
  var d = parseDayKey(key)
  if (!d) return ""
  d.setDate(d.getDate() + days)
  return dayKey(d)
}

// ---- normalization ----

function normalizeMeal(raw) {
  if (!raw || typeof raw !== "object") return null
  var kcal = clampInt(raw.kcal, 0, LIMITS.kcalMax, -1)
  if (kcal < 0) return null
  return {
    id: cleanId(raw.id),
    time: cleanText(raw.time, LIMITS.timeMax),
    name: cleanText(raw.name, LIMITS.nameMax),
    kcal: kcal,
    protein: clampInt(raw.protein, 0, LIMITS.macroMax, 0),
    carbs: clampInt(raw.carbs, 0, LIMITS.macroMax, 0),
    fat: clampInt(raw.fat, 0, LIMITS.macroMax, 0)
  }
}

function normalizeWorkout(raw) {
  if (!raw || typeof raw !== "object") return null
  var minutes = clampInt(raw.minutes, 0, LIMITS.minutesMax, -1)
  if (minutes < 0) return null
  return {
    id: cleanId(raw.id),
    time: cleanText(raw.time, LIMITS.timeMax),
    name: cleanText(raw.name, LIMITS.nameMax),
    minutes: minutes
  }
}

function emptyDay() {
  return { meals: [], workouts: [], water: 0, weight: null }
}

function normalizeDay(raw) {
  var day = emptyDay()
  if (!raw || typeof raw !== "object") return day
  if (Array.isArray(raw.meals)) {
    for (var i = 0; i < raw.meals.length; i++) {
      var meal = normalizeMeal(raw.meals[i])
      if (meal) day.meals.push(meal)
    }
  }
  if (Array.isArray(raw.workouts)) {
    for (var j = 0; j < raw.workouts.length; j++) {
      var workout = normalizeWorkout(raw.workouts[j])
      if (workout) day.workouts.push(workout)
    }
  }
  day.water = clampInt(raw.water, 0, LIMITS.waterMax, 0)
  day.weight = normalizeWeight(raw.weight)
  return day
}

function normalizeGoals(raw) {
  var defaults = defaultGoals()
  if (!raw || typeof raw !== "object") return defaults
  return {
    kcal: clampInt(raw.kcal, 0, LIMITS.goalKcalMax, defaults.kcal),
    protein: clampInt(raw.protein, 0, LIMITS.goalMacroMax, defaults.protein),
    carbs: clampInt(raw.carbs, 0, LIMITS.goalMacroMax, defaults.carbs),
    fat: clampInt(raw.fat, 0, LIMITS.goalMacroMax, defaults.fat),
    water: clampInt(raw.water, 0, LIMITS.waterMax, defaults.water),
    // v1 files have neither key: the coefficient falls back to the default,
    // and 0 for weightGoal means "no weight goal" (a body weight of 0 is not
    // a plausible target, so 0 doubles as the unset marker).
    burnPerMin: clampInt(raw.burnPerMin, 0, LIMITS.goalBurnPerMinMax, defaults.burnPerMin),
    weightGoal: raw.weightGoal === "" || raw.weightGoal === null || raw.weightGoal === undefined
      ? defaults.weightGoal
      : (Number(raw.weightGoal) <= 0 ? 0 : normalizeWeight(raw.weightGoal) || 0)
  }
}

// One map of days, no duplicated keys: `archive` is read first, so a hand-edited
// file that keeps the same day under both keys resolves to the `days` copy (the
// one the panel has been showing and writing).
function mergeDayMaps(archiveRaw, daysRaw) {
  var out = {}
  var sources = [archiveRaw, daysRaw]
  for (var s = 0; s < sources.length; s++) {
    var src = sources[s]
    if (!src || typeof src !== "object") continue
    for (var key in src) {
      if (Object.prototype.hasOwnProperty.call(src, key)) out[key] = src[key]
    }
  }
  return out
}

// Splits the whole history into the read window and the archive. Old days are
// NOT dropped: they land in `archive` and are written back out, so a read plus a
// write can no longer quietly delete history. Lexicographic comparison is safe
// because the keys are zero-padded yyyy-MM-dd.
function splitDays(rawDays, todayK) {
  var out = { days: {}, archive: {} }
  if (!rawDays || typeof rawDays !== "object") return out
  var cutoff = shiftKey(todayK, -WINDOW_DAYS)
  for (var key in rawDays) {
    if (!Object.prototype.hasOwnProperty.call(rawDays, key)) continue
    if (!isValidKey(key)) continue
    var day = normalizeDay(rawDays[key])
    if (cutoff !== "" && key < cutoff) out.archive[key] = day
    else out.days[key] = day
  }
  return out
}

function parseData(raw) {
  var text = String(raw || "")
  if (text.replace(/^\s+|\s+$/g, "") === "") return emptyData()
  var parsed
  try {
    parsed = JSON.parse(text)
  } catch (e) {
    return emptyData()
  }
  if (!parsed || typeof parsed !== "object") return emptyData()
  var todayK = todayKey()
  var split = splitDays(mergeDayMaps(parsed.archive, parsed.days), todayK)
  return {
    // Reading a v1 or v2 file yields v3 in memory: the newer goal keys fall back
    // to their defaults, the `archive` map appears, and the days that aged out of
    // the read window move into it. The next write stores all of that, so the
    // migration needs no separate pass and loses nothing.
    //
    // `rev` travels through every parse: the purge's snapshot gate compares
    // serialized datasets byte for byte, so the key order below is part of the
    // contract — constructors must emit it in this order (version, rev, goals,
    // days, archive) or identical content would serialize differently and a
    // legit purge would be aborted as stale.
    version: SCHEMA_VERSION,
    rev: clampInt(parsed.rev, 0, LIMITS.revMax, 0),
    goals: normalizeGoals(parsed.goals),
    days: split.days,
    archive: split.archive
  }
}

function serialize(data) {
  return JSON.stringify(data)
}

// ---- reads ----

function dayAt(data, key) {
  if (!data || !data.days || !data.days[key]) return emptyDay()
  return data.days[key]
}

// burnPerMin is optional: without it the burn is estimated with the default
// coefficient, so callers that have no goals object still get a usable net.
function dayTotals(day, burnPerMin) {
  var perMin = clampInt(burnPerMin, 0, LIMITS.goalBurnPerMinMax, BURN_KCAL_PER_MIN)
  var totals = { kcal: 0, protein: 0, carbs: 0, fat: 0, meals: 0, workouts: 0, minutes: 0,
    water: 0, burned: 0, net: 0 }
  if (!day) return totals
  var meals = day.meals || []
  for (var i = 0; i < meals.length; i++) {
    totals.kcal += meals[i].kcal || 0
    totals.protein += meals[i].protein || 0
    totals.carbs += meals[i].carbs || 0
    totals.fat += meals[i].fat || 0
  }
  totals.meals = meals.length
  var workouts = day.workouts || []
  for (var j = 0; j < workouts.length; j++) {
    totals.minutes += workouts[j].minutes || 0
  }
  totals.workouts = workouts.length
  totals.water = day.water || 0
  totals.burned = totals.minutes * perMin
  // net can go negative: a day of hard training and little food is a fact, not
  // an out-of-range value, and hiding it would fake the balance.
  totals.net = totals.kcal - totals.burned
  return totals
}

function weekKeys(todayK) {
  var keys = []
  for (var i = 6; i >= 0; i--) keys.push(shiftKey(todayK, -i))
  return keys
}

// Last 7 days including today, oldest first: per-day workouts, minutes, kcal
// and the net balance, plus the window totals the week page shows.
function weekStats(data, todayK, burnPerMin) {
  var perMin = clampInt(burnPerMin, 0, LIMITS.goalBurnPerMinMax, BURN_KCAL_PER_MIN)
  var keys = weekKeys(todayK)
  var days = []
  var sessions = 0
  var minutes = 0
  var kcal = 0
  var burned = 0
  var foodDays = 0
  for (var i = 0; i < keys.length; i++) {
    var day = dayAt(data, keys[i])
    var totals = dayTotals(day, perMin)
    sessions += totals.workouts
    minutes += totals.minutes
    kcal += totals.kcal
    burned += totals.burned
    // The average is over the days that actually had food: averaging empty
    // days in would report a diet the user did not eat.
    if (totals.meals > 0) foodDays++
    days.push({
      key: keys[i],
      workouts: day.workouts || [],
      minutes: totals.minutes,
      kcal: totals.kcal,
      burned: totals.burned,
      net: totals.net,
      meals: totals.meals
    })
  }
  return {
    days: days,
    sessions: sessions,
    minutes: minutes,
    kcal: kcal,
    burned: burned,
    net: kcal - burned,
    avgKcal: foodDays > 0 ? Math.round(kcal / foodDays) : 0,
    avgNet: foodDays > 0 ? Math.round((kcal - burned) / foodDays) : 0,
    foodDays: foodDays
  }
}

// Last 7 days of body weight, oldest first; weight is null on empty days.
function weekWeights(data, todayK) {
  var keys = weekKeys(todayK)
  var out = []
  for (var i = 0; i < keys.length; i++) {
    var day = dayAt(data, keys[i])
    out.push({ key: keys[i], weight: day.weight === undefined ? null : day.weight })
  }
  return out
}

function hasEntries(data, key) {
  var day = data && data.days ? data.days[key] : null
  if (!day) return false
  return (day.meals && day.meals.length > 0) || (day.workouts && day.workouts.length > 0)
}

// Consecutive days with at least one logged entry. An empty today does not
// break the streak yet — it counts from yesterday until today is logged. The
// walk stops at the read window, so a streak is never longer than WINDOW_DAYS.
function streakDays(data, todayK) {
  var cursor = hasEntries(data, todayK) ? todayK : shiftKey(todayK, -1)
  var count = 0
  for (var i = 0; i < WINDOW_DAYS; i++) {
    if (!hasEntries(data, cursor)) break
    count++
    cursor = shiftKey(cursor, -1)
  }
  return count
}

// Longest run of consecutive logged days anywhere in the read window. Computed
// on read instead of stored at write time: it is a WINDOW_DAYS scan, it can
// never drift out of sync with a hand-edited file, and it keeps the schema
// smaller. `archive` is deliberately not scanned — the number is about the
// period the panel actually covers, and an all-time run would grow on its own
// every time an archived day is read.
function bestStreakDays(data, todayK) {
  var days = data && data.days ? data.days : {}
  var keys = []
  for (var key in days) {
    if (Object.prototype.hasOwnProperty.call(days, key) && hasEntries(data, key)) keys.push(key)
  }
  if (keys.length === 0) return 0
  keys.sort()
  var best = 1
  var run = 1
  for (var i = 1; i < keys.length; i++) {
    run = shiftKey(keys[i - 1], 1) === keys[i] ? run + 1 : 1
    if (run > best) best = run
  }
  return best
}

// Latest body weight in the kept window, newest first — the weight goal is
// judged against that, not against today, which is often still empty.
function latestWeight(data, todayK) {
  var keys = weekKeys(todayK)
  for (var i = keys.length - 1; i >= 0; i--) {
    var day = data && data.days ? data.days[keys[i]] : null
    var w = day && day.weight !== undefined ? normalizeWeight(day.weight) : null
    if (w !== null) return { key: keys[i], weight: w }
  }
  return { key: "", weight: null }
}

// ---- entry times ----

var TIME_RE = /^(\d{1,2}):(\d{2})$/

// A typed time is either a real HH:MM (padded, clamped to the day) or the
// caller's fallback: a half-typed "1:" must not silently become 00:01.
function normalizeTime(raw, fallback) {
  var m = TIME_RE.exec(String(raw === null || raw === undefined ? "" : raw).replace(/^\s+|\s+$/g, ""))
  if (!m) return fallback
  // Reject instead of clamp: "25:00" is a typo, and quietly becoming 23:00
  // would log an entry at a time nobody typed.
  var h = Number(m[1])
  var mm = Number(m[2])
  if (!isFinite(h) || !isFinite(mm) || h < 0 || h > 23 || mm < 0 || mm > 59) return fallback
  var hh = String(Math.round(h))
  if (hh.length < 2) hh = "0" + hh
  var mins = String(Math.round(mm))
  if (mins.length < 2) mins = "0" + mins
  return hh + ":" + mins
}

function maxTimeOf(day) {
  if (!day) return ""
  var lists = [Array.isArray(day.meals) ? day.meals : [], Array.isArray(day.workouts) ? day.workouts : []]
  var best = ""
  for (var i = 0; i < lists.length; i++) {
    for (var j = 0; j < lists[i].length; j++) {
      var t = cleanText(lists[i][j] && lists[i][j].time, LIMITS.timeMax)
      if (t !== "" && t > best) best = t
    }
  }
  return best
}

// When the next entry on a day probably happened: an hour after the last one,
// clamped at 23:59. Back-dating a whole evening should not log every dish at
// the clock time of the moment it was typed.
function nextTimeFor(data, key, fallback) {
  var last = maxTimeOf(data && data.days ? data.days[key] : null)
  if (last === "") return fallback
  var m = TIME_RE.exec(last)
  if (!m) return fallback
  var minutes = clampInt(m[1], 0, 23, 0) * 60 + clampInt(m[2], 0, 59, 0) + 60
  if (minutes > 23 * 60 + 59) minutes = 23 * 60 + 59
  var hh = String(Math.floor(minutes / 60))
  if (hh.length < 2) hh = "0" + hh
  var mm = String(minutes % 60)
  if (mm.length < 2) mm = "0" + mm
  return hh + ":" + mm
}

// ---- writes (immutable: each returns a new data object) ----

function cloneData(data) {
  return {
    version: SCHEMA_VERSION,
    // The revision travels with every clone too, in the same key order as
    // parseData emits it (see the comment there): the commit in Panel.qml is
    // what advances it, but a clone must not silently drop it.
    rev: (data && typeof data.rev === "number") ? data.rev : 0,
    goals: Object.assign({}, data.goals),
    days: Object.assign({}, data.days),
    // The archive travels with every write: forgetting it here is how a day of
    // logging would silently erase years of history.
    archive: Object.assign({}, data.archive || {})
  }
}

function cloneDay(day) {
  return {
    meals: (day.meals || []).slice(),
    workouts: (day.workouts || []).slice(),
    water: day.water || 0,
    weight: day.weight === undefined ? null : day.weight
  }
}

// A meal needs at least one real number. kcal given wins; when it is blank
// the macros derive it (4/4/9). Nothing at all yields null so the UI can ask
// for input instead of storing an empty row.
function makeMeal(nameRaw, kcalRaw, proteinRaw, carbsRaw, fatRaw, timeStr) {
  var protein = clampInt(proteinRaw, 0, LIMITS.macroMax, 0)
  var carbs = clampInt(carbsRaw, 0, LIMITS.macroMax, 0)
  var fat = clampInt(fatRaw, 0, LIMITS.macroMax, 0)
  var kcal = clampInt(kcalRaw, 0, LIMITS.kcalMax, -1)
  if (kcal < 0) kcal = protein * 4 + carbs * 4 + fat * 9
  if (kcal < 1) return null
  if (kcal > LIMITS.kcalMax) kcal = LIMITS.kcalMax
  return {
    id: newId(),
    time: cleanText(timeStr, LIMITS.timeMax),
    name: cleanText(nameRaw, LIMITS.nameMax),
    kcal: kcal,
    protein: protein,
    carbs: carbs,
    fat: fat
  }
}

// Minutes blank with a name is a valid (0 min) session; nothing at all is
// not. The UI shows the error instead of silently dropping the click.
function makeWorkout(nameRaw, minutesRaw, timeStr) {
  var name = cleanText(nameRaw, LIMITS.nameMax)
  var minutes = clampInt(minutesRaw, 0, LIMITS.minutesMax, 0)
  if (minutes < 1 && name === "") return null
  return {
    id: newId(),
    time: cleanText(timeStr, LIMITS.timeMax),
    name: name,
    minutes: minutes
  }
}

function withMeal(data, key, meal) {
  var next = cloneData(data)
  var day = next.days[key] ? cloneDay(next.days[key]) : emptyDay()
  day.meals.push(meal)
  next.days[key] = day
  return next
}

function withoutMeal(data, key, entryId) {
  var next = cloneData(data)
  var day = next.days[key]
  if (!day) return next
  var cloned = cloneDay(day)
  cloned.meals = cloned.meals.filter(function(entry) { return entry.id !== entryId })
  next.days[key] = cloned
  return next
}

function withWorkout(data, key, workout) {
  var next = cloneData(data)
  var day = next.days[key] ? cloneDay(next.days[key]) : emptyDay()
  day.workouts.push(workout)
  next.days[key] = day
  return next
}

function withoutWorkout(data, key, entryId) {
  var next = cloneData(data)
  var day = next.days[key]
  if (!day) return next
  var cloned = cloneDay(day)
  cloned.workouts = cloned.workouts.filter(function(entry) { return entry.id !== entryId })
  next.days[key] = cloned
  return next
}

function withWater(data, key, milliliters) {
  var next = cloneData(data)
  var day = next.days[key] ? cloneDay(next.days[key]) : emptyDay()
  day.water = clampInt(milliliters, 0, LIMITS.waterMax, 0)
  next.days[key] = day
  return next
}

function withWeight(data, key, kilograms) {
  var next = cloneData(data)
  var day = next.days[key] ? cloneDay(next.days[key]) : emptyDay()
  day.weight = normalizeWeight(kilograms)
  next.days[key] = day
  return next
}

function withGoals(data, goals) {
  var next = cloneData(data)
  next.goals = normalizeGoals(goals)
  return next
}
// An edit keeps the entry's id and logged time: editing is not a new entry,
// and the list order must not change. Same rules as makeMeal, so an edit that
// leaves no number at all yields null and the UI asks for input instead of
// wiping a row that already had data.
// The time is editable now (back-dating mistakes need a fix), but an empty or
// half-typed field keeps the stored time.
function editMeal(existing, nameRaw, timeRaw, kcalRaw, proteinRaw, carbsRaw, fatRaw) {
  if (!existing) return null
  var meal = makeMeal(nameRaw, kcalRaw, proteinRaw, carbsRaw, fatRaw,
    normalizeTime(timeRaw, existing.time))
  if (!meal) return null
  meal.id = existing.id
  return meal
}

function editWorkout(existing, nameRaw, timeRaw, minutesRaw) {
  if (!existing) return null
  var workout = makeWorkout(nameRaw, minutesRaw, normalizeTime(timeRaw, existing.time))
  if (!workout) return null
  workout.id = existing.id
  return workout
}

// Replace one entry by id. Returns the input untouched when the id is gone
// (removed in another click, a stale panel) so a late save cannot invent a row.
function withMealEdited(data, key, entryId, edited) {
  if (!edited || edited.id !== entryId) return data
  var day = data && data.days ? data.days[key] : null
  if (!day) return data
  var next = cloneData(data)
  var cloned = cloneDay(day)
  var found = false
  cloned.meals = cloned.meals.map(function(entry) {
    if (entry.id !== entryId) return entry
    found = true
    return edited
  })
  if (!found) return data
  next.days[key] = cloned
  return next
}

function withWorkoutEdited(data, key, entryId, edited) {
  if (!edited || edited.id !== entryId) return data
  var day = data && data.days ? data.days[key] : null
  if (!day) return data
  var next = cloneData(data)
  var cloned = cloneDay(day)
  var found = false
  cloned.workouts = cloned.workouts.map(function(entry) {
    if (entry.id !== entryId) return entry
    found = true
    return edited
  })
  if (!found) return data
  next.days[key] = cloned
  return next
}

// Put a removed entry back at its old index so "Cofnij" does not shuffle the
// list. The index is clamped, which also covers a day whose list changed while
// the chip was up.
function restoreEntry(data, key, listName, entry, index) {
  if (!entry) return data
  var next = cloneData(data)
  var day = next.days[key] ? cloneDay(next.days[key]) : emptyDay()
  var list = day[listName] || []
  var at = clampInt(index, 0, list.length, list.length)
  list.splice(at, 0, entry)
  day[listName] = list
  next.days[key] = day
  return next
}

function withMealRestored(data, key, meal, index) {
  return restoreEntry(data, key, "meals", meal, index)
}

function withWorkoutRestored(data, key, workout, index) {
  return restoreEntry(data, key, "workouts", workout, index)
}

// ---- day navigation and quick-add presets (Faza 3) ----

// The panel shows at most a week of data: the meals list is the selected day,
// the workouts and the weight chart are the last seven days. Walking further
// back than that would let the user log into days the panel cannot show, so
// the arrows and h/l stop here (6 steps back = 7 days including today).
var DAY_NAV_MAX_OFFSET = 6

function clampDayOffset(offset) {
  var n = clampInt(offset, 0, DAY_NAV_MAX_OFFSET, 0)
  return n
}

// How many days a key sits behind today — the "3 dni temu" badge. Unparsable
// input reads as the same day rather than throwing.
function daysBehind(todayK, key) {
  var a = parseDayKey(todayK)
  var b = parseDayKey(key)
  if (!a || !b) return 0
  var ms = a.getTime() - b.getTime()
  return Math.max(0, Math.round(ms / 86400000))
}

// Most-logged meals, for the quick-add chips. Names match case-insensitively;
// the macros are taken from the newest entry carrying that name, because that
// is the one the user most likely means to repeat. Entries without a name are
// not repeatable, so they are skipped.
function frequentMeals(data, limit) {
  var max = clampInt(limit, 1, 20, 5)
  var days = data && data.days ? data.days : {}
  var keys = []
  for (var key in days) {
    if (Object.prototype.hasOwnProperty.call(days, key)) keys.push(key)
  }
  keys.sort() // oldest first, so the newest entry of a name overwrites it

  var byName = {}
  for (var i = 0; i < keys.length; i++) {
    var day = days[keys[i]]
    var meals = day && Array.isArray(day.meals) ? day.meals : []
    for (var j = 0; j < meals.length; j++) {
      var meal = meals[j]
      var name = cleanText(meal && meal.name, LIMITS.nameMax)
      if (name === "") continue
      var lower = name.toLowerCase()
      var rec = byName[lower]
      if (!rec) {
        rec = { name: name, count: 0, kcal: 0, protein: 0, carbs: 0, fat: 0, lastKey: "" }
        byName[lower] = rec
      }
      rec.count += 1
      rec.name = name
      rec.kcal = clampInt(meal.kcal, 0, LIMITS.kcalMax, 0)
      rec.protein = clampInt(meal.protein, 0, LIMITS.macroMax, 0)
      rec.carbs = clampInt(meal.carbs, 0, LIMITS.macroMax, 0)
      rec.fat = clampInt(meal.fat, 0, LIMITS.macroMax, 0)
      rec.lastKey = keys[i]
    }
  }

  var out = []
  for (var name2 in byName) {
    if (Object.prototype.hasOwnProperty.call(byName, name2)) out.push(byName[name2])
  }
  // Frequency first, then the most recent use, then the name so the order is
  // stable for equal counts instead of depending on object key order.
  out.sort(function (a, b) {
    if (b.count !== a.count) return b.count - a.count
    if (a.lastKey !== b.lastKey) return a.lastKey < b.lastKey ? 1 : -1
    if (a.name === b.name) return 0
    return a.name < b.name ? -1 : 1
  })
  return out.slice(0, max)
}

// ---- Faza 5: eksport / import ----

// parseData is deliberately forgiving: a broken data file must not brick the
// panel, so it degrades to the empty state. An explicit import is the opposite
// situation — silently importing garbage would *replace* good data with the
// empty state. validateImport draws that line: the file must at least parse to
// an object that plausibly is fittrack data (has both `days` and `goals`),
// and only then gets the normalizing parse. null = "reject, touch nothing".
function validateImport(text) {
  if (text === null || text === undefined) return null
  var raw
  try { raw = JSON.parse(text) } catch (e) { return null }
  if (raw === null || typeof raw !== "object" || Array.isArray(raw)) return null
  if (typeof raw.days !== "object" || raw.days === null || Array.isArray(raw.days)) return null
  if (typeof raw.goals !== "object" || raw.goals === null || Array.isArray(raw.goals)) return null
  return parseData(JSON.stringify(raw))
}

// How many days the data actually covers — the footer and the import
// confirmation say it, so it belongs next to the parse, not in the QML.
function dayCount(data) {
  if (!data || !data.days) return 0
  return Object.keys(data.days).length
}

// How many days sit in the archive: history the charts do not show but the file
// still keeps. The footer and the Cele card print it.
function archiveCount(data) {
  if (!data || !data.archive) return 0
  return Object.keys(data.archive).length
}

// The only place old days are dropped, and it runs only on an explicit click
// (Cele → Usuń archiwum) after the panel has written a full copy of the file
// that an import can put back. days, goals and version are untouched.
function clearArchive(data) {
  var next = cloneData(data)
  next.archive = {}
  return next
}

// The purge's safety gate. The backup on disk is a byte-exact copy of the
// dataset as it was serialized at the confirm click; the archive may only be
// emptied while the live dataset is still byte-identical to that copy. If
// anything changed while the copy was being written — a logged meal, a watcher
// reload of a hand edit, a bumped revision — days could exist in the live
// archive that the backup never saw, and purging would destroy them for good.
// So: identical → true (purge), anything else → false (abort, keep everything).
function matchesSnapshot(data, snapshotText) {
  if (typeof snapshotText !== "string" || snapshotText === "") return false
  return serialize(data) === snapshotText
}
