import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// 7-day body weight: trend header (latest value + delta over the window,
// growth = accent because the context is mass building, loss = warning,
// no data = neutral dash) and a bar chart; missing days are dim stubs.
Column {
  id: root

  property var days: []            // [{ weight: number|null, avg: number|null, dayLabel: string }]
  // v4: the 7-day trailing average, drawn as a tick across each column and
  // named in the header. It is the number to watch: daily weigh-ins swing with
  // water and salt, the average moves with tissue.
  property string avgFormat: "%1"
  property color foreground: Commons.Color.foreground
  property string fontFamily: Style.font.family
  property string unitText: "kg"
  property string trendFormat: "%1 · %2"   // %1 latest, %2 delta
  // Body-weight goal in kg, 0 = unset. The scale widens to keep it in frame,
  // and each column draws its own segment of the goal line: the gaps between
  // columns turn it into a dashed line for free.
  property real goalWeight: 0
  property string goalText: ""

  spacing: Style.space(6)
  width: parent ? parent.width : 0

  readonly property int barMax: Style.space(80)
  readonly property int barMin: Style.space(10)

  readonly property var range: {
    var vals = []
    for (var i = 0; i < root.days.length; i++) {
      var w = root.days[i].weight
      if (w !== null && w !== undefined) vals.push(w)
      var a = root.days[i].avg
      if (a !== null && a !== undefined && w !== null && w !== undefined) vals.push(a)
    }
    if (vals.length === 0) return { min: 0, max: 1, any: false, first: null, last: null }
    var mn = Math.min.apply(null, vals)
    var mx = Math.max.apply(null, vals)
    if (root.goalWeight > 0) { mn = Math.min(mn, root.goalWeight); mx = Math.max(mx, root.goalWeight) }
    if (mx - mn < 1) { mn -= 0.5; mx += 0.5 }
    return { min: mn, max: mx, any: true, first: vals[0], last: vals[vals.length - 1] }
  }

  readonly property var latestAvg: {
    for (var i = root.days.length - 1; i >= 0; i--)
      if (root.days[i].avg !== null && root.days[i].avg !== undefined) return root.days[i].avg
    return null
  }

  readonly property real delta: (root.range.any && root.range.first !== null && root.range.last !== null)
    ? root.range.last - root.range.first : 0

  readonly property bool goalReached: root.goalWeight > 0 && root.range.any
    && root.range.last >= root.goalWeight

  readonly property real goalLineY: {
    if (root.goalWeight <= 0) return -1
    return root.barMax - ((root.goalWeight - root.range.min) / (root.range.max - root.range.min)) * root.barMax
  }

  function barHeight(weight) {
    if (!root.range.any || weight === null || weight === undefined) return Style.space(3)
    var frac = (weight - root.range.min) / (root.range.max - root.range.min)
    return root.barMin + frac * (root.barMax - root.barMin)
  }

  RowLayout {
    width: parent.width
    spacing: Style.space(6)

    Text {
      textFormat: Text.PlainText
      text: root.range.any
        ? root.trendFormat.arg(Commons.I18n.formatNumber(root.range.last, 1))
            .arg((root.delta > 0 ? "+" : "") + Commons.I18n.formatNumber(root.delta, 1))
        : "–"
      color: !root.range.any ? Qt.darker(root.foreground, 1.5)
        : (root.delta > 0.05 ? Commons.Color.accent
           : (root.delta < -0.05 ? Commons.Color.warning : root.foreground))
      font.family: root.fontFamily
      font.pixelSize: Style.font.body
      font.bold: true
      Layout.alignment: Qt.AlignVCenter
    }
    Text {
      textFormat: Text.PlainText
      text: !root.range.any ? "" : (root.delta > 0.05 ? "▲" : (root.delta < -0.05 ? "▼" : "—"))
      color: root.delta > 0.05 ? Commons.Color.accent
        : (root.delta < -0.05 ? Commons.Color.warning : Qt.darker(root.foreground, 1.4))
      font.family: root.fontFamily
      font.pixelSize: Style.font.body
      visible: root.range.any
      Layout.alignment: Qt.AlignVCenter
    }
    Text {
      visible: root.goalText !== ""
      textFormat: Text.PlainText
      text: root.goalText
      // Same rule as the trend: on a bulk, being at or above the target is the
      // good side, below it is the warning.
      color: root.goalReached ? Commons.Color.accent : Commons.Color.warning
      font.family: root.fontFamily
      font.pixelSize: Style.font.bodySmall
      Layout.alignment: Qt.AlignVCenter
    }
    Item { Layout.fillWidth: true }
    Text {
      visible: root.latestAvg !== null && root.range.any
      textFormat: Text.PlainText
      text: root.latestAvg !== null ? root.avgFormat.arg(Commons.I18n.formatNumber(root.latestAvg, 1)) : ""
      color: Qt.darker(root.foreground, 1.3)
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
      Layout.alignment: Qt.AlignVCenter
    }
  }

  Row {
    width: parent.width
    spacing: Style.space(6)

    Repeater {
      model: root.days

      Column {
        required property var modelData
        width: (root.width - 6 * Style.space(6)) / 7
        spacing: Style.space(3)

        Item {
          width: parent.width
          height: Style.space(14)

          Text {
            anchors.centerIn: parent
            textFormat: Text.PlainText
            visible: modelData.weight !== null && modelData.weight !== undefined
            text: modelData.weight !== null && modelData.weight !== undefined
              ? Commons.I18n.formatNumber(modelData.weight, 1) : ""
            color: Qt.darker(root.foreground, 1.4)
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
          }
        }

        Item {
          width: parent.width
          height: root.barMax

          Rectangle {
            visible: root.goalWeight > 0
            anchors.left: parent.left
            anchors.right: parent.right
            y: root.goalLineY
            height: Style.space(1)
            color: Commons.Color.warning
            opacity: 0.8
          }

          Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: root.barHeight(modelData.weight)
            radius: Math.min(Style.space(3), height / 2)
            color: modelData.weight !== null && modelData.weight !== undefined
              ? Commons.Color.accent
              : Util.alpha(root.foreground, 0.12)
            Behavior on height {
              NumberAnimation {
                duration: Style.duration(180)
                easing.type: Easing.OutCubic
              }
            }
          }

          // 7-day average tick, only over days that have a weigh-in (the
          // scale is fitted to those; an average on an empty day would float).
          Rectangle {
            readonly property bool shown: modelData.avg !== null && modelData.avg !== undefined
              && modelData.weight !== null && modelData.weight !== undefined
            visible: shown
            x: -Style.space(2)
            width: parent.width + Style.space(4)
            height: Style.space(2)
            radius: height / 2
            y: shown ? root.barMax - root.barHeight(modelData.avg) - height / 2 : 0
            color: root.foreground
            opacity: 0.75
          }
        }

        Text {
          width: parent.width
          textFormat: Text.PlainText
          text: modelData.dayLabel
          color: Qt.darker(root.foreground, 1.5)
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          horizontalAlignment: Text.AlignHCenter
        }
      }
    }
  }
}