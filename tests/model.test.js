// Unit tests for Model.js, run outside QML: node tests/model.test.js
//
// Model.js is a plain QML-import script — its top-level names live in the
// script scope — so the source is evaluated in a function body and the names we
// want are handed back. Nothing here touches the shell, the panel or the user's
// data.json.

const fs = require("fs");
const path = require("path");
const src = fs.readFileSync(path.join(__dirname, "..", "Model.js"), "utf8");

const names = [
  "emptyData", "parseData", "serialize", "makeMeal", "makeWorkout",
  "editMeal", "editWorkout", "withMeal", "withMealEdited", "withWorkoutEdited",
  "withoutMeal", "withMealRestored", "withWorkoutRestored", "withWater", "withWeight",
  "dayTotals", "weekStats", "weekKeys", "streakDays", "bestStreakDays", "latestWeight",
  "normalizeTime", "nextTimeFor", "maxTimeOf",
  "frequentMeals", "daysBehind", "clampDayOffset", "DAY_NAV_MAX_OFFSET",
  "dayAt", "dayKey", "shiftKey", "LIMITS", "BURN_KCAL_PER_MIN", "SCHEMA_VERSION",
  "defaultGoals", "validateImport", "dayCount", "archiveCount", "clearArchive",
  "WINDOW_DAYS",
];
const mod = new Function(src + "\n;return {" + names.join(",") + "};")();
for (const n of names) {
  if (mod[n] === undefined) { console.error("Model.js does not export " + n); process.exit(2); }
}
const M = mod;

let pass = 0, fail = 0;
function ok(label, cond, extra) {
  if (cond) { pass++; console.log("  ok  " + label); }
  else { fail++; console.log("  FAIL " + label + (extra !== undefined ? " -> " + JSON.stringify(extra) : "")); }
}

// ---------------------------------------------------------------- schema v2

console.log("schema v2 (goals migration):");
const v1File = JSON.stringify({
  version: 1,
  goals: { kcal: 2971, protein: 222, carbs: 297, fat: 99, water: 2500 },
  days: { "2026-12-06": { meals: [{ id: "m1", time: "10:07", name: "test1", kcal: 413, protein: 12, carbs: 60, fat: 9 }],
    workouts: [{ id: "w1", time: "17:00", name: "Push", minutes: 45 }], water: 750, weight: 91.4 } }
});
const migrated = M.parseData(v1File);
ok("a v1 file reads as v2", migrated.version === M.SCHEMA_VERSION, migrated.version);
ok("burnPerMin gets the default", migrated.goals.burnPerMin === M.BURN_KCAL_PER_MIN, migrated.goals);
ok("weightGoal starts unset", migrated.goals.weightGoal === 0, migrated.goals);
ok("v1 data survives the read", migrated.days["2026-12-06"].meals[0].name === "test1");
ok("goals are kept", migrated.goals.kcal === 2971 && migrated.goals.protein === 222, migrated.goals);

const v2File = JSON.stringify({ version: 2, goals: { kcal: 3000, burnPerMin: 9, weightGoal: 92.5 }, days: {} });
const v2 = M.parseData(v2File);
ok("stored burnPerMin is read", v2.goals.burnPerMin === 9, v2.goals);
ok("stored weightGoal keeps one decimal", v2.goals.weightGoal === 92.5, v2.goals);
ok("burnPerMin clamps into range", M.parseData(JSON.stringify({ goals: { burnPerMin: 9999 } })).goals.burnPerMin === M.LIMITS.goalBurnPerMinMax);
ok("burnPerMin 0 means no subtraction", M.parseData(JSON.stringify({ goals: { burnPerMin: 0 } })).goals.burnPerMin === 0);
ok("garbage weightGoal falls back to unset", M.parseData(JSON.stringify({ goals: { weightGoal: "abc" } })).goals.weightGoal === 0);
ok("weightGoal out of body range is unset", M.parseData(JSON.stringify({ goals: { weightGoal: 9999 } })).goals.weightGoal === 0,
   M.parseData(JSON.stringify({ goals: { weightGoal: 9999 } })).goals.weightGoal);
ok("empty data is the current version too", M.emptyData().version === M.SCHEMA_VERSION);
ok("an empty v3 file has an empty archive", M.emptyData().archive !== undefined
   && M.archiveCount(M.emptyData()) === 0);
ok("a write keeps the version", M.serialize(M.parseData(v1File)).indexOf('"version":' + M.SCHEMA_VERSION) === 1,
   M.serialize(M.parseData(v1File)).slice(0, 30));

// ------------------------------------------------------------ entry editing

const meal = { id: "m1", name: "test1", kcal: 413, protein: 12, carbs: 60, fat: 9, time: "08:15" };
const w = { id: "w1", name: "Push A", minutes: 30, time: "17:00", dayKey: "2026-12-05" };

console.log("editMeal / editWorkout:");
let e = M.editMeal(meal, "test2", "09:30", "500", "20", "61", "10");
ok("keeps id", e && e.id === "m1", e);
ok("new time is taken", e && e.time === "09:30", e);
ok("new values", e && e.name === "test2" && e.kcal === 500 && e.protein === 20 && e.carbs === 61 && e.fat === 10, e);
ok("blank time keeps the old one", M.editMeal(meal, "x", "", "300", "", "", "").time === "08:15");
ok("half-typed time keeps the old one", M.editMeal(meal, "x", "9:", "300", "", "", "").time === "08:15");
ok("time is padded", M.editMeal(meal, "x", "9:05", "300", "", "", "").time === "09:05");
ok("empty edit -> null", M.editMeal(meal, "", "", "", "", "", "") === null);
let derived = M.editMeal(meal, "x", "", "", "30", "40", "10");
ok("macros derive kcal", derived && derived.kcal === 30 * 4 + 40 * 4 + 10 * 9, derived);
let clamped = M.editMeal(meal, "x", "", String(M.LIMITS.kcalMax + 500), "-5", "", "");
ok("kcal clamped to max", clamped && clamped.kcal === M.LIMITS.kcalMax, clamped);
ok("negative macro clamped to 0", clamped && clamped.protein === 0, clamped);

let we = M.editWorkout(w, "Leg day", "07:15", "45");
ok("workout keeps id", we && we.id === "w1", we);
ok("workout new values", we && we.name === "Leg day" && we.minutes === 45, we);
ok("workout keeps a typed time", we.time === "07:15", we);
ok("workout blank time keeps the old one", M.editWorkout(w, "z", "", "30").time === "17:00");
ok("workout garbage time keeps the old one", M.editWorkout(w, "z", "7.", "30").time === "17:00");
ok("workout empty edit -> null", M.editWorkout(w, "", "", "") === null);
ok("minutes clamped", M.editWorkout(w, "z", "", "99999").minutes === M.LIMITS.minutesMax);

console.log("replacing one entry:");
function data() {
  return { version: 2, days: {
    "2026-12-06": { meals: [{ ...meal }, { id: "m2", name: "second", kcal: 524, protein: 0, carbs: 0, fat: 0, time: "12:00" }], workouts: [] },
    "2026-12-05": { meals: [], workouts: [{ ...w }] }
  }, goals: M.defaultGoals(), weights: {} };
}
let d1 = M.withMealEdited(data(), "2026-12-06", "m1", M.editMeal(meal, "edited", "", "100", "", "", ""));
ok("meal replaced in place", d1.days["2026-12-06"].meals[0].name === "edited" && d1.days["2026-12-06"].meals.length === 2,
   d1.days["2026-12-06"].meals.map(m => m.name));
ok("untouched meal kept", d1.days["2026-12-06"].meals[1].id === "m2");
ok("id mismatch -> no-op", M.withMealEdited(data(), "2026-12-06", "m1", { id: "nope", name: "x", kcal: 1 }).days["2026-12-06"].meals[0].name === "test1");
ok("missing day -> no throw", typeof M.withMealEdited(data(), "1999-01-01", "m1", e) === "object");
let d2 = M.withWorkoutEdited(data(), "2026-12-05", "w1", M.editWorkout(w, "Leg day", "", "45"));
ok("workout replaced", d2.days["2026-12-05"].workouts[0].name === "Leg day" && d2.days["2026-12-05"].workouts[0].minutes === 45);
ok("input object not mutated", data().days["2026-12-06"].meals[0].name === "test1");
ok("edit on a missing day creates no phantom day", !M.withWorkoutEdited(data(), "1999-01-01", "w1", we).days["1999-01-01"]);

console.log("undo (restore at index):");
let base = data();
let m2 = base.days["2026-12-06"].meals[1];
function mealsMinusM2() {
  let d = JSON.parse(JSON.stringify(base));
  d.days["2026-12-06"].meals = d.days["2026-12-06"].meals.filter(x => x.id !== "m2");
  return d;
}
ok("restored at index", M.withMealRestored(mealsMinusM2(), "2026-12-06", m2, 1).days["2026-12-06"].meals[1].id === "m2");
ok("restored at front", M.withMealRestored(mealsMinusM2(), "2026-12-06", m2, 0).days["2026-12-06"].meals[0].id === "m2");
ok("index beyond end appends", M.withMealRestored(mealsMinusM2(), "2026-12-06", m2, 99).days["2026-12-06"].meals[1].id === "m2");
let d6 = M.withMealRestored(mealsMinusM2(), "2026-12-06", m2, -3);
ok("negative index clamped", d6.days["2026-12-06"].meals[0].id === "m2" && d6.days["2026-12-06"].meals.length === 2);
let removedW = JSON.parse(JSON.stringify(base));
removedW.days["2026-12-05"].workouts = removedW.days["2026-12-05"].workouts.filter(x => x.id !== "w1");
ok("workout restored", M.withWorkoutRestored(removedW, "2026-12-05", w, 0).days["2026-12-05"].workouts.some(x => x.id === "w1"));
ok("restore on missing day creates the day", M.withMealRestored(data(), "1999-01-01", m2, 0).days["1999-01-01"].meals.length === 1);
ok("no duplicate id after restore", M.withWorkoutRestored(JSON.parse(JSON.stringify(removedW)), "2026-12-05", w, 0)
   .days["2026-12-05"].workouts.filter(x => x.id === "w1").length === 1);

// ------------------------------------------------------- day nav + presets

console.log("day navigation + presets (Faza 3):");
ok("offset below 0 clamps to today", M.clampDayOffset(-3) === 0);
ok("offset beyond the week clamps to 6", M.clampDayOffset(99) === M.DAY_NAV_MAX_OFFSET);
ok("garbage offset is today", M.clampDayOffset("") === 0 && M.clampDayOffset("abc") === 0);
ok("shiftKey walks across a month edge", M.shiftKey("2026-12-01", -1) === "2026-11-30");
ok("daysBehind counts days", M.daysBehind("2026-12-06", "2026-12-01") === 5);
ok("daysBehind never negative", M.daysBehind("2026-12-01", "2026-12-06") === 0);
ok("daysBehind survives garbage", M.daysBehind("2026-12-06", "nope") === 0);

const presetData = { days: {
  "2026-12-01": { meals: [{ name: "Owsianka", kcal: 400, protein: 12, carbs: 60, fat: 9 },
                          { name: "bigos", kcal: 520, protein: 20, carbs: 30, fat: 18 }] },
  "2026-12-04": { meals: [{ name: "owsianka", kcal: 430, protein: 14, carbs: 61, fat: 10 },
                          { name: "Ryż z kurczakiem", kcal: 600, protein: 45, carbs: 70, fat: 8 }] },
  "2026-12-06": { meals: [{ name: "", kcal: 100 },
                          { name: "owsianka", kcal: 440, protein: 15, carbs: 62, fat: 11 }] }
} };
const presets = M.frequentMeals(presetData, 5);
ok("nameless meals skipped", presets.length === 3, presets.map(x => x.name));
ok("case-insensitive merge counts 3", presets[0].name === "owsianka" && presets[0].count === 3, presets[0]);
ok("newest macros win for a repeated name", presets[0].kcal === 440 && presets[0].protein === 15, presets[0]);
ok("recent day beats older on equal count", presets[1].name === "Ryż z kurczakiem", presets[1]);
ok("limit honoured", M.frequentMeals(presetData, 1).length === 1);
ok("empty data has no presets", M.frequentMeals({}, 5).length === 0 && M.frequentMeals(null, 5).length === 0);
ok("malformed meals do not throw", M.frequentMeals({ days: { "2026-12-06": { meals: [null, { name: "X", kcal: 5 }] } } }, 5).length === 1);

// ------------------------------------------------------------ Faza 4 brain

console.log("burn and net kcal (Faza 4):");
const oneDay = { meals: [{ name: "a", kcal: 500, protein: 0, carbs: 0, fat: 0, time: "08:00" }],
  workouts: [{ name: "push", minutes: 45, time: "17:00" }], water: 500, weight: null };
const t6 = M.dayTotals(oneDay, 6);
ok("burned = minutes x coefficient", t6.burned === 45 * 6, t6);
ok("net = kcal - burned", t6.net === 500 - 270, t6);
ok("default coefficient when none is given", M.dayTotals(oneDay).burned === 45 * M.BURN_KCAL_PER_MIN, M.dayTotals(oneDay));
ok("coefficient 0 subtracts nothing", M.dayTotals(oneDay, 0).net === 500, M.dayTotals(oneDay, 0));
let heavy = M.dayTotals({ meals: [{ kcal: 100, time: "08:00" }], workouts: [{ minutes: 120 }] }, 6);
ok("net may go negative", heavy.net === 100 - 720, heavy);
ok("totals of nothing are zeroes", (() => { const z = M.dayTotals(null, 6); return z.kcal === 0 && z.net === 0 && z.burned === 0; })());

console.log("week window:");
const weekData = { days: {
  "2026-12-02": { meals: [{ kcal: 1000, time: "08:00" }], workouts: [], water: 0, weight: 90 },
  "2026-12-03": { meals: [{ kcal: 2000, time: "08:00" }], workouts: [{ minutes: 60 }], water: 0, weight: 91 },
  "2026-12-04": { meals: [], workouts: [], water: 0, weight: null }
}, goals: M.defaultGoals() };
const wk = M.weekStats(weekData, "2026-12-04", 6);
ok("window covers 7 days", wk.days.length === 7, wk.days.length);
ok("window totals add kcal and burn", wk.kcal === 3000 && wk.burned === 360 && wk.net === 2640, { k: wk.kcal, b: wk.burned, n: wk.net });
ok("averages use only days with food", wk.foodDays === 2 && wk.avgKcal === 1500 && wk.avgNet === 1320, { f: wk.foodDays, a: wk.avgKcal, an: wk.avgNet });
ok("per-day net is carried", wk.days[5].key === "2026-12-03" && wk.days[5].net === 2000 - 360, wk.days[5]);
ok("the window ends at today", wk.days[6].key === "2026-12-04", wk.days[6].key);
const wkEmpty = M.weekStats({ days: {} }, "2026-12-04", 6);
ok("an empty week averages to 0 instead of dividing by zero", wkEmpty.avgKcal === 0 && wkEmpty.foodDays === 0, wkEmpty);

console.log("streak record:");
const streakData = { days: {
  "2026-11-01": { meals: [{ kcal: 1, time: "08:00" }] },
  "2026-11-02": { meals: [{ kcal: 1, time: "08:00" }] },
  "2026-11-03": { meals: [{ kcal: 1, time: "08:00" }] },
  "2026-12-03": { meals: [{ kcal: 1, time: "08:00" }] },
  "2026-12-04": { meals: [{ kcal: 1, time: "08:00" }] }
} };
ok("best run is the longest, not the latest", M.bestStreakDays(streakData, "2026-12-04") === 3, M.bestStreakDays(streakData, "2026-12-04"));
ok("current streak is still the current one", M.streakDays(streakData, "2026-12-04") === 2, M.streakDays(streakData, "2026-12-04"));
ok("no days -> no record", M.bestStreakDays({ days: {} }, "2026-12-04") === 0);
ok("empty day objects do not count", M.bestStreakDays({ days: { "2026-12-04": { meals: [], workouts: [] } } }, "2026-12-04") === 0);
ok("best >= current always", M.bestStreakDays(streakData, "2026-12-04") >= M.streakDays(streakData, "2026-12-04"));

console.log("weight goal:");
const weightData = { days: {
  "2026-11-30": { weight: 89.5 }, "2026-12-02": { weight: 90.2 }, "2026-12-03": { weight: null }
} };
ok("latest weight walks back to the newest one", M.latestWeight(weightData, "2026-12-03").weight === 90.2, M.latestWeight(weightData, "2026-12-03"));
ok("no weight in the window -> null", M.latestWeight({ days: {} }, "2026-12-03").weight === null);
ok("weight goal 0 stays unset", M.parseData(JSON.stringify({ goals: { weightGoal: 0 } })).goals.weightGoal === 0);

console.log("entry times:");
ok("normalizeTime pads", M.normalizeTime("9:05", "00:00") === "09:05");
ok("normalizeTime keeps a good value", M.normalizeTime("17:45", "00:00") === "17:45");
ok("normalizeTime rejects garbage", M.normalizeTime("25:00", "08:00") === "08:00" && M.normalizeTime("9:", "08:00") === "08:00"
   && M.normalizeTime("", "08:00") === "08:00" && M.normalizeTime(null, "08:00") === "08:00");
ok("maxTimeOf reads both lists", M.maxTimeOf({ meals: [{ time: "08:00" }], workouts: [{ time: "19:30" }] }) === "19:30");
ok("maxTimeOf of an empty day is empty", M.maxTimeOf({ meals: [], workouts: [] }) === "");
let nextTime = M.nextTimeFor({ days: { "2026-12-05": { meals: [{ time: "18:20" }], workouts: [] } } }, "2026-12-05", "12:00");
ok("next entry lands an hour after the last", nextTime === "19:20", nextTime);
ok("it does not run past midnight", M.nextTimeFor({ days: { "2026-12-05": { meals: [{ time: "23:30" }] } } }, "2026-12-05", "12:00") === "23:59");
ok("an empty day uses the caller's fallback", M.nextTimeFor({ days: {} }, "2026-12-05", "12:00") === "12:00");

console.log("import gate:");
const ownExport = M.serialize(M.parseData(JSON.stringify(
  { version: 2, goals: { kcal: 3000, burnPerMin: 9, weightGoal: 92.5 }, days: { "2026-12-04": { meals: [{ kcal: 500, time: "12:00" }] } } })));
const good = M.validateImport(ownExport);
ok("own export round-trips", good && good.goals.kcal === 3000 && good.goals.burnPerMin === 9
   && Object.keys(good.days).length === 1, good);
ok("garbage text rejected", M.validateImport("nope") === null && M.validateImport("") === null
   && M.validateImport(null) === null);
ok("JSON that is not fittrack data rejected", M.validateImport("[]") === null
   && M.validateImport("null") === null && M.validateImport('"hi"') === null
   && M.validateImport(JSON.stringify({ goals: { kcal: 1 } })) === null
   && M.validateImport(JSON.stringify({ days: {} })) === null
   && M.validateImport(JSON.stringify({ days: [], goals: [] })) === null);
ok("import is normalized like a parse", (() => {
  const n = M.validateImport(JSON.stringify({ goals: { kcal: 5e9, water: -5 }, days: { "2026-12-04": { meals: [{ kcal: 1e9, time: "12:00" }] } } }));
  return n.goals.kcal === M.LIMITS.goalKcalMax && n.goals.water === 0
     && n.days["2026-12-04"].meals[0].kcal === M.LIMITS.kcalMax;
})());
ok("dayCount counts real days only", M.dayCount(M.parseData(
  JSON.stringify({ days: { "2026-12-04": {}, "2026-12-05": { meals: [{ kcal: 10, time: "08:00" }] } } }))) === 2
   && M.dayCount(null) === 0 && M.dayCount({}) === 0);

console.log("read window vs archive (v3):");
const today = M.dayKey(new Date());
const fresh = M.shiftKey(today, -3);
const edge = M.shiftKey(today, -(M.WINDOW_DAYS - 1)); // last day inside the view
const past = M.shiftKey(today, -(M.WINDOW_DAYS + 250)); // far outside it
const kept = M.parseData(JSON.stringify({
  version: 2,
  goals: { kcal: 2500 },
  days: {
    [fresh]: { meals: [{ id: "a", kcal: 500, time: "08:00", name: "fresh" }] },
    [edge]: { meals: [{ id: "b", kcal: 400, time: "08:00", name: "edge" }] },
    [past]: { meals: [{ id: "c", kcal: 300, time: "08:00", name: "old" }],
      workouts: [{ id: "d", minutes: 60, time: "18:00", name: "old lift" }] }
  }
}));
ok("an old day is archived, not dropped", !!kept.archive[past]
   && kept.archive[past].meals[0].name === "old", kept.archive);
ok("the day at the window edge stays in the view", kept.days[edge] !== undefined);
ok("dayCount reads the window, archiveCount the rest", M.dayCount(kept) === 2
   && M.archiveCount(kept) === 1, [M.dayCount(kept), M.archiveCount(kept)]);
const rewritten = JSON.parse(M.serialize(M.withWater(kept, fresh, 500)));
ok("the next write still carries the archived day", rewritten.archive[past] !== undefined,
   Object.keys(rewritten));
ok("the next write does not shove it back into days", rewritten.days[past] === undefined);
ok("the archived day keeps its normalized shape", rewritten.archive[past].workouts[0].minutes === 60);
ok("week stats read the window only", M.weekStats(kept, today, 9).kcal === 500,
   M.weekStats(kept, today, 9).kcal);
ok("presets ignore the archive", M.frequentMeals(kept, 5).every(function (p) { return p.name !== "old" }),
   M.frequentMeals(kept, 5));
const chain = { version: 3, goals: M.defaultGoals(),
  days: { [edge]: { meals: [{ kcal: 10, time: "08:00" }] } },
  archive: { [M.shiftKey(edge, -1)]: { meals: [{ kcal: 10, time: "08:00" }] },
    [M.shiftKey(edge, -2)]: { meals: [{ kcal: 10, time: "08:00" }] } } };
ok("best streak counts the window, not the archive", M.bestStreakDays(chain, today) === 1,
   M.bestStreakDays(chain, today));
ok("a streak walked from the edge stops at the window", M.streakDays(chain, edge) === 1,
   M.streakDays(chain, edge));
const healed = M.parseData(JSON.stringify({ version: 3, goals: {}, days: {},
  archive: { [fresh]: { meals: [{ kcal: 10, time: "08:00" }] } } }));
ok("an archive entry inside the window walks back into days",
   healed.days[fresh] !== undefined && healed.archive[fresh] === undefined, healed);
const dup = M.parseData(JSON.stringify({ version: 3, goals: {},
  days: { [past]: { meals: [{ kcal: 1, time: "08:00" }] } },
  archive: { [past]: { meals: [{ kcal: 999, time: "08:00" }] } } }));
ok("a key kept under both maps is stored once", M.dayCount(dup) + M.archiveCount(dup) === 1,
   [M.dayCount(dup), M.archiveCount(dup)]);
ok("the days copy wins over the archive copy", dup.archive[past].meals[0].kcal === 1,
   dup.archive[past]);
const purged = M.clearArchive(kept);
ok("clearArchive empties the archive only", M.archiveCount(purged) === 0
   && M.dayCount(purged) === 2 && purged.goals.kcal === 2500, purged.goals);
ok("clearArchive does not touch the source data", M.archiveCount(kept) === 1);
ok("import keeps archived days", (() => {
  const n = M.validateImport(M.serialize(kept));
  return n && M.dayCount(n) === 2 && M.archiveCount(n) === 1;
})());

console.log("\n" + pass + " passed, " + fail + " failed");
process.exit(fail ? 1 : 0);
