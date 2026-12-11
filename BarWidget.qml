import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "snax2.fittrack"

  function injectPanel() {
    var target = panelLoader.item
    if (!target) return
    if ("bar" in target) target.bar = root.bar
    if ("settings" in target) target.settings = root.settings
    if ("anchorItem" in target) target.anchorItem = button
    if ("hostWidget" in target) target.hostWidget = root
  }

  function togglePanel() {
    if (panelLoader.item && panelLoader.item.toggle) panelLoader.item.toggle()
  }

  // Shape contract for shell.summon/hide/toggle routing (Bar.findPanelWidget
  // requires open/close/opened on the bar-widget root).
  readonly property bool opened: panelLoader.item ? panelLoader.item.opened === true : false

  function open() {
    if (panelLoader.item && panelLoader.item.open) panelLoader.item.open()
  }

  function close() {
    if (panelLoader.item && panelLoader.item.close) panelLoader.item.close()
  }

  // Forwarded so this widget can stand in for the panel as the bar's popout
  // identity: Bar.requestPopout prefers closeForPopoutSwitch over close, and
  // KeyboardPanel reads popoutSwitchClosing back off its owner.
  readonly property bool popoutSwitchClosing: panelLoader.item ? panelLoader.item.popoutSwitchClosing === true : false

  function closeForPopoutSwitch() {
    if (panelLoader.item && panelLoader.item.closeForPopoutSwitch) panelLoader.item.closeForPopoutSwitch()
  }

  // Vertical bars (left/right) are only barSize wide, too narrow for the kcal
  // figure beside the dumbbell, so they get the compact icon-only form the
  // built-in text widgets use; the tooltip still carries the number. The
  // slot spans the bar's cross axis so the click target fills it, and the
  // widget is a fixed-size icon either way, so fixedEdge needs no anchoring.
  readonly property bool showLabel: !root.vertical
  readonly property string barLabelText: root.showLabel && panelLoader.item ? panelLoader.item.barLabel : ""

  implicitWidth: root.vertical ? Math.max(button.implicitWidth, root.barSize) : button.implicitWidth
  implicitHeight: button.implicitHeight

  onBarChanged: injectPanel()
  onSettingsChanged: injectPanel()

  Loader {
    id: panelLoader
    active: true
    source: Qt.resolvedUrl("Panel.qml")
    visible: false
    onLoaded: {
      root.injectPanel()
      Qt.callLater(root.injectPanel)
    }
  }

  // Right-click sends a numbers-only summary as a notification. The message
  // is built from translated strings and formatted numbers (never user-entered
  // text); quotes and shell metacharacters are stripped as a belt-and-braces
  // measure before it reaches the shell.
  function notificationCommand() {
    var panel = panelLoader.item
    if (!panel || !root.bar) return ""
    var message = String(panel.tooltipText || "").replace(/["\\$`]/g, "")
    if (message === "") return ""
    return "omarchy-notification-send \"FitTrack\" \"" + message + "\""
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    // md-dumbbell (U+F01E6)
    text: "󰇦"
    labelText: root.barLabelText
    slotSize: Style.bar.statusSlot
    tooltipText: panelLoader.item ? panelLoader.item.tooltipText : ""
    // Faza 6: two alert states. 90–100 % of the goal warns, only crossing it
    // takes the bar's urgent. The bar object has no warning color (only
    // `urgent`), the palette does — kit indicators override activeColor the
    // same way.
    active: panelLoader.item
      ? (panelLoader.item.overGoal === true || panelLoader.item.nearGoal === true) : false
    // Bare `Color` here would resolve to the QtQuick color type, not the
    // palette singleton — use the Commons alias like Panel.qml does.
    activeColor: panelLoader.item && panelLoader.item.overGoal === true
      ? (root.bar ? root.bar.urgent : Commons.Color.urgent)
      : Commons.Color.warning

    onPressed: function(b) {
      if (!root.bar) return
      if (b === Qt.RightButton) {
        var command = root.notificationCommand()
        if (command !== "") root.bar.run(command)
      } else {
        root.togglePanel()
      }
    }
  }
}