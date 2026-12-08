import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// An Orthodox cross in the bar. Clicking it opens the church calendar for the
// day -- feasts, saints, the fasting rule and the readings -- fetched from
// orthocal.info and kept for the session.
BarWidget {
  id: root
  moduleName: "stoyan.orthodox-calendar"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  readonly property bool oldCalendar: String(setting("calendar", "New")).toLowerCase().indexOf("old") === 0
  readonly property bool backgroundRefresh: setting("backgroundRefresh", true) !== false

  property bool popupOpen: false
  property var today: Model.today()
  property var shownDate: today
  // Parsed days by Model.key(); replaced whole on every change so bindings see it.
  property var days: ({})
  property string failedKey: ""

  readonly property string shownKey: Model.key(oldCalendar, shownDate)
  readonly property var shownDay: days[shownKey] || null
  readonly property var todayDay: days[Model.key(oldCalendar, today)] || null
  readonly property bool failed: failedKey === shownKey && !shownDay
  readonly property var dateLocale: Qt.locale(Commons.I18n.formatLocale)
  readonly property color textColor: Commons.Color.popups.text
  readonly property color mutedColor: Util.alpha(Commons.Color.popups.text, 0.6)

  // open/close/opened are what `omarchy-shell shell summon|hide|toggle` look for,
  // so the card can be bound to a key.
  readonly property bool opened: popupOpen
  function open() { if (!popupOpen) toggle() }
  function close() { popupOpen = false }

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
    pump()
  }

  // Fetch the day somebody is looking at, or today's for the tooltip. One
  // request at a time; whatever is wanted when it lands is fetched next.
  function pump() {
    if (fetcher.running) return
    var date = popupOpen ? shownDate : (backgroundRefresh ? today : null)
    if (!date) return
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

  function fastSummary(day) {
    if (!Model.isFast(day)) return strings.t("fast.none")
    return strings.t("fast.level." + day.fastLevel, day.fastLevelDesc)
  }

  function fastException(day) {
    return strings.t("fast.exception." + day.fastException, day.fastExceptionDesc)
  }

  function abstentions(day) {
    var names = []
    for (var i = 0; i < day.abstentions.length; i++) names.push(strings.t("food." + day.abstentions[i]))
    return strings.t("fast.abstain").arg(names.join(", "))
  }

  function readingLine(reading) {
    if (reading.source === "") return reading.display
    return strings.t("reading.line").arg(strings.t(Model.readingKey(reading.source), reading.source)).arg(reading.display)
  }

  onOldCalendarChanged: { failedKey = ""; pump() }
  onBackgroundRefreshChanged: pump()
  Component.onCompleted: pump()

  Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  Process {
    id: fetcher
    property string key: ""
    property var date: null
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.receive(fetcher.key, fetcher.date, text)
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
      ? Model.plain(strings.t("tooltip.day").arg(root.todayDay.title).arg(root.fastSummary(root.todayDay)))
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
              text: root.dateLocale.toString(new Date(root.shownDate.y, root.shownDate.m - 1, root.shownDate.d, 12), "dddd, d MMMM yyyy")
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

          Line {
            text: root.shownDay ? root.shownDay.title : ""
            font.pixelSize: Style.font.subtitle
            font.bold: true
          }
          Line {
            visible: text !== "" && root.shownDay.weekTitle !== root.shownDay.title
            text: root.shownDay ? root.shownDay.weekTitle : ""
            color: root.mutedColor
          }
          Line {
            visible: root.shownDay !== null && root.shownDay.tone > 0
            text: root.shownDay ? strings.t("tone").arg(Commons.I18n.formatNumber(root.shownDay.tone)) : ""
            color: root.mutedColor
          }
        }

        Column {
          visible: root.shownDay !== null
          width: parent.width
          spacing: Style.spacing.xs

          PanelSectionHeader { text: strings.t("section.fast"); foreground: root.textColor }
          Line {
            text: root.shownDay ? root.fastSummary(root.shownDay) : ""
            font.bold: Model.isFast(root.shownDay)
            color: Model.isFast(root.shownDay) ? Commons.Color.accent : root.textColor
          }
          Line {
            visible: Model.hasFastException(root.shownDay)
            text: visible ? root.fastException(root.shownDay) : ""
          }
          Line {
            visible: root.shownDay !== null && root.shownDay.abstentions.length > 0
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

        Line {
          text: strings.t("source")
          color: root.mutedColor
          font.pixelSize: Style.font.caption
        }
      }
    }
  }
}
