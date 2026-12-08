// Run with: node tests/model.test.mjs
// Loads Model.js the way QML does (a plain script) and checks what it lets through.
import { readFileSync } from "node:fs"
import { dirname, join } from "node:path"
import { fileURLToPath } from "node:url"
import vm from "node:vm"
import assert from "node:assert/strict"

const root = join(dirname(fileURLToPath(import.meta.url)), "..")
const M = vm.createContext({})
vm.runInContext(readFileSync(join(root, "Model.js"), "utf8"), M)

const day = { y: 2026, m: 12, d: 8 }
const sample = {
  julian_day_number: 2461383, year: 2026, month: 12, day: 8, tone: 2,
  titles: ["Tuesday of the 28th week after Pentecost"],
  summary_title: "Ven. Patapius of Thebes",
  feast_level: 0, feasts: null,
  fast_level: 5, fast_level_desc: "Nativity Fast",
  fast_exception: 1, fast_exception_desc: "Wine and Oil are Allowed",
  fast_abstentions: ["meat", "fish", "dairy", "eggs"],
  saints: ["Ven. Patapius of Thebes", "Holy Apostles Sosthenes and Apollos"],
  readings: [{ source: "Epistle", display: "2 Timothy 3.16-4.4", short_display: "2 Tim 3.16-4.4", passage: [] }]
}
const parse = (over, when) => M.parseDay(JSON.stringify(Object.assign({}, sample, over)), when || day)
let checks = 0
const check = (name, fn) => { fn(); checks++; console.log("ok  " + name) }

check("julian day number matches the API", () => {
  assert.equal(M.julianDayNumber(day), 2461383)
  assert.equal(M.julianDayNumber({ y: 2027, m: 4, d: 30 }), 2461526)
})

check("url is fixed-host https with integer path parts only", () => {
  assert.equal(M.url(false, day), "https://orthocal.info/api/gregorian/2026/12/8/")
  assert.equal(M.url(true, day), "https://orthocal.info/api/julian/2026/12/8/")
  assert.equal(M.url(false, { y: "2026/../x", m: 1, d: 1 }), "")
  assert.equal(M.url(false, { y: 2026, m: 13, d: 1 }), "")
})

check("a good day parses", () => {
  const parsed = parse({})
  assert.equal(parsed.title, "Ven. Patapius of Thebes")
  assert.equal(parsed.fastLevel, 5)
  assert.deepEqual(Array.from(parsed.abstentions), ["meat", "fish", "dairy", "eggs"])
  assert.equal(parsed.readings[0].display, "2 Timothy 3.16-4.4")
  assert.equal(M.hasFastException(parsed), true)
})

check("an answer for another day is refused", () => {
  assert.equal(parse({}, { y: 2026, m: 12, d: 9 }), null)
  assert.equal(parse({ julian_day_number: "2461383" }), null)
})

check("junk is refused", () => {
  for (const raw of ["", "<html>503</html>", "[]", "null", "{}", "x".repeat(M.MAX_RESPONSE_CHARS + 1)])
    assert.equal(M.parseDay(raw, day), null)
  assert.equal(parse({ summary_title: "", titles: [], saints: [], feasts: [] }), null)
})

check("text is bounded and stripped of control characters", () => {
  const parsed = parse({
    summary_title: "A\u0000B\nC\u2028D " + "x".repeat(1000),
    saints: Array.from({ length: 500 }, (_, i) => "Saint " + i),
    readings: Array.from({ length: 100 }, () => ({ source: "Gospel", display: "John 1.1" }))
  })
  assert.ok(parsed.title.startsWith("A B C D "))
  assert.ok(parsed.title.length <= M.MAX_TEXT)
  assert.equal(parsed.saints.length, M.MAX_ITEMS)
  assert.equal(parsed.readings.length, 12)
})

check("out-of-range numbers and unknown foods fall back", () => {
  const parsed = parse({ tone: 99, fast_level: 42, fast_exception: -3, feast_level: "8", month: 0, fast_abstentions: ["meat", "<b>", 7] })
  assert.equal(parsed.tone, 0)
  assert.equal(parsed.fastLevel, 0)
  assert.equal(parsed.fastException, 0)
  assert.equal(parsed.feastLevel, 0)
  assert.equal(parsed.churchMonth, 12)
  assert.deepEqual(Array.from(parsed.abstentions), ["meat"])
})

check("markup-shaped names stay text, and are defused for the bar tooltip", () => {
  const evil = '<img src="https://example.invalid/t"> &amp; <b>St X</b>'
  const parsed = parse({ summary_title: evil, saints: [evil], readings: [{ source: "<i>", display: evil }] })
  assert.equal(parsed.title, evil)
  for (const text of [M.plain(parsed.title), M.plain(parsed.saints[0])]) {
    assert.ok(!/[<>&]/.test(text))
  }
  assert.equal(M.readingKey(parsed.readings[0].source), "reading.i")
  assert.equal(M.readingKey("Matins Gospel"), "reading.matins_gospel")
})

check("dates step across months and years", () => {
  assert.deepEqual({ ...M.shift({ y: 2026, m: 12, d: 31 }, 1) }, { y: 2027, m: 1, d: 1 })
  assert.deepEqual({ ...M.shift({ y: 2028, m: 3, d: 1 }, -1) }, { y: 2028, m: 2, d: 29 })
  assert.equal(M.key(true, day), "old:2026-12-08")
  assert.ok(M.msUntilTomorrow(new Date(2026, 11, 8, 23, 59, 59)) <= 6000)
})

// A year file shaped like OCMA's: every day of `year`, keyed by the calendar's own date.
function yearFile(year, shiftDays, over) {
  const months = {}
  for (let m = 1; m <= 12; m++) {
    months[m] = {}
    const last = new Date(year, m, 0).getDate()
    for (let d = 1; d <= last; d++) {
      const civil = new Date(year, m - 1, d + shiftDays, 12)
      months[m][d] = {
        date_new: civil.getFullYear() + "-" + (civil.getMonth() + 1) + "-" + civil.getDate(),
        fasting_season_index: "12", fasting_laymen_index: "1", fasting_monks_index: "2", moon_phase_index: ""
      }
    }
  }
  if (over) over(months)
  return JSON.stringify({ [year]: months })
}

check("civil days convert to the Julian calendar", () => {
  assert.deepEqual({ ...M.julianDate(day) }, { y: 2026, m: 11, d: 25 })
  assert.deepEqual({ ...M.julianDate({ y: 2027, m: 1, d: 13 }) }, { y: 2026, m: 12, d: 31 })
  assert.equal(M.fastYear(true, { y: 2027, m: 1, d: 13 }), 2026)
  assert.equal(M.fastYear(false, { y: 2027, m: 1, d: 13 }), 2027)
  assert.equal(M.yearUrl(false, 2026), "https://ocma-api-e9870f.gitlab.io/data/new/2026.json")
  assert.equal(M.yearUrl(true, 2026), "https://ocma-api-e9870f.gitlab.io/data/old/2026.json")
  assert.equal(M.yearUrl(false, 1900), "")
  assert.equal(M.yearUrl(false, "2026/../x"), "")
})

check("a year file gives each civil day its fasting rule", () => {
  const raw = yearFile(2026, 0, months => Object.assign(months[12][8], {
    fasting_season_index: "10", fasting_laymen_index: "4", fasting_monks_index: "5", moon_phase_index: "3" }))
  const years = { "new:2026": M.parseYear(raw, 2026) }
  assert.deepEqual({ ...M.fastFor(years, false, day) }, { season: 10, laymen: 4, monks: 5, moon: 3 })
  assert.deepEqual({ ...M.fastFor(years, false, { y: 2026, m: 1, d: 1 }) }, { season: 12, laymen: 1, monks: 2, moon: 0 })
  assert.equal(M.fastFor(years, false, { y: 2027, m: 1, d: 1 }), null)
  assert.equal(M.fastFor(years, true, day), null)
})

check("an old-calendar file is read by civil date", () => {
  const years = { "old:2026": M.parseYear(yearFile(2026, 13), 2026) }
  assert.ok(M.fastFor(years, true, { y: 2027, m: 1, d: 13 }))
  assert.ok(M.fastFor(years, true, { y: 2026, m: 1, d: 14 }))
  assert.equal(M.fastFor(years, true, { y: 2026, m: 1, d: 13 }), null)
})

check("a wrong, broken or hostile year file is refused or trimmed", () => {
  assert.equal(M.parseYear(yearFile(2025, 0), 2026), null)
  for (const raw of ["", "<html>", "[]", '{"2026":[]}', '{"2026":{"1":{"1":{}}}}', "x".repeat(M.MAX_YEAR_CHARS + 1)])
    assert.equal(M.parseYear(raw, 2026), null)
  const parsed = M.parseYear(yearFile(2026, 0, months => {
    Object.assign(months[12][8], { fasting_laymen_index: "<b>9</b>" })
    Object.assign(months[12][9], { fasting_season_index: "99", fasting_monks_index: 4, moon_phase_index: "7", fasting_laymen_index: "5" })
    Object.assign(months[12][10], { date_new: "__proto__" })
  }), 2026)
  assert.equal(parsed["2026-12-8"], undefined)
  assert.deepEqual({ ...parsed["2026-12-9"] }, { season: 12, laymen: 5, monks: 5, moon: 0 })
  assert.equal(Object.keys(parsed).length, 363)
})

const bg = JSON.parse(readFileSync(join(root, "i18n/bg.json"), "utf8"))
const book = key => bg["book." + key] || ""

check("the language setting maps to a catalog code, or follows the system", () => {
  assert.equal(M.languageCode("Български"), "bg")
  assert.equal(M.languageCode(" english "), "en")
  for (const other of ["System", "", undefined, null, "../../etc", "<b>"]) assert.equal(M.languageCode(other), "")
})

check("numbered day titles are recognised", () => {
  const rule = title => { const r = M.titleRule(title); return r && [r.key, r.weekday, r.n] }
  assert.deepEqual(rule("Tuesday of the 28th week after Pentecost"), ["title.week_after_pentecost", "tuesday", 28])
  assert.deepEqual(rule("33rd Sunday after Pentecost"), ["title.sunday_after_pentecost", "", 33])
  assert.deepEqual(rule("Monday of the Second Week of Lent"), ["title.week_of_lent", "monday", 2])
  assert.deepEqual(rule("Fifth Sunday of Lent"), ["title.sunday_of_lent", "", 5])
  assert.deepEqual(rule("Fourth Saturday of Lent"), ["title.saturday_of_lent", "", 4])
  assert.deepEqual(rule("Wednesday of the 4th Sunday of Pascha"), ["title.week_of_pascha", "wednesday", 4])
  assert.deepEqual(rule("7th Sunday of Pascha"), ["title.sunday_of_pascha", "", 7])
  for (const other of ["Lazarus Saturday", "", "Zeroth Sunday of Lent", "999th Sunday after Pentecost", "<b>1st Sunday after Pentecost</b>"])
    assert.equal(M.titleRule(other), null)
  assert.equal(M.titleKey("Palm Sunday: Entrance of Our Lord into Jerusalem"), "title.palm_sunday_entrance_of_our_lord_into_jerusalem")
  for (const rule of M.TITLE_RULES) assert.ok(bg[rule[1]], rule[1])
  for (const named of ["Lazarus Saturday", "Holy Pascha", "Great and Holy Friday", "Bright Monday"]) assert.ok(bg[M.titleKey(named)], named)
})

check("feasts are keyed by Pascha distance and by church date", () => {
  const parsed = parse({ pascha_distance: 257, month: 12, day: 25 })
  assert.deepEqual(Array.from(M.feastKeys(parsed)), ["feast.movable.257", "feast.fixed.12-25"])
  assert.equal(bg["feast.fixed.12-25"], "Рождество Христово")
  assert.deepEqual(Array.from(M.feastKeys(parse({ pascha_distance: "x" }))), ["feast.fixed.12-8"])
  assert.deepEqual(Array.from(M.feastKeys(null)), [])
})

check("book names in a reference are swapped, and nothing else", () => {
  const ref = text => M.localizeReference(text, book)
  assert.equal(ref("2 Timothy 3.16-4.4"), "2 Тимотей 3.16-4.4")
  assert.equal(ref("John 11.1-45"), "Йоан 11.1-45")
  assert.equal(ref("1 John 2.7-17"), "1 Йоан 2.7-17")
  assert.equal(ref("4[2] Kings 4.8-37"), "4 Царства 4.8-37")
  assert.equal(ref("Composite 1 - Genesis 17.1-2, 4"), "Сборно четиво 1 - Битие 17.1-2, 4")
  assert.equal(ref("Jeremiah (Baruch 3.36-4.4)"), "Иеремия (Варух 3.36-4.4)")
  assert.equal(ref("Matthew 26:2-20; Matt 26:21-39"), "Матей 26:2-20; Матей 26:21-39")
  assert.equal(ref("Johnson 1.1 <b>Mark</b>"), "Johnson 1.1 <b>Марк</b>")
  assert.equal(M.localizeReference("Luke 1.1", () => ""), "Luke 1.1")
  for (const name of M.BOOKS) assert.ok(book(M.slug(name)), name)
})

check("reading sources split into nameable parts", () => {
  const parts = source => Array.from(M.sourceParts(source), p => [p.key, p.numberedKey, p.n])
  assert.deepEqual(parts("6th Hour, Prophecy"), [["reading.6th_hour", "reading.hour_n", 6], ["reading.prophecy", "", 0]])
  assert.deepEqual(parts("11th Matins Gospel"), [["reading.11th_matins_gospel", "reading.matins_gospel_n", 11]])
  assert.deepEqual(parts("Vespers"), [["reading.vespers", "", 0]])
  assert.equal(M.sourceParts("a, b, c, d, e, f").length, 4)
})

check("a headline that only repeats the saints is recognised", () => {
  const plainDay = parse({ summary_title: "Ven. Patapius of Thebes; Holy Apostles Sosthenes and Apollos" })
  assert.equal(M.repeatsSaints(plainDay.title, plainDay), true)
  assert.equal(M.repeatsSaints("Рождество Христово", plainDay), false)
  assert.equal(M.repeatsSaints(plainDay.title, parse({ summary_title: "Ven. Patapius of Thebes; Holy Apostles Sosthenes and Apollos", titles: [] })), false)
  assert.equal(M.repeatsSaints("x", null), false)
})

check("the coming moon phase is found within the files in hand", () => {
  const years = { "new:2026": M.parseYear(yearFile(2026, 0, months => {
    months[12][9].moon_phase_index = "1"
    months[12][30].moon_phase_index = "4"
  }), 2026) }
  const next = M.nextMoon(years, false, day)
  assert.deepEqual([next.moon, { ...next.date }], [1, { y: 2026, m: 12, d: 9 }])
  assert.equal(M.nextMoon(years, false, { y: 2026, m: 12, d: 10 }), null)
  assert.equal(M.nextMoon(years, false, { y: 2026, m: 12, d: 30 }), null)
  assert.equal(M.nextMoon({}, false, day), null)
})

check("the card's switches offer only the settings' own values", () => {
  for (const choice of M.LANGUAGE_CHOICES) {
    assert.ok(M.LANGUAGE_SETTINGS.includes(choice.setting))
    assert.equal(M.languageCode(choice.setting), choice.code)
  }
  for (const value of [...M.LANGUAGE_SETTINGS, ...M.CALENDAR_CHOICES]) assert.ok(!/['"\\$`;|&<>\s]/.test(value), value)
  for (const other of ["", "system", "'; rm -rf ~ #"]) assert.ok(!M.LANGUAGE_SETTINGS.includes(other))
})

check("the calendar follows the language unless one is chosen", () => {
  assert.equal(M.calendarMode("Old"), "old")
  assert.equal(M.calendarMode(" new "), "new")
  for (const other of ["Auto", "", undefined, null, "julian", "<b>"]) assert.equal(M.calendarMode(other), "auto")
  assert.equal(M.usesOldCalendar("auto", "ru"), true)
  assert.equal(M.usesOldCalendar("auto", "sr-Latn"), true)
  assert.equal(M.usesOldCalendar("auto", "bg"), false)
  assert.equal(M.usesOldCalendar("auto", "en"), false)
  assert.equal(M.usesOldCalendar("auto", ""), false)
  assert.equal(M.usesOldCalendar("new", "ru"), false)
  assert.equal(M.usesOldCalendar("old", "bg"), true)
})

check("every translated catalog covers what the Bulgarian one does", () => {
  for (const code of ["ru"]) {
    const catalog = JSON.parse(readFileSync(join(root, "i18n", code + ".json"), "utf8"))
    for (const key of Object.keys(bg)) assert.ok(typeof catalog[key] === "string" && catalog[key] !== "", code + " lacks " + key)
    for (const name of M.BOOKS) assert.ok(catalog["book." + M.slug(name)], code + " lacks " + name)
    assert.ok(M.LANGUAGE_CHOICES.some(choice => choice.code === code))
  }
  assert.equal(M.languageCode("Русский"), "ru")
})

console.log(checks + " checks passed")
