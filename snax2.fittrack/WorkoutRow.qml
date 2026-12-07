import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// One logged workout: weekday label, name, minutes; a click on the row (or the
// pen) swaps in the inline editor with ✔ / ✖. As in MealRow, the panel owns the
// edited id and the draft, and removal fades the row out over 120 ms before it
// is reported.
Item {
  id: root

  property var workout
  property string dayLabel: ""
  property bool editing: false
  property var draft: null

  property color foreground: Commons.Color.foreground
  property string fontFamily: Style.font.family
  property string namePlaceholder: ""
  property string timePlaceholder: ""
  property string minutesUnit: "min"
  property string removeTooltip: ""
  property string editTooltip: ""
  property string saveTooltip: ""
  property string cancelTooltip: ""
  property string minutesPlaceholder: "min"

  signal remove(string id)
  signal editRequested()
  signal cancelled()
  signal saved(var values)
  signal drafted(var values)

  readonly property bool hovered: hoverArea.containsMouse
  readonly property color dim: Qt.darker(foreground, 1.5)

  property bool removing: false
  readonly property int fadeMs: Style.reduceMotion ? 0 : Style.duration(120)

  width: parent ? parent.width : 0
  height: removing ? 0 : (editing ? editRow.implicitHeight : row.implicitHeight)
  opacity: removing ? 0 : 1

  Behavior on height {
    NumberAnimation { duration: root.fadeMs; easing.type: Easing.OutCubic }
  }
  Behavior on opacity {
    NumberAnimation { duration: root.fadeMs; easing.type: Easing.OutCubic }
  }

  // Hover band: the row reads as clickable without a border. Declared first so
  // it stays behind everything.
  Rectangle {
    anchors.fill: parent
    radius: Style.space(4)
    color: Util.alpha(root.foreground, 0.05)
    visible: root.hovered && !root.editing
  }

  // Before the layouts, so the hover buttons stack above the row-wide MouseArea.
  MouseArea {
    id: hoverArea
    anchors.fill: parent
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton
    cursorShape: root.editing ? Qt.ArrowCursor : Qt.PointingHandCursor
    onClicked: if (!root.editing) root.editRequested()
  }

  Timer {
    id: removeTimer
    interval: root.fadeMs
    onTriggered: root.remove(root.workout.id)
  }

  function startRemove() {
    if (root.removing) return
    root.removing = true
    removeTimer.restart()
  }

  function values() {
    return { name: editNameField.text, time: editTimeField.text, minutes: editMinutesField.text }
  }

  function emitDraft() {
    if (root.editing) root.drafted(root.values())
  }

  function seedFields() {
    var src = root.draft && typeof root.draft === "object" ? root.draft : root.workout
    if (!src) return
    editNameField.text = src.name === undefined || src.name === null ? "" : String(src.name)
    editTimeField.text = src.time === undefined || src.time === null ? "" : String(src.time)
    editMinutesField.text = src.minutes === undefined || src.minutes === null || src.minutes === 0
      ? "" : String(src.minutes)
  }

  function focusFirst() {
    editNameField.forceActiveFocus()
    editNameField.selectAll()
  }

  // Tab / Shift+Tab stay inside the editor. The row is a delegate inside a
  // Repeater, so Qt's implicit focus chain would walk out of it into the rest
  // of the panel; this wraps at both ends and selects, so the next number can
  // be typed straight over the old one.
  readonly property var fieldOrder: [
    editNameField, editTimeField, editMinutesField]

  function walkFields(from, step) {
    var at = root.fieldOrder.indexOf(from)
    if (at < 0) return
    var next = root.fieldOrder[(at + step + root.fieldOrder.length) % root.fieldOrder.length]
    next.forceActiveFocus()
    next.selectAll()
  }

  onEditingChanged: if (editing) {
    seedFields()
    Qt.callLater(root.focusFirst)
  }

  Component.onCompleted: if (root.editing) {
    seedFields()
    Qt.callLater(root.focusFirst)
  }

  // Deliberately no cancel-on-focus-out here. The editor has its own ✔ button,
  // so losing focus is a normal step of saving: cancelling on it would race the
  // ✔ click (the editor would hide under the pointer) and typed values would be
  // lost. ✔, ✖ and Esc decide what happens to the draft.

  function commit() {
    root.saved(root.values())
  }

  // ----- view -----
  RowLayout {
    id: row
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    visible: !root.editing
    spacing: Style.space(10)

    Text {
      textFormat: Text.PlainText
      text: root.dayLabel
      color: root.dim
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
      Layout.alignment: Qt.AlignVCenter
      visible: root.dayLabel !== ""
    }

    Text {
      textFormat: Text.PlainText
      text: root.workout.name !== "" ? root.workout.name : root.namePlaceholder
      color: root.foreground
      font.family: root.fontFamily
      font.pixelSize: Style.font.body
      elide: Text.ElideRight
      Layout.fillWidth: true
      Layout.alignment: Qt.AlignVCenter
    }

    Text {
      textFormat: Text.PlainText
      text: root.workout.minutes > 0
        ? Commons.I18n.formatNumber(root.workout.minutes) + " " + root.minutesUnit : ""
      color: Qt.darker(root.foreground, 1.4)
      font.family: root.fontFamily
      font.pixelSize: Style.font.bodySmall
      Layout.alignment: Qt.AlignVCenter
      visible: root.workout.minutes > 0
    }

    PanelActionButton {
      // md-pencil (U+F03EB)
      iconText: "󰏫"
      tooltipText: root.editTooltip
      foreground: root.dim
      fontFamily: root.fontFamily
      opacity: root.hovered ? 1.0 : 0.0
      Behavior on opacity {
        NumberAnimation { duration: root.fadeMs; easing.type: Easing.OutCubic }
      }
      enabled: root.hovered
      Layout.alignment: Qt.AlignVCenter
      onClicked: root.editRequested()
    }

    PanelActionButton {
      // md-close (U+F0156)
      iconText: "󰅖"
      tooltipText: root.removeTooltip
      foreground: root.dim
      fontFamily: root.fontFamily
      opacity: root.hovered ? 1.0 : 0.0
      Behavior on opacity {
        NumberAnimation { duration: root.fadeMs; easing.type: Easing.OutCubic }
      }
      enabled: root.hovered
      Layout.alignment: Qt.AlignVCenter
      onClicked: root.startRemove()
    }
  }

  // ----- inline editor -----
  RowLayout {
    id: editRow
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    visible: root.editing
    spacing: Style.space(4)

    TextField {
      id: editNameField
      Layout.fillWidth: true
      placeholderText: root.namePlaceholder
      foreground: root.foreground
      font.family: root.fontFamily
      horizontalPadding: Style.space(6)
      verticalPadding: Style.space(5)
      onTextChanged: root.emitDraft()
      Keys.onReturnPressed: root.commit()
      Keys.onEnterPressed: root.commit()
      Keys.onEscapePressed: root.cancelled()
      Keys.onTabPressed: root.walkFields(self, 1)
      Keys.onBacktabPressed: root.walkFields(self, -1)
    }


    TextField {
      id: editTimeField
      Layout.preferredWidth: Style.space(46)
      placeholderText: root.timePlaceholder
      foreground: root.foreground
      font.family: root.fontFamily
      horizontalPadding: Style.space(4)
      verticalPadding: Style.space(5)
      inputMethodHints: Qt.ImhDigitsOnly
      // HH:MM, hours 0-23. The model also refuses a half-typed time and keeps
      // the stored one, so a stray ":" never rewrites an entry to 00:00.
      validator: RegularExpressionValidator { regularExpression: /^(?:[01]?\d|2[0-3]):[0-5]\d$/ }
      onTextChanged: root.emitDraft()
      Keys.onReturnPressed: root.commit()
      Keys.onEnterPressed: root.commit()
      Keys.onEscapePressed: root.cancelled()
      Keys.onTabPressed: root.walkFields(self, 1)
      Keys.onBacktabPressed: root.walkFields(self, -1)
    }

    TextField {
      id: editMinutesField
      Layout.preferredWidth: Style.space(56)
      placeholderText: root.minutesPlaceholder
      foreground: root.foreground
      font.family: root.fontFamily
      horizontalPadding: Style.space(6)
      verticalPadding: Style.space(5)
      inputMethodHints: Qt.ImhFormattedNumbersOnly
      validator: IntValidator { bottom: 0; top: Model.LIMITS.minutesMax }
      onTextChanged: root.emitDraft()
      Keys.onReturnPressed: root.commit()
      Keys.onEnterPressed: root.commit()
      Keys.onEscapePressed: root.cancelled()
      Keys.onTabPressed: root.walkFields(self, 1)
      Keys.onBacktabPressed: root.walkFields(self, -1)
    }

    PanelActionButton {
      // md-check (U+F012C)
      iconText: "󰄬"
      tooltipText: root.saveTooltip
      foreground: Commons.Color.accent
      fontFamily: root.fontFamily
      Layout.alignment: Qt.AlignVCenter
      onClicked: root.commit()
    }

    PanelActionButton {
      // md-close (U+F0156)
      iconText: "󰅖"
      tooltipText: root.cancelTooltip
      foreground: root.dim
      fontFamily: root.fontFamily
      Layout.alignment: Qt.AlignVCenter
      onClicked: root.cancelled()
    }
  }
}
