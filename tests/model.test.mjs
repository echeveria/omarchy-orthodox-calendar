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

console.log(checks + " checks passed")
