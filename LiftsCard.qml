import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// v4 strength log: one row per exercise at one load ("Przysiad 100 kg 3×5").
// Above the form: chips with recent exercises (a click fills the form with the
// progression suggestion), a hint line for the exercise being typed, and a
// small e1RM chart of that exercise. Below: this week's lifts, newest first,
// with a PR mark.
//
// The panel owns the data: it passes the week's lifts and the full dataset in,
// and handles add / remove through the signals. anyFieldFocused tells it to
// keep its key catcher out of the way while the user types.
Column {
  id: root

  property var fitData: null       // the whole dataset, for history lookups (not `data`: that is Item's child list)
  property var weekLifts: []       // [{ dayKey, dayLabel, id, exercise, weight, reps, sets, pr }]
  property var strings: null       // the panel's Translations
  property color foreground: Commons.Color.foreground
  property string fontFamily: Style.font.family
  property bool error: false

  signal add(string exercise, string weight, string reps, string sets)
  signal remove(string dayKey, string id)

  readonly property bool anyFieldFocused: exerciseField.activeFocus || weightField.activeFocus
    || repsField.activeFocus || setsField.activeFocus

  function t(key) { return root.strings ? root.strings.t(key) : key }
  function num(v, d) { return Commons.I18n.formatNumber(v, d || 0) }
  function kg(v) { return Commons.I18n.formatNumber(v, v % 1 === 0 ? 0 : (v * 10 % 1 === 0 ? 1 : 2)) }

  readonly property var exercises: Model.liftExercises(root.fitData).slice(0, 8)
  readonly property string typed: exerciseField.text
  readonly property var suggestion: root.typed.length > 0 ? Model.nextLiftSuggestion(root.fitData, root.typed) : null
  readonly property var series: root.typed.length > 0 ? Model.e1rmSeries(root.fitData, root.typed).slice(-10) : []
  readonly property real best: root.series.reduce(function(m, p) { return Math.max(m, p.e1rm) }, 0)

  function fillFrom(exercise) {
    exerciseField.text = exercise
    var s = Model.nextLiftSuggestion(root.fitData, exercise)
    if (s) {
      weightField.text = String(s.weight).replace(".", Qt.locale(Commons.I18n.formatLocale).decimalPoint)
      repsField.text = String(s.reps)
      setsField.text = String(s.sets)
    }
    weightField.forceActiveFocus()
    weightField.selectAll()
  }

  function submit() {
    root.add(exerciseField.text, weightField.text, repsField.text, setsField.text)
  }

  // After a successful add the panel calls this: keep the exercise (the next
  // set is usually the same lift), clear the numbers.
  function clearNumbers() {
    repsField.text = ""
    repsField.forceActiveFocus()
  }

  readonly property var fields: [exerciseField, weightField, repsField, setsField]
  function walk(from, step) {
    var at = root.fields.indexOf(from)
    if (at < 0) return
    var next = root.fields[(at + step + root.fields.length) % root.fields.length]
    next.forceActiveFocus()
    next.selectAll()
  }

  spacing: Style.space(8)
  width: parent ? parent.width : 0

  Text {
    textFormat: Text.PlainText
    text: root.t("lifts.title")
    color: root.foreground
    font.family: root.fontFamily
    font.pixelSize: Style.font.bodySmall
    font.bold: true
  }

  // recent exercises → one click fills the form with the suggestion
  Flow {
    width: parent.width
    spacing: Style.space(6)
    visible: root.exercises.length > 0

    Repeater {
      model: root.exercises

      Button {
        required property var modelData
        text: modelData.length > 18 ? modelData.slice(0, 17) + "…" : modelData
        tooltipText: root.t("lifts.chipTip").arg(modelData)
        foreground: Qt.darker(root.foreground, 1.3)
        fontFamily: root.fontFamily
        fontSize: Style.font.caption
        bordered: true
        onClicked: root.fillFrom(modelData)
      }
    }
  }

  // add form
  RowLayout {
    width: parent.width
    spacing: Style.space(6)

    TextField {
      id: exerciseField
      Layout.fillWidth: true
      placeholderText: root.t("lifts.exercise")
      foreground: root.foreground
      font.family: root.fontFamily
      horizontalPadding: Style.space(8)
      verticalPadding: Style.space(6)
      Keys.onTabPressed: root.walk(exerciseField, 1)
      Keys.onBacktabPressed: root.walk(exerciseField, -1)
      Keys.onReturnPressed: root.submit()
      Keys.onEscapePressed: { text = ""; root.forceActiveFocus() }
    }
    TextField {
      id: weightField
      Layout.preferredWidth: Style.space(60)
      placeholderText: root.t("unit.kg")
      foreground: root.foreground
      font.family: root.fontFamily
      horizontalPadding: Style.space(6)
      verticalPadding: Style.space(6)
      inputMethodHints: Qt.ImhFormattedNumbersOnly
      Keys.onTabPressed: root.walk(weightField, 1)
      Keys.onBacktabPressed: root.walk(weightField, -1)
      Keys.onReturnPressed: root.submit()
      Keys.onEscapePressed: { text = ""; root.forceActiveFocus() }
    }
    TextField {
      id: repsField
      Layout.preferredWidth: Style.space(60)
      placeholderText: root.t("lifts.reps")
      foreground: root.foreground
      font.family: root.fontFamily
      horizontalPadding: Style.space(6)
      verticalPadding: Style.space(6)
      inputMethodHints: Qt.ImhDigitsOnly
      validator: IntValidator { bottom: 1; top: Model.LIMITS.repsMax }
      Keys.onTabPressed: root.walk(repsField, 1)
      Keys.onBacktabPressed: root.walk(repsField, -1)
      Keys.onReturnPressed: root.submit()
      Keys.onEscapePressed: { text = ""; root.forceActiveFocus() }
    }
    TextField {
      id: setsField
      Layout.preferredWidth: Style.space(60)
      placeholderText: root.t("lifts.sets")
      foreground: root.foreground
      font.family: root.fontFamily
      horizontalPadding: Style.space(6)
      verticalPadding: Style.space(6)
      inputMethodHints: Qt.ImhDigitsOnly
      validator: IntValidator { bottom: 1; top: Model.LIMITS.setsMax }
      Keys.onTabPressed: root.walk(setsField, 1)
      Keys.onBacktabPressed: root.walk(setsField, -1)
      Keys.onReturnPressed: root.submit()
      Keys.onEscapePressed: { text = ""; root.forceActiveFocus() }
    }
    PanelActionButton {
      // md-plus (U+F0415)
      iconText: "󰐕"
      tooltipText: root.t("lifts.add")
      foreground: Commons.Color.accent
      fontFamily: root.fontFamily
      onClicked: root.submit()
    }
  }

  Text {
    visible: root.error
    textFormat: Text.PlainText
    text: root.t("lifts.needData")
    color: Commons.Color.urgent
    font.family: root.fontFamily
    font.pixelSize: Style.font.caption
  }

  // progression hint for the typed exercise
  Text {
    visible: root.suggestion !== null
    width: parent.width
    wrapMode: Text.WordWrap
    textFormat: Text.PlainText
    text: root.suggestion === null ? "" : root.t("lifts.hint")
      .arg(root.kg(root.suggestion.last.weight)).arg(root.num(root.suggestion.last.sets))
      .arg(root.num(root.suggestion.last.reps))
      .arg(root.kg(root.suggestion.weight)).arg(root.num(root.suggestion.reps))
      + (root.best > 0 ? "  ·  " + root.t("lifts.best").arg(root.kg(root.best)) : "")
    color: root.suggestion !== null && root.suggestion.increase
      ? Commons.Color.accent : Qt.darker(root.foreground, 1.35)
    font.family: root.fontFamily
    font.pixelSize: Style.font.caption
  }

  // e1RM sparkbars for the typed exercise (needs two points to mean anything)
  Row {
    visible: root.series.length >= 2
    width: parent.width
    height: Style.space(36)
    spacing: Style.space(3)

    Repeater {
      model: root.series

      Item {
        required property var modelData
        required property int index
        width: (root.width - (root.series.length - 1) * Style.space(3)) / Math.max(1, root.series.length)
        height: parent.height

        readonly property real lo: root.series.reduce(function(m, p) { return Math.min(m, p.e1rm) }, 1e9)
        Rectangle {
          anchors.bottom: parent.bottom
          width: parent.width
          height: Style.space(6) + (root.best > lo ? (modelData.e1rm - lo) / (root.best - lo) : 1)
            * (parent.height - Style.space(6))
          radius: Math.min(Style.space(3), height / 2)
          color: modelData.e1rm >= root.best ? Commons.Color.accent : Util.alpha(Commons.Color.accent, 0.45)
          Behavior on height { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }
        }
        PanelToolTip {
          visible: hover.containsMouse
          text: modelData.key + " · e1RM " + root.kg(modelData.e1rm) + " kg"
        }
        MouseArea { id: hover; anchors.fill: parent; hoverEnabled: true }
      }
    }
  }

  Text {
    visible: root.weekLifts.length === 0
    textFormat: Text.PlainText
    text: root.t("lifts.empty")
    color: Qt.darker(root.foreground, 1.5)
    font.family: root.fontFamily
    font.pixelSize: Style.font.caption
    font.italic: true
  }

  Repeater {
    model: root.weekLifts

    RowLayout {
      required property var modelData
      width: root.width
      spacing: Style.space(6)

      Text {
        textFormat: Text.PlainText
        text: modelData.dayLabel
        color: Qt.darker(root.foreground, 1.5)
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        Layout.preferredWidth: Style.space(28)
        Layout.alignment: Qt.AlignVCenter
      }
      Text {
        textFormat: Text.PlainText
        text: modelData.exercise
        color: root.foreground
        font.family: root.fontFamily
        font.pixelSize: Style.font.bodySmall
        elide: Text.ElideRight
        Layout.fillWidth: true
        Layout.alignment: Qt.AlignVCenter
      }
      Text {
        // md-trophy (U+F0538) on a personal record
        visible: modelData.pr === true
        textFormat: Text.PlainText
        text: "󰔸 PR"
        color: Commons.Color.warning
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        font.bold: true
        Layout.alignment: Qt.AlignVCenter
      }
      Text {
        textFormat: Text.PlainText
        text: root.t("lifts.row").arg(root.kg(modelData.weight)).arg(root.num(modelData.sets))
          .arg(root.num(modelData.reps))
        color: Qt.darker(root.foreground, 1.3)
        font.family: root.fontFamily
        font.pixelSize: Style.font.bodySmall
        Layout.alignment: Qt.AlignVCenter
      }
      PanelActionButton {
        // md-close (U+F0156)
        iconText: "󰅖"
        tooltipText: root.t("remove")
        foreground: Qt.darker(root.foreground, 1.4)
        hoverColor: Commons.Color.urgent
        fontFamily: root.fontFamily
        size: Style.space(20) | 1
        onClicked: root.remove(modelData.dayKey, modelData.id)
      }
    }
  }
}
