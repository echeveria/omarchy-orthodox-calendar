import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// An Orthodox cross in the bar. Clicking it opens the church calendar for the
// day: feasts, saints and readings from orthocal.info, and the fasting rule
// from OCMA-API's yearly files, both kept for the session.
BarWidget {
  id: root
  moduleName: "stoyan.orthodox-calendar"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  // "auto" lets the language decide: the churches that speak Russian keep the
  // old calendar. A calendar chosen outright always stands.
  readonly property string calendarMode: Model.calendarMode(setting("calendar", "Auto"))
  readonly property bool oldCalendar: Model.usesOldCalendar(calendarMode, strings.language)
  readonly property bool backgroundRefresh: setting("backgroundRefresh", true) !== false

  property bool popupOpen: false
  // Which of the card's two lists is open: "calendar", "language" or neither.
  property string openList: ""
  property var today: Model.today()
  property var shownDate: today
  // Parsed days by Model.key(); replaced whole on every change so bindings see it.
  property var days: ({})
  property string failedKey: ""
  // OCMA year files by Model.yearKey(), each a map from civil date to its rule.
  property var years: ({})
  property string failedYear: ""

  readonly property string shownKey: Model.key(oldCalendar, shownDate)
  readonly property var shownDay: days[shownKey] || null
  readonly property var todayDay: days[Model.key(oldCalendar, today)] || null
  readonly property bool failed: failedKey === shownKey && !shownDay
  // OCMA's rule for the day; while it is missing the card falls back to the
  // fasting fields orthocal sends with the day.
  readonly property var shownFast: Model.fastFor(years, oldCalendar, shownDate)
  readonly property var todayFast: Model.fastFor(years, oldCalendar, today)
  // The language setting, as a catalog code; empty follows Omarchy's language.
  readonly property string languageOverride: Model.languageCode(setting("language", "System"))
  readonly property var dateLocale: Qt.locale(languageOverride !== "" ? languageOverride : Commons.I18n.formatLocale)
  readonly property color textColor: Commons.Color.popups.text
  readonly property color mutedColor: Util.alpha(Commons.Color.popups.text, 0.6)

  // open/close/opened are what `omarchy-shell shell summon|hide|toggle` look for,
  // so the card can be bound to a key.
  readonly property bool opened: popupOpen
  function open() { if (!popupOpen) toggle() }
  function close() { popupOpen = false; openList = "" }

  function toggle() {
    if (popupOpen) { close(); return }
    today = Model.today()
    shownDate = today
    failedKey = ""
    popupOpen = true
    pump()
  }

  function go(delta) {
    shownDate = delta === 0 ? Model.today() : Model.shift(shownDate, delta)
    failedKey = ""
    pump()
  }

  function retry() {
    failedKey = ""
    failedYear = ""
    pump()
  }

  // Fetch the day somebody is looking at, or today's for the tooltip. One
  // request at a time; whatever is wanted when it lands is fetched next.
  function pump() {
    var date = popupOpen ? shownDate : (backgroundRefresh ? today : null)
    if (!date) return
    pumpYear(date)
    if (fetcher.running) return
    var wanted = Model.key(oldCalendar, date)
    if (days[wanted] || failedKey === wanted) return
    var address = Model.url(oldCalendar, date)
    if (address === "") return
    fetcher.key = wanted
    fetcher.date = date
    fetcher.command = ["curl", "-fsS", "--proto", "=https", "--max-time", "10",
      "--max-filesize", String(Model.MAX_RESPONSE_CHARS), "-H", "Accept: application/json", address]
    fetcher.running = true
  }

  function receive(wanted, date, raw) {
    var day = Model.parseDay(String(raw || ""), date)
    if (day) {
      var next = ({})
      var kept = Object.keys(days)
      // A session that pages through months keeps the last few dozen days.
      for (var i = Math.max(0, kept.length - 60); i < kept.length; i++) next[kept[i]] = days[kept[i]]
      next[wanted] = day
      days = next
    } else {
      failedKey = wanted
    }
    Qt.callLater(root.pump)
  }

  function pumpYear(date) {
    if (yearFetcher.running) return
    var year = Model.fastYear(oldCalendar, date)
    var wanted = Model.yearKey(oldCalendar, year)
    if (years[wanted] || failedYear === wanted) return
    var address = Model.yearUrl(oldCalendar, year)
    if (address === "") return
    yearFetcher.key = wanted
    yearFetcher.year = year
    yearFetcher.command = ["curl", "-fsS", "--proto", "=https", "--max-time", "15",
      "--max-filesize", String(Model.MAX_YEAR_CHARS), "-H", "Accept: application/json", address]
    yearFetcher.running = true
  }

  function receiveYear(wanted, year, raw) {
    var parsed = Model.parseYear(String(raw || ""), year)
    if (parsed) {
      var next = ({})
      var kept = Object.keys(years)
      for (var i = Math.max(0, kept.length - 3); i < kept.length; i++) next[kept[i]] = years[kept[i]]
      next[wanted] = parsed
      years = next
    } else {
      failedYear = wanted
    }
    Qt.callLater(root.pump)
  }

  function fastSummary(day) {
    if (!Model.isFast(day)) return strings.t("fast.none")
    return strings.t("fast.level." + day.fastLevel, day.fastLevelDesc)
  }

  // The tooltip's word on the fast: OCMA's when it has arrived.
  function fastHeadline(fast, day) {
    if (!fast) return fastSummary(day)
    if (fast.laymen === 1) return strings.t("ocma.level.1")
    return fast.season === 12 ? strings.t("ocma.level." + fast.laymen)
      : strings.t("ocma.season_rule").arg(strings.t("ocma.season." + fast.season)).arg(strings.t("ocma.level." + fast.laymen))
  }

  function fastException(day) {
    return strings.t("fast.exception." + day.fastException, day.fastExceptionDesc)
  }

  function abstentions(day) {
    var names = []
    for (var i = 0; i < day.abstentions.length; i++) names.push(strings.t("food." + day.abstentions[i]))
    return strings.t("fast.abstain").arg(names.join(", "))
  }

  // Saved like any other widget setting, so it holds across restarts. The
  // value must be one of the widget's own, never text from outside.
  function choose(key, value, allowed) {
    if (!root.bar || allowed.indexOf(value) === -1) return
    root.bar.run("omarchy bar set " + root.moduleName + " " + key + " '" + value + "'")
  }

  // A language under its own name; the desktop's choice under the catalog's word for it.
  function languageName(choice) {
    return choice.code === "" ? strings.t("language.system") : choice.name
  }

  function bookName(key) { return strings.t("book." + key, "") }

  function readingSource(source) {
    var whole = strings.t(Model.readingKey(source), "")
    if (whole !== "") return whole
    var parts = Model.sourceParts(source)
    var names = []
    for (var i = 0; i < parts.length; i++) {
      var name = strings.t(parts[i].key, "")
      if (name === "" && parts[i].numberedKey !== "") {
        var pattern = strings.t(parts[i].numberedKey, "")
        if (pattern !== "") name = pattern.arg(parts[i].n)
      }
      names.push(name !== "" ? name : parts[i].text)
    }
    return names.join(", ")
  }

  function readingLine(reading) {
    var reference = Model.localizeReference(reading.display, root.bookName)
    if (reading.source === "") return reference
    return strings.t("reading.line").arg(root.readingSource(reading.source)).arg(reference)
  }

  // orthocal's title for the day in the catalog's language, where the catalog
  // knows the name or the pattern; otherwise as it came.
  function localTitle(title) {
    var named = strings.t(Model.titleKey(title), "")
    if (named !== "") return named
    var rule = Model.titleRule(title)
    var pattern = rule ? strings.t(rule.key, "") : ""
    if (pattern === "") return title
    return rule.weekday !== "" ? pattern.arg(strings.t("weekday." + rule.weekday, rule.weekday)).arg(rule.n) : pattern.arg(rule.n)
  }

  // What the day is called: a feast the catalog names, else a day with a name
  // of its own (Lazarus Saturday), else orthocal's summary.
  function headline(day) {
    if (!day) return ""
    var keys = Model.feastKeys(day)
    var feasts = []
    for (var i = 0; i < keys.length; i++) {
      var feast = strings.t(keys[i], "")
      if (feast !== "") feasts.push(feast)
    }
    if (feasts.length > 0) return feasts.join(" · ")
    var named = strings.t(Model.titleKey(day.weekTitle), "")
    return named !== "" ? named : day.title
  }

  onOldCalendarChanged: { failedKey = ""; failedYear = ""; pump() }
  onBackgroundRefreshChanged: pump()
  Component.onCompleted: pump()

  Strings { id: strings; directory: Qt.resolvedUrl("i18n"); override: root.languageOverride }

  Process {
    id: fetcher
    property string key: ""
    property var date: null
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.receive(fetcher.key, fetcher.date, text)
    }
  }

  Process {
    id: yearFetcher
    property string key: ""
    property int year: 0
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.receiveYear(yearFetcher.key, yearFetcher.year, text)
    }
  }

  // Fires once a day, just past midnight, to turn the page.
  Timer {
    interval: Model.msUntilTomorrow(new Date())
    running: root.backgroundRefresh || root.popupOpen
    onTriggered: {
      root.today = Model.today()
      interval = Model.msUntilTomorrow(new Date())
      restart()
      root.pump()
    }
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    hasVisualContent: true
    fixedWidth: root.vertical ? -1 : Style.bar.iconSlot
    fixedHeight: root.vertical ? Style.bar.iconSlot : -1
    tooltipText: root.popupOpen ? "" : (root.todayDay
      ? Model.plain(strings.t("tooltip.day").arg(root.headline(root.todayDay)).arg(root.fastHeadline(root.todayFast, root.todayDay)))
      : strings.t("tooltip"))
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.MiddleButton) root.retry()
      else root.toggle()
    }

    OrthodoxCross {
      anchors.centerIn: parent
      size: Style.bar.iconCanvas
      color: button.foreground
      scale: button.pressScale
    }
  }

  component Line: Text {
    width: parent ? parent.width : implicitWidth
    textFormat: Text.PlainText
    wrapMode: Text.Wrap
    color: root.textColor
    font.family: Style.font.family
    font.pixelSize: Style.font.body
  }

  component FooterButton: Rectangle {
    id: footerButton
    property string label: ""
    property bool lit: false
    signal activated()
    implicitWidth: footerLabel.implicitWidth + Style.spacing.lg * 2
    implicitHeight: footerLabel.implicitHeight + Style.spacing.sm * 2
    width: implicitWidth
    height: implicitHeight
    radius: Style.space(6)
    color: footerMouse.containsMouse || lit ? Style.hoverFill : Style.normalFill
    Text {
      id: footerLabel
      anchors.centerIn: parent
      textFormat: Text.PlainText
      text: footerButton.label
      color: root.mutedColor
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
    }
    MouseArea {
      id: footerMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: footerButton.activated()
    }
  }

  component NavButton: Rectangle {
    id: nav
    property string glyph: ""
    signal activated()
    width: Style.space(24)
    height: Style.space(24)
    radius: Style.space(6)
    color: navMouse.containsMouse ? Style.hoverFill : "transparent"
    scale: navMouse.pressed ? 0.94 : 1
    Behavior on scale {
      NumberAnimation { duration: Style.duration(120); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
    }
    Text {
      anchors.centerIn: parent
      textFormat: Text.PlainText
      text: nav.glyph
      color: root.textColor
      font.family: Style.font.family
      font.pixelSize: Style.font.title
    }
    MouseArea {
      id: navMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: nav.activated()
    }
  }

  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: popup.fittedContentWidth(Style.space(340))
    contentHeight: popup.fittedContentHeight(column.implicitHeight)

    Flickable {
      anchors.fill: parent
      contentWidth: width
      contentHeight: column.implicitHeight
      clip: contentHeight > height
      boundsBehavior: Flickable.StopAtBounds

      Column {
        id: column
        width: parent.width
        spacing: Style.spacing.lg

        Item {
          width: parent.width
          implicitHeight: Math.max(heading.implicitHeight, navigation.implicitHeight)
          height: implicitHeight

          OrthodoxCross {
            id: headingCross
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            size: Style.space(26)
            width: Style.space(20)
            color: Commons.Color.accent
          }

          Column {
            id: heading
            anchors.left: headingCross.right
            anchors.leftMargin: Style.spacing.lg
            anchors.right: navigation.left
            anchors.rightMargin: Style.spacing.md
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.spacing.xxs

            Line {
              // Some locales write weekdays small; a heading starts with a capital.
              text: Model.capitalized(root.dateLocale.toString(new Date(root.shownDate.y, root.shownDate.m - 1, root.shownDate.d, 12), "dddd, d MMMM yyyy"))
              font.pixelSize: Style.font.subtitle
              font.bold: true
            }
            Line {
              visible: root.oldCalendar && root.shownDay !== null
              // A leap year, so the old calendar's 29 February has a name.
              text: root.shownDay
                ? strings.t("old_style").arg(root.dateLocale.toString(new Date(2000, root.shownDay.churchMonth - 1, root.shownDay.churchDay, 12), "d MMMM"))
                : ""
              color: root.mutedColor
              font.pixelSize: Style.font.bodySmall
            }
          }

          Row {
            id: navigation
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.spacing.xxs

            NavButton { glyph: Commons.I18n.rightToLeft ? "›" : "‹"; onActivated: root.go(-1) }
            NavButton {
              glyph: "•"
              opacity: Model.sameDay(root.shownDate, root.today) ? 0.35 : 1
              onActivated: root.go(0)
            }
            NavButton { glyph: Commons.I18n.rightToLeft ? "‹" : "›"; onActivated: root.go(1) }
          }
        }

        PanelSeparator { foreground: root.textColor }

        Line {
          visible: !root.shownDay && !root.failed
          text: strings.t("loading")
          color: root.mutedColor
        }

        Line {
          visible: root.failed
          text: strings.t("error")
          color: Commons.Color.urgent
          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.retry()
          }
        }

        Column {
          visible: root.shownDay !== null
          width: parent.width
          spacing: Style.spacing.xs

          // On an ordinary day orthocal's summary is only the saints run
          // together, and they have a section of their own below; then the
          // day's own title leads instead.
          Line {
            id: headlineLine
            visible: root.shownDay !== null && !Model.repeatsSaints(text, root.shownDay)
            text: root.headline(root.shownDay)
            font.pixelSize: Style.font.subtitle
            font.bold: true
          }
          Line {
            visible: text !== "" && (!headlineLine.visible || text !== headlineLine.text)
            text: root.shownDay ? root.localTitle(root.shownDay.weekTitle) : ""
            color: headlineLine.visible ? root.mutedColor : root.textColor
            font.pixelSize: headlineLine.visible ? Style.font.body : Style.font.subtitle
            font.bold: !headlineLine.visible
          }
          Line {
            visible: root.shownDay !== null && root.shownDay.tone > 0
            text: root.shownDay ? strings.t("tone").arg(Commons.I18n.formatNumber(root.shownDay.tone)) : ""
            color: root.mutedColor
          }
          Line {
            // The phase on its own day; on the days between, the one coming.
            readonly property var coming: root.shownFast !== null && root.shownFast.moon === 0
              ? Model.nextMoon(root.years, root.oldCalendar, root.shownDate) : null
            visible: root.shownFast !== null && (root.shownFast.moon > 0 || coming !== null)
            text: !visible ? "" : (root.shownFast.moon > 0 ? strings.t("moon." + root.shownFast.moon)
              : strings.t("moon.next").arg(strings.t("moon." + coming.moon))
                  .arg(root.dateLocale.toString(new Date(coming.date.y, coming.date.m - 1, coming.date.d, 12), "d MMMM")))
            color: root.mutedColor
          }
        }

        Column {
          visible: root.shownDay !== null
          width: parent.width
          spacing: Style.spacing.xs

          PanelSectionHeader { text: strings.t("section.fast"); foreground: root.textColor }

          // OCMA's rule: what laypeople keep, the season, and the monastic
          // rule where it is stricter or looser.
          Line {
            visible: root.shownFast !== null
            text: visible ? strings.t("ocma.level." + root.shownFast.laymen) : ""
            font.bold: visible && root.shownFast.laymen > 1
            color: visible && root.shownFast.laymen > 1 ? Commons.Color.accent : root.textColor
          }
          Line {
            visible: root.shownFast !== null && root.shownFast.season !== 12
            text: visible ? strings.t("ocma.season." + root.shownFast.season) : ""
          }
          Line {
            visible: root.shownFast !== null && root.shownFast.monks !== root.shownFast.laymen
            text: visible ? strings.t("ocma.monks").arg(strings.t("ocma.level." + root.shownFast.monks)) : ""
            color: root.mutedColor
          }

          // Until that file arrives, or if it cannot be had: orthocal's.
          Line {
            visible: root.shownFast === null
            text: root.shownDay && visible ? root.fastSummary(root.shownDay) : ""
            font.bold: Model.isFast(root.shownDay)
            color: Model.isFast(root.shownDay) ? Commons.Color.accent : root.textColor
          }
          Line {
            visible: root.shownFast === null && Model.hasFastException(root.shownDay)
            text: visible ? root.fastException(root.shownDay) : ""
          }
          Line {
            visible: root.shownFast === null && root.shownDay !== null && root.shownDay.abstentions.length > 0
            text: visible ? root.abstentions(root.shownDay) : ""
            color: root.mutedColor
          }
        }

        Column {
          visible: root.shownDay !== null && root.shownDay.feasts.length > 0
          width: parent.width
          spacing: Style.spacing.xs

          PanelSectionHeader { text: strings.t("section.feasts"); foreground: root.textColor }
          Repeater {
            model: root.shownDay ? root.shownDay.feasts : []
            Line { required property string modelData; text: modelData }
          }
        }

        Column {
          visible: root.shownDay !== null && root.shownDay.saints.length > 0
          width: parent.width
          spacing: Style.spacing.xs

          PanelSectionHeader { text: strings.t("section.saints"); foreground: root.textColor }
          Repeater {
            model: root.shownDay ? root.shownDay.saints : []
            Line { required property string modelData; text: modelData }
          }
        }

        Column {
          visible: root.shownDay !== null && root.shownDay.readings.length > 0
          width: parent.width
          spacing: Style.spacing.xs

          PanelSectionHeader { text: strings.t("section.readings"); foreground: root.textColor }
          Repeater {
            model: root.shownDay ? root.shownDay.readings : []
            Line { required property var modelData; text: root.readingLine(modelData) }
          }
        }

        // The card's own choices: which calendar the church keeps, and which
        // language the card speaks. Each is one small button; its choices
        // open in a list underneath, however many there are.
        Row {
          spacing: Style.spacing.sm

          FooterButton {
            label: strings.t("language.button").arg(strings.t(root.oldCalendar ? "calendar.old" : "calendar.new"))
            lit: root.openList === "calendar"
            onActivated: root.openList = root.openList === "calendar" ? "" : "calendar"
          }
          FooterButton {
            label: strings.t("language.button").arg(root.languageName(Model.languageChoice(root.languageOverride)))
            lit: root.openList === "language"
            onActivated: root.openList = root.openList === "language" ? "" : "language"
          }
        }

        Column {
          visible: root.openList === "calendar"
          width: parent.width

          Repeater {
            model: root.openList === "calendar" ? Model.CALENDAR_CHOICES : []
            PopupMenuRow {
              required property string modelData
              text: strings.t("calendar." + modelData.toLowerCase())
              checked: modelData.toLowerCase() === root.calendarMode
              onTriggered: {
                // Closing the list destroys this row, so take its value first.
                var picked = modelData
                root.choose("calendar", picked, Model.CALENDAR_CHOICES)
                root.openList = ""
              }
            }
          }
        }

        Column {
          visible: root.openList === "language"
          width: parent.width

          Repeater {
            model: root.openList === "language" ? Model.LANGUAGE_CHOICES : []
            PopupMenuRow {
              required property var modelData
              text: root.languageName(modelData)
              checked: modelData.code === root.languageOverride
              onTriggered: {
                var picked = modelData.setting
                root.choose("language", picked, Model.LANGUAGE_SETTINGS)
                root.openList = ""
              }
            }
          }
        }

        Line {
          text: strings.t("source")
          color: root.mutedColor
          font.pixelSize: Style.font.caption
        }
      }
    }
  }
}
