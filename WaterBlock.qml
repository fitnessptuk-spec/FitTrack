import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Water today: glyph + "value / goal ml", quick-add chips (−250 / +250 /
// +500) and a thin progress bar. The owner handles the actual ml change via
// the adjust(delta) signal.
Column {
  id: root

  property int water: 0
  property int goal: 0
  property int step: 250
  property color foreground: Commons.Color.foreground
  property string fontFamily: Style.font.family
  property string unitText: "ml"
  property string subTooltip: ""
  property string addTooltip: ""
  property string addBigTooltip: ""

  signal adjust(int delta)

  spacing: Style.space(4)
  width: parent ? parent.width : 0

  RowLayout {
    width: parent.width
    spacing: Style.space(6)

    Text {
      textFormat: Text.PlainText
      // md-water (U+F058C)
      text: "󰖌"
      color: Commons.Color.accent
      font.family: root.fontFamily
      font.pixelSize: Style.font.body
      Layout.alignment: Qt.AlignVCenter
    }
    Text {
      textFormat: Text.PlainText
      text: Commons.I18n.formatNumber(root.water) + " / "
          + Commons.I18n.formatNumber(root.goal) + " " + root.unitText
      color: root.foreground
      font.family: root.fontFamily
      font.pixelSize: Style.font.body
      Layout.alignment: Qt.AlignVCenter
    }
    Item { Layout.fillWidth: true }
    Button {
      text: "−" + Commons.I18n.formatNumber(root.step)
      tooltipText: root.subTooltip
      foreground: Qt.darker(root.foreground, 1.4)
      fontFamily: root.fontFamily
      fontSize: Style.font.bodySmall
      bordered: true
      onClicked: root.adjust(-root.step)
    }
    Button {
      text: "+" + Commons.I18n.formatNumber(root.step)
      tooltipText: root.addTooltip
      foreground: Qt.darker(root.foreground, 1.4)
      fontFamily: root.fontFamily
      fontSize: Style.font.bodySmall
      bordered: true
      onClicked: root.adjust(root.step)
    }
    Button {
      text: "+" + Commons.I18n.formatNumber(2 * root.step)
      tooltipText: root.addBigTooltip
      foreground: Qt.darker(root.foreground, 1.4)
      fontFamily: root.fontFamily
      fontSize: Style.font.bodySmall
      bordered: true
      onClicked: root.adjust(2 * root.step)
    }
  }

  Rectangle {
    width: parent.width
    height: Style.space(4)
    radius: height / 2
    color: Util.alpha(root.foreground, 0.10)

    Rectangle {
      readonly property real fraction: root.goal > 0
        ? Math.min(root.water / root.goal, 1) : 0
      width: parent.width * fraction
      height: parent.height
      radius: height / 2
      color: Commons.Color.accent
      Behavior on width {
        NumberAnimation {
          duration: Style.duration(180)
          easing.type: Easing.OutCubic
        }
      }
    }
  }
}