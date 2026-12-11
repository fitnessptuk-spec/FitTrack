import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// Goals: one row per goal — label, slider, matching NumberField. Dragging and
// typing are the same edit, so the slider is for the rough move (bulk kcal,
// litres of water) and the field for the exact number. Rows are full width
// rather than two per row: a slider that is 190 px wide is a slider you miss.
//
// The owner persists through modified(key, value) and reads anyFieldFocused to
// keep the panel key catcher out of the way while a number is being typed.
Column {
  id: root

  property var goals: ({ kcal: 0, protein: 0, carbs: 0, fat: 0, water: 0,
    burnPerMin: 0, weightGoal: 0, trainingKcal: 0, trainingCarbs: 0 })
  // PanelSlider colours itself from the bar; passed through by the panel.
  property var bar: null
  property color foreground: Commons.Color.foreground
  property string fontFamily: Style.font.family

  property string kcalLabel: ""
  property string proteinLabel: ""
  property string carbsLabel: ""
  property string fatLabel: ""
  property string waterLabel: ""
  property string burnLabel: ""
  property string weightGoalLabel: ""
  property string trainingKcalLabel: ""
  property string trainingCarbsLabel: ""

  // v4: the row list is overridable, so the same slider + field rows serve
  // the reminder settings too. `values` is what the rows read; it defaults to
  // `goals` so existing callers keep working.
  property var values: root.goals
  property var rows: [
    { key: "kcal", label: root.kcalLabel, from: 500, to: Model.LIMITS.goalKcalMax, step: 50 },
    { key: "protein", label: root.proteinLabel, from: 0, to: Model.LIMITS.goalMacroMax, step: 5 },
    { key: "carbs", label: root.carbsLabel, from: 0, to: Model.LIMITS.goalMacroMax, step: 5 },
    { key: "fat", label: root.fatLabel, from: 0, to: Model.LIMITS.goalMacroMax, step: 5 },
    { key: "water", label: root.waterLabel, from: 0, to: Model.LIMITS.waterMax, step: 250 },
    { key: "burnPerMin", label: root.burnLabel, from: 0, to: Model.LIMITS.goalBurnPerMinMax, step: 1 },
    // 0 doubles as "no weight goal", so the row starts at zero on purpose.
    { key: "weightGoal", label: root.weightGoalLabel, from: 0, to: Model.LIMITS.goalWeightMax, step: 1 },
    // Training-day bonus: added to kcal / carbs on a day with a workout or lift.
    { key: "trainingKcal", label: root.trainingKcalLabel, from: 0, to: Model.LIMITS.trainingKcalMax, step: 50 },
    { key: "trainingCarbs", label: root.trainingCarbsLabel, from: 0, to: Model.LIMITS.trainingCarbsMax, step: 5 }
  ]

  signal modified(string key, int value)

  // Which rows are being typed into. Tracked as a count because the panel reads
  // anyFieldFocused as a binding, and walking a Repeater's items from a binding
  // would not be re-evaluated when focus moves.
  property var focusedKeys: ({})
  readonly property int focusedCount: Object.keys(root.focusedKeys).length
  readonly property bool anyFieldFocused: root.focusedCount > 0

  function setFocused(key, isFocused) {
    var next = Object.assign({}, root.focusedKeys)
    if (isFocused) next[key] = true
    else delete next[key]
    root.focusedKeys = next
  }

  // Live slider value, kept out of the goals object: the file is written on
  // release, not on every pixel of a drag.
  property var live: ({})
  function liveValue(key, fallback) {
    var v = root.live[key]
    return v === undefined || v === null ? fallback : v
  }
  function setLive(key, value) {
    var next = Object.assign({}, root.live)
    next[key] = value
    root.live = next
  }
  function clearLive(key) {
    var next = Object.assign({}, root.live)
    delete next[key]
    root.live = next
  }

  spacing: Style.space(8)
  width: parent ? parent.width : 0

  Repeater {
    model: root.rows

    delegate: RowLayout {
      required property var modelData
      width: root.width
      spacing: Style.space(8)

      Text {
        textFormat: Text.PlainText
        text: modelData.label
        color: root.foreground
        font.family: root.fontFamily
        font.pixelSize: Style.font.bodySmall
        elide: Text.ElideRight
        Layout.preferredWidth: Style.space(116)
        Layout.alignment: Qt.AlignVCenter
      }

      PanelSlider {
        bar: root.bar
        Layout.fillWidth: true
        minimum: modelData.from
        maximum: modelData.to
        step: modelData.step
        integer: true
        value: root.liveValue(modelData.key, root.values[modelData.key] || 0)
        onMoved: function(v) { root.setLive(modelData.key, v) }
        onReleased: function(v) {
          root.clearLive(modelData.key)
          root.modified(modelData.key, Math.round(v))
        }
        Layout.alignment: Qt.AlignVCenter
      }

      NumberField {
        id: goalField
        label: ""
        from: modelData.from
        to: modelData.to
        stepSize: modelData.step
        fieldWidth: Style.space(62)
        value: root.values[modelData.key] || 0
        foreground: root.foreground
        fontFamily: root.fontFamily
        Layout.alignment: Qt.AlignVCenter
        onModified: function(value) { root.modified(modelData.key, value) }
        Component.onCompleted: {
          goalField.field.activeFocusChanged.connect(function() {
            root.setFocused(modelData.key, goalField.field.activeFocus)
          })
        }
      }
    }
  }
}
