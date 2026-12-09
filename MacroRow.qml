import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Three macro columns (protein / carbs / fat), each label + "value / goal g"
// with a percent of goal and a semantic-colour progress bar:
// protein accent, carbs warning, fat urgent.
Row {
  id: root

  property var rows: []
  property color foreground: Commons.Color.foreground
  property string fontFamily: Style.font.family
  property string unitText: "g"
  property real spacingValue: Style.space(12)

  spacing: spacingValue

  function barColor(index) {
    if (index === 0) return Commons.Color.accent
    if (index === 1) return Commons.Color.warning
    return Commons.Color.urgent
  }

  Repeater {
    model: root.rows

    Column {
      required property var modelData
      required property int index
      width: (root.width - 2 * root.spacingValue) / 3
      spacing: Style.space(3)

      // Label + percent share the small line: the percent right-aligned at the
      // column edge. One line "value / goal g · NN %" was the first design, but
      // at LIMITS.goalMacroMax (2 000 g) it is 22 glyphs and ElideRight ate the
      // percent at the shipped 470 px panel. This line's worst case ("Carbs" +
      // "100 %") always fits; the value line keeps only the grams.
      Item {
        width: parent.width
        height: pct.implicitHeight
        Text {
          id: lbl
          textFormat: Text.PlainText
          text: modelData.label
          color: Qt.darker(root.foreground, 1.4)
          font.family: root.fontFamily
          font.pixelSize: Style.font.bodySmall
          width: parent.width - (pct.visible ? pct.implicitWidth + Style.space(6) : 0)
          elide: Text.ElideRight
        }
        Text {
          id: pct
          textFormat: Text.PlainText
          visible: modelData.goal > 0
          text: Math.round(100 * modelData.value / modelData.goal) + " %"
          color: Qt.darker(root.foreground, 1.4)
          font.family: root.fontFamily
          font.pixelSize: Style.font.bodySmall
          x: parent.width - implicitWidth
        }
      }
      Text {
        textFormat: Text.PlainText
        width: parent.width
        text: Commons.I18n.formatNumber(modelData.value) + " / "
            + Commons.I18n.formatNumber(modelData.goal) + " " + root.unitText
        color: root.foreground
        font.family: root.fontFamily
        font.pixelSize: Style.font.body
        elide: Text.ElideRight
      }
      Rectangle {
        width: parent.width
        height: Style.space(4)
        radius: height / 2
        color: Util.alpha(root.foreground, 0.10)

        Rectangle {
          readonly property real fraction: modelData.goal > 0
            ? Math.min(modelData.value / modelData.goal, 1) : 0
          width: parent.width * fraction
          height: parent.height
          radius: height / 2
          color: root.barColor(index)
          Behavior on width {
            NumberAnimation {
              duration: Style.duration(180)
              easing.type: Easing.OutCubic
            }
          }
        }
      }
    }
  }
}