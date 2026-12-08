import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// One logged meal. Two states: the row (time chip, name, kcal) and — after a
// click on the row or the pen — the same fields inline with ✔ / ✖. Which row is
// being edited lives in the panel (it holds the id and the draft), so a model
// write that rebuilds the Repeater cannot drop an edit in progress; the row is
// seeded back from that draft. Removing fades the row out over 120 ms and only
// then emits remove(id), so the list collapses instead of snapping.
Item {
  id: root

  property var meal
  property bool editing: false
  // Panel-held copy of the in-progress values (strings), restored into a
  // delegate rebuilt mid-edit.
  property var draft: null

  property color foreground: Commons.Color.foreground
  property string fontFamily: Style.font.family
  property string namePlaceholder: ""
  property string timePlaceholder: ""
  property string kcalUnit: "kcal"
  property string removeTooltip: ""
  property string editTooltip: ""
  property string saveTooltip: ""
  property string cancelTooltip: ""
  property string kcalPlaceholder: "kcal"
  property string proteinPlaceholder: "P"
  property string carbsPlaceholder: "C"
  property string fatPlaceholder: "F"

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

  // Declared before the layouts so the hover buttons stack above the row-wide
  // MouseArea and keep their own clicks.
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
    onTriggered: root.remove(root.meal.id)
  }

  function startRemove() {
    if (root.removing) return
    root.removing = true
    removeTimer.restart()
  }

  function values() {
    return {
      name: editNameField.text,
      time: editTimeField.text,
      kcal: editKcalField.text,
      protein: editProteinField.text,
      carbs: editCarbsField.text,
      fat: editFatField.text
    }
  }

  function emitDraft() {
    if (root.editing) root.drafted(root.values())
  }

  // Seed from the panel's draft when there is one, otherwise from the stored
  // entry. A rebuilt delegate must never come back with an empty editor.
  function seedFields() {
    var src = root.draft && typeof root.draft === "object" ? root.draft : root.meal
    if (!src) return
    editNameField.text = src.name === undefined || src.name === null ? "" : String(src.name)
    // The stored time is shown, not left blank: the point of the field is that
    // back-dated entries are fixable without deleting the row.
    editTimeField.text = src.time === undefined || src.time === null ? "" : String(src.time)
    editKcalField.text = src.kcal === undefined || src.kcal === null || src.kcal === 0
      ? "" : String(src.kcal)
    editProteinField.text = src.protein === undefined || src.protein === null || src.protein === 0
      ? "" : String(src.protein)
    editCarbsField.text = src.carbs === undefined || src.carbs === null || src.carbs === 0
      ? "" : String(src.carbs)
    editFatField.text = src.fat === undefined || src.fat === null || src.fat === 0
      ? "" : String(src.fat)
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
    editNameField, editTimeField, editKcalField, editProteinField,
    editCarbsField, editFatField]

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

  // Deliberately no cancel-on-focus-out here. The editor has several fields and
  // its own ✔ button, so losing focus is a normal step of saving: cancelling on
  // it would race the ✔ click (the editor would hide under the pointer) and the
  // typed values would be lost. ✔, ✖ and Esc decide what happens to the draft.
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

    // time chip
    Rectangle {
      radius: Style.space(4)
      color: Util.alpha(root.foreground, 0.06)
      implicitWidth: timeText.implicitWidth + Style.space(8)
      implicitHeight: timeText.implicitHeight + Style.space(4)
      Layout.alignment: Qt.AlignVCenter
      visible: root.meal.time !== ""

      Text {
        id: timeText
        textFormat: Text.PlainText
        anchors.centerIn: parent
        text: root.meal.time
        color: root.dim
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
      }
    }

    Text {
      textFormat: Text.PlainText
      text: root.meal.name !== "" ? root.meal.name : root.namePlaceholder
      color: root.foreground
      font.family: root.fontFamily
      font.pixelSize: Style.font.body
      elide: Text.ElideRight
      Layout.fillWidth: true
      Layout.alignment: Qt.AlignVCenter
    }

    Text {
      textFormat: Text.PlainText
      text: Commons.I18n.formatNumber(root.meal.kcal) + " " + root.kcalUnit
      color: Qt.darker(root.foreground, 1.4)
      font.family: root.fontFamily
      font.pixelSize: Style.font.bodySmall
      Layout.alignment: Qt.AlignVCenter
    }

    PanelActionButton {
      // md-pencil (U+F03EB). Space is kept when hidden so the name does not
      // jump; clicks fall through while it is invisible.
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
      id: editKcalField
      Layout.preferredWidth: Style.space(58)
      placeholderText: root.kcalPlaceholder
      foreground: root.foreground
      font.family: root.fontFamily
      horizontalPadding: Style.space(6)
      verticalPadding: Style.space(5)
      inputMethodHints: Qt.ImhFormattedNumbersOnly
      validator: IntValidator { bottom: 0; top: Model.LIMITS.kcalMax }
      onTextChanged: root.emitDraft()
      Keys.onReturnPressed: root.commit()
      Keys.onEnterPressed: root.commit()
      Keys.onEscapePressed: root.cancelled()
      Keys.onTabPressed: root.walkFields(self, 1)
      Keys.onBacktabPressed: root.walkFields(self, -1)
    }

    TextField {
      id: editProteinField
      Layout.preferredWidth: Style.space(38)
      placeholderText: root.proteinPlaceholder
      foreground: root.foreground
      font.family: root.fontFamily
      horizontalPadding: Style.space(4)
      verticalPadding: Style.space(5)
      inputMethodHints: Qt.ImhFormattedNumbersOnly
      validator: IntValidator { bottom: 0; top: Model.LIMITS.macroMax }
      onTextChanged: root.emitDraft()
      Keys.onReturnPressed: root.commit()
      Keys.onEnterPressed: root.commit()
      Keys.onEscapePressed: root.cancelled()
      Keys.onTabPressed: root.walkFields(self, 1)
      Keys.onBacktabPressed: root.walkFields(self, -1)
    }

    TextField {
      id: editCarbsField
      Layout.preferredWidth: Style.space(38)
      placeholderText: root.carbsPlaceholder
      foreground: root.foreground
      font.family: root.fontFamily
      horizontalPadding: Style.space(4)
      verticalPadding: Style.space(5)
      inputMethodHints: Qt.ImhFormattedNumbersOnly
      validator: IntValidator { bottom: 0; top: Model.LIMITS.macroMax }
      onTextChanged: root.emitDraft()
      Keys.onReturnPressed: root.commit()
      Keys.onEnterPressed: root.commit()
      Keys.onEscapePressed: root.cancelled()
      Keys.onTabPressed: root.walkFields(self, 1)
      Keys.onBacktabPressed: root.walkFields(self, -1)
    }

    TextField {
      id: editFatField
      Layout.preferredWidth: Style.space(38)
      placeholderText: root.fatPlaceholder
      foreground: root.foreground
      font.family: root.fontFamily
      horizontalPadding: Style.space(4)
      verticalPadding: Style.space(5)
      inputMethodHints: Qt.ImhFormattedNumbersOnly
      validator: IntValidator { bottom: 0; top: Model.LIMITS.macroMax }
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
