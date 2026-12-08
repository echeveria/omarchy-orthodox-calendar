// Pure helpers for the Orthodox Calendar widget: dates, the request URL, and
// turning an orthocal.info response into a small, bounded, validated day.
// Nothing here touches QML, so tests/model.test.mjs runs it under node.

var MAX_RESPONSE_CHARS = 1048576
var MAX_ITEMS = 24
var MAX_TEXT = 240
var LINE_SEPARATOR = String.fromCharCode(0x2028)
var PARAGRAPH_SEPARATOR = String.fromCharCode(0x2029)
var FOODS = ["meat", "fish", "dairy", "eggs", "wine", "oil"]

function pad(n) { return (n < 10 ? "0" : "") + n }

function fromDate(date) {
  return { y: date.getFullYear(), m: date.getMonth() + 1, d: date.getDate() }
}

function today() { return fromDate(new Date()) }

function shift(day, delta) {
  return fromDate(new Date(day.y, day.m - 1, day.d + delta, 12))
}

function sameDay(a, b) { return !!a && !!b && a.y === b.y && a.m === b.m && a.d === b.d }

function key(oldCalendar, day) {
  return (oldCalendar ? "old:" : "new:") + day.y + "-" + pad(day.m) + "-" + pad(day.d)
}

function msUntilTomorrow(now) {
  var next = new Date(now.getFullYear(), now.getMonth(), now.getDate() + 1, 0, 0, 5)
  return Math.max(1000, next.getTime() - now.getTime())
}

// Julian day number of a civil (Gregorian) date; the API reports the same
// number, which lets a response be matched to the day that was asked for.
function julianDayNumber(day) {
  var a = Math.floor((14 - day.m) / 12)
  var y = day.y + 4800 - a
  var m = day.m + 12 * a - 3
  return day.d + Math.floor((153 * m + 2) / 5) + 365 * y + Math.floor(y / 4)
    - Math.floor(y / 100) + Math.floor(y / 400) - 32045
}

// The civil date goes in the path either way; "julian" answers with the old
// calendar's commemorations for that civil day.
function url(oldCalendar, day) {
  var y = Math.floor(Number(day.y)), m = Math.floor(Number(day.m)), d = Math.floor(Number(day.d))
  if (!(y >= 1583 && y <= 4099 && m >= 1 && m <= 12 && d >= 1 && d <= 31)) return ""
  return "https://orthocal.info/api/" + (oldCalendar ? "julian" : "gregorian") + "/" + y + "/" + m + "/" + d + "/"
}

function clean(value, max) {
  if (typeof value !== "string") return ""
  var text = value.replace(/[\x00-\x1f\x7f-\x9f]+/g, " ").split(LINE_SEPARATOR).join(" ").split(PARAGRAPH_SEPARATOR).join(" ")
    .replace(/\s+/g, " ").trim()
  var limit = max || MAX_TEXT
  return text.length > limit ? text.slice(0, limit - 1).trim() + "…" : text
}

function list(value, maxItems, maxText) {
  var out = []
  if (!Array.isArray(value)) return out
  for (var i = 0; i < value.length && out.length < (maxItems || MAX_ITEMS); i++) {
    var text = clean(value[i], maxText)
    if (text !== "") out.push(text)
  }
  return out
}

function intIn(value, low, high, fallback) {
  return typeof value === "number" && Math.floor(value) === value && value >= low && value <= high ? value : fallback
}

// Tooltips are drawn by the bar, whose text format the widget cannot set, so
// anything markup-shaped is defused before it gets there.
function plain(value) {
  return String(value === undefined || value === null ? "" : value)
    .replace(/&/g, "＆").replace(/</g, "‹").replace(/>/g, "›")
}

// null unless raw is the API's answer for exactly `day`.
function parseDay(raw, day) {
  if (typeof raw !== "string" || raw.length === 0 || raw.length > MAX_RESPONSE_CHARS) return null
  var data
  try { data = JSON.parse(raw) } catch (e) { return null }
  if (!data || typeof data !== "object" || Array.isArray(data)) return null
  if (data.julian_day_number !== julianDayNumber(day)) return null

  var titles = list(data.titles, 4)
  var feasts = list(data.feasts)
  var saints = list(data.saints)
  var title = clean(data.summary_title) || titles[0] || feasts[0] || saints[0] || ""
  if (title === "") return null

  var abstentions = []
  if (Array.isArray(data.fast_abstentions))
    for (var i = 0; i < FOODS.length; i++)
      if (data.fast_abstentions.indexOf(FOODS[i]) !== -1) abstentions.push(FOODS[i])

  var readings = []
  if (Array.isArray(data.readings))
    for (var r = 0; r < data.readings.length && readings.length < 12; r++) {
      var reading = data.readings[r]
      if (!reading || typeof reading !== "object") continue
      var display = clean(reading.display, 80) || clean(reading.short_display, 80)
      if (display !== "") readings.push({ source: clean(reading.source, 40), display: display })
    }

  return {
    churchMonth: intIn(data.month, 1, 12, day.m),
    churchDay: intIn(data.day, 1, 31, day.d),
    title: title,
    weekTitle: titles[0] || "",
    tone: intIn(data.tone, 0, 8, 0),
    feastLevel: intIn(data.feast_level, -1, 8, 0),
    feasts: feasts,
    saints: saints,
    fastLevel: intIn(data.fast_level, 0, 5, 0),
    fastException: intIn(data.fast_exception, 0, 11, 0),
    fastLevelDesc: clean(data.fast_level_desc, 60),
    fastExceptionDesc: clean(data.fast_exception_desc, 80),
    abstentions: abstentions,
    readings: readings
  }
}

function isFast(day) { return !!day && day.fastLevel > 0 }

// Exceptions 0 and 10 are the API's "nothing to add" markers.
function hasFastException(day) {
  return isFast(day) && day.fastException !== 0 && day.fastException !== 10 && day.fastExceptionDesc !== ""
}

function readingKey(source) {
  return "reading." + String(source || "").toLowerCase().replace(/[^a-z0-9]+/g, "_").replace(/^_+|_+$/g, "")
}

// --- OCMA-API: the fasting rule, one static file per church year ------------

var MAX_YEAR_CHARS = 2097152

// The Julian-calendar date of a civil day, from its Julian day number.
function julianDate(day) {
  var c = julianDayNumber(day) + 32082
  var d = Math.floor((4 * c + 3) / 1461)
  var e = c - Math.floor(1461 * d / 4)
  var m = Math.floor((5 * e + 2) / 153)
  return {
    y: d - 4800 + Math.floor(m / 10),
    m: m + 3 - 12 * Math.floor(m / 10),
    d: e - Math.floor((153 * m + 2) / 5) + 1
  }
}

// Old-calendar files are laid out by Julian date, so a civil day in early
// January sits in the previous year's file.
function fastYear(oldCalendar, day) {
  return oldCalendar ? julianDate(day).y : day.y
}

function yearKey(oldCalendar, year) { return (oldCalendar ? "old:" : "new:") + year }

function yearUrl(oldCalendar, year) {
  var y = Math.floor(Number(year))
  if (!(y >= 1924 && y <= 2099)) return ""
  return "https://ocma-api-e9870f.gitlab.io/data/" + (oldCalendar ? "old" : "new") + "/" + y + ".json"
}

function civilKey(day) { return day.y + "-" + day.m + "-" + day.d }

function index(value, low, high, fallback) {
  var n = typeof value === "string" && /^[0-9]{1,2}$/.test(value) ? Number(value) : NaN
  return n >= low && n <= high ? n : fallback
}

// A year file as a map from civil date ("2026-12-8") to that day's rule, or
// null unless it is the file for `year` and looks like one.
function parseYear(raw, year) {
  if (typeof raw !== "string" || raw.length === 0 || raw.length > MAX_YEAR_CHARS) return null
  var data
  try { data = JSON.parse(raw) } catch (e) { return null }
  var months = data && typeof data === "object" ? data[String(year)] : null
  if (!months || typeof months !== "object" || Array.isArray(months)) return null

  var out = {}
  var count = 0
  for (var m = 1; m <= 12; m++) {
    var days = months[String(m)]
    if (!days || typeof days !== "object") continue
    for (var d = 1; d <= 31; d++) {
      var entry = days[String(d)]
      if (!entry || typeof entry !== "object") continue
      var civil = typeof entry.date_new === "string" && /^[0-9]{4}-[0-9]{1,2}-[0-9]{1,2}$/.test(entry.date_new) ? entry.date_new : ""
      var laymen = index(entry.fasting_laymen_index, 1, 6, 0)
      if (civil === "" || laymen === 0) continue
      out[civil] = {
        season: index(entry.fasting_season_index, 1, 12, 12),
        laymen: laymen,
        monks: index(entry.fasting_monks_index, 1, 6, laymen),
        moon: index(entry.moon_phase_index, 1, 4, 0)
      }
      count++
    }
  }
  return count >= 300 ? out : null
}

function fastFor(years, oldCalendar, day) {
  var year = years ? years[yearKey(oldCalendar, fastYear(oldCalendar, day))] : null
  return year ? (year[civilKey(day)] || null) : null
}
