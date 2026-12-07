import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// 7-day kcal trend. Each column is one day: what was eaten as the bar, the
// same number above it, the weekday below. Two reference lines cut across the
// bars — a dashed one at the kcal goal and a solid one at the window average —
// so "did I eat enough this week" is answered by the shape, not only by the
// summary line above. Days without food are dim stubs: a skipped day reads as
// a gap, not as a zero the user never ate.
Column {
  id: root

  // [{ key, kcal, net, burned, hasFood, dayLabel }] oldest first
  property var days: []
  property color foreground: Commons.Color.foreground
  property string fontFamily: Style.font.family
  property int goalKcal: 0
  property int avgKcal: 0
  property string summaryText: ""
  property string goalLegend: ""
  property string avgLegend: ""

  spacing: Style.space(6)
  width: parent ? parent.width : 0

  readonly property int barMax: Style.space(72)
  readonly property int barMin: Style.space(4)
  readonly property int numberSlot: Style.space(14)
  readonly property int labelSlot: Style.space(14)
  readonly property int columnSpacing: Style.space(6)

  // The tallest thing in the plot decides the scale: the fattest day, the goal
  // or the average, so neither line can be pushed out of the chart.
  readonly property real scaleMax: {
    var mx = 1
    for (var i = 0; i < root.days.length; i++) mx = Math.max(mx, root.days[i].kcal)
    if (root.goalKcal > 0) mx = Math.max(mx, root.goalKcal)
    if (root.avgKcal > 0) mx = Math.max(mx, root.avgKcal)
    return mx
  }

  function barHeight(kcal) {
    if (kcal <= 0) return Style.space(3)
    return root.barMin + (kcal / root.scaleMax) * (root.barMax - root.barMin)
  }

  function lineY(value) {
    if (value <= 0) return -1
    return root.numberSlot + root.barMax - (value / root.scaleMax) * root.barMax
  }

  Text {
    visible: root.summaryText !== ""
    textFormat: Text.PlainText
    text: root.summaryText
    color: Qt.darker(root.foreground, 1.4)
    font.family: root.fontFamily
    font.pixelSize: Style.font.bodySmall
    width: parent.width
    wrapMode: Text.WordWrap
  }

  Item {
    width: parent.width
    height: root.numberSlot + root.barMax + root.labelSlot

    Row {
      id: barsRow
      anchors.left: parent.left
      anchors.right: parent.right
      y: 0
      height: parent.height
      spacing: root.columnSpacing

      Repeater {
        model: root.days

        Column {
          required property var modelData
          width: (root.width - (root.days.length - 1) * root.columnSpacing) / Math.max(1, root.days.length)
          spacing: 0

          Item {
            width: parent.width
            height: root.numberSlot

            Text {
              anchors.centerIn: parent
              textFormat: Text.PlainText
              visible: modelData.hasFood
              text: modelData.hasFood ? Commons.I18n.formatNumber(modelData.kcal) : ""
              color: Qt.darker(root.foreground, 1.4)
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }
          }

          Item {
            width: parent.width
            height: root.barMax

            Rectangle {
              anchors.bottom: parent.bottom
              width: parent.width
              height: root.barHeight(modelData.kcal)
              radius: Math.min(Style.space(3), height / 2)
              // A day that ended below zero after training is flagged: the bar
              // is the food, the net is what the body kept.
              color: !modelData.hasFood ? Util.alpha(root.foreground, 0.12)
                : (modelData.net < 0 ? Commons.Color.warning : Commons.Color.accent)
              Behavior on height {
                NumberAnimation {
                  duration: Style.duration(180)
                  easing.type: Easing.OutCubic
                }
              }
            }
          }

          Text {
            width: parent.width
            height: root.labelSlot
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

    // kcal goal: dashed, warning — the ceiling to reach, not a line to like.
    Row {
      visible: root.goalKcal > 0
      x: 0
      y: root.lineY(root.goalKcal)
      width: parent.width
      spacing: Style.space(3)

      Repeater {
        model: Math.max(1, Math.floor(root.width / (Style.space(4) + Style.space(3))))

        Rectangle {
          width: Style.space(4)
          height: Style.space(1)
          color: Commons.Color.warning
          opacity: 0.8
        }
      }
    }

    // window average: quiet solid line, the honest bar for this week
    Rectangle {
      visible: root.avgKcal > 0
      x: 0
      y: root.lineY(root.avgKcal)
      width: parent.width
      height: Style.space(1)
      color: Commons.Color.accent
      opacity: 0.45
    }
  }

  // Legend text comes from the owner, which owns the translations.
  RowLayout {
    visible: root.goalLegend !== ""
    width: parent.width
    spacing: Style.space(4)

    Rectangle {
      width: Style.space(10)
      height: Style.space(1)
      color: Commons.Color.warning
      Layout.alignment: Qt.AlignVCenter
    }
    Text {
      textFormat: Text.PlainText
      text: root.goalLegend
      color: Qt.darker(root.foreground, 1.5)
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
      Layout.alignment: Qt.AlignVCenter
    }
    Rectangle {
      visible: root.avgLegend !== ""
      width: Style.space(10)
      height: Style.space(1)
      color: Commons.Color.accent
      opacity: 0.45
      Layout.alignment: Qt.AlignVCenter
    }
    Text {
      visible: root.avgLegend !== ""
      textFormat: Text.PlainText
      text: root.avgLegend
      color: Qt.darker(root.foreground, 1.5)
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
      Layout.alignment: Qt.AlignVCenter
    }
    Item { Layout.fillWidth: true }
  }
}
