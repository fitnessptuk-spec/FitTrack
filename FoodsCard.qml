import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// v4 "Moje produkty": the user's own food library, values per 100 g. The meal
// form searches it (before the built-in list), so a product typed once here is
// "name + grams" forever after. Saving an existing name updates it.
Column {
  id: root

  property var foods: []
  property var strings: null
  property color foreground: Commons.Color.foreground
  property string fontFamily: Style.font.family
  property bool error: false

  signal save(var values)
  signal remove(string id)

  readonly property bool anyFieldFocused: nameField.activeFocus || kcalField.activeFocus
    || proteinField.activeFocus || carbsField.activeFocus || fatField.activeFocus

  function t(key) { return root.strings ? root.strings.t(key) : key }
  function num(v) { return Commons.I18n.formatNumber(v, v % 1 === 0 ? 0 : 1) }

  function submit() {
    root.save({ name: nameField.text, kcal: kcalField.text, protein: proteinField.text,
      carbs: carbsField.text, fat: fatField.text })
  }
  function clear() {
    nameField.text = ""; kcalField.text = ""; proteinField.text = ""
    carbsField.text = ""; fatField.text = ""
    nameField.forceActiveFocus()
  }
  function edit(food) {
    nameField.text = food.name
    kcalField.text = String(food.kcal)
    proteinField.text = String(food.protein)
    carbsField.text = String(food.carbs)
    fatField.text = String(food.fat)
    kcalField.forceActiveFocus()
    kcalField.selectAll()
  }

  readonly property var fields: [nameField, kcalField, proteinField, carbsField, fatField]
  function walk(from, step) {
    var at = root.fields.indexOf(from)
    if (at < 0) return
    var next = root.fields[(at + step + root.fields.length) % root.fields.length]
    next.forceActiveFocus()
    next.selectAll()
  }

  // Show a page of the library; it can hold hundreds, the panel is not a list
  // manager. The search in the meal form reaches all of them.
  property bool showAll: false
  readonly property var shown: root.showAll ? root.foods : root.foods.slice(0, 6)

  spacing: Style.space(8)
  width: parent ? parent.width : 0

  RowLayout {
    width: parent.width
    Text {
      textFormat: Text.PlainText
      text: root.t("foods.title")
      color: root.foreground
      font.family: root.fontFamily
      font.pixelSize: Style.font.bodySmall
      font.bold: true
      Layout.fillWidth: true
    }
    Text {
      textFormat: Text.PlainText
      text: root.t("foods.per100")
      color: Qt.darker(root.foreground, 1.5)
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
    }
  }

  Text {
    visible: root.foods.length === 0
    width: parent.width
    wrapMode: Text.WordWrap
    textFormat: Text.PlainText
    text: root.t("foods.empty")
    color: Qt.darker(root.foreground, 1.5)
    font.family: root.fontFamily
    font.pixelSize: Style.font.caption
    font.italic: true
  }

  Repeater {
    model: root.shown

    RowLayout {
      required property var modelData
      width: root.width
      spacing: Style.space(6)

      Text {
        textFormat: Text.PlainText
        text: modelData.name
        color: root.foreground
        font.family: root.fontFamily
        font.pixelSize: Style.font.bodySmall
        elide: Text.ElideRight
        Layout.fillWidth: true
        Layout.alignment: Qt.AlignVCenter
      }
      Text {
        textFormat: Text.PlainText
        text: root.num(modelData.kcal) + " kcal · B " + root.num(modelData.protein)
          + " · W " + root.num(modelData.carbs) + " · T " + root.num(modelData.fat)
        color: Qt.darker(root.foreground, 1.35)
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        Layout.alignment: Qt.AlignVCenter
      }
      PanelActionButton {
        // md-pencil (U+F03EB)
        iconText: "󰏫"
        tooltipText: root.t("edit")
        foreground: Qt.darker(root.foreground, 1.4)
        fontFamily: root.fontFamily
        size: Style.space(20) | 1
        onClicked: root.edit(modelData)
      }
      PanelActionButton {
        // md-close (U+F0156)
        iconText: "󰅖"
        tooltipText: root.t("remove")
        foreground: Qt.darker(root.foreground, 1.4)
        hoverColor: Commons.Color.urgent
        fontFamily: root.fontFamily
        size: Style.space(20) | 1
        onClicked: root.remove(modelData.id)
      }
    }
  }

  Button {
    visible: root.foods.length > 6
    text: root.showAll ? root.t("foods.less") : root.t("foods.more").arg(Commons.I18n.formatNumber(root.foods.length))
    foreground: Qt.darker(root.foreground, 1.3)
    fontFamily: root.fontFamily
    fontSize: Style.font.caption
    bordered: true
    onClicked: root.showAll = !root.showAll
  }

  RowLayout {
    width: parent.width
    spacing: Style.space(6)

    TextField {
      id: nameField
      Layout.fillWidth: true
      placeholderText: root.t("foods.name")
      foreground: root.foreground
      font.family: root.fontFamily
      horizontalPadding: Style.space(8)
      verticalPadding: Style.space(6)
      Keys.onTabPressed: root.walk(nameField, 1)
      Keys.onBacktabPressed: root.walk(nameField, -1)
      Keys.onReturnPressed: root.submit()
      Keys.onEscapePressed: { text = ""; root.forceActiveFocus() }
    }
    TextField {
      id: kcalField
      Layout.preferredWidth: Style.space(56)
      placeholderText: "kcal"
      foreground: root.foreground
      font.family: root.fontFamily
      horizontalPadding: Style.space(6)
      verticalPadding: Style.space(6)
      inputMethodHints: Qt.ImhFormattedNumbersOnly
      Keys.onTabPressed: root.walk(kcalField, 1)
      Keys.onBacktabPressed: root.walk(kcalField, -1)
      Keys.onReturnPressed: root.submit()
      Keys.onEscapePressed: { text = ""; root.forceActiveFocus() }
    }
    TextField {
      id: proteinField
      Layout.preferredWidth: Style.space(44)
      placeholderText: root.t("meal.proteinPlaceholder")
      foreground: root.foreground
      font.family: root.fontFamily
      horizontalPadding: Style.space(6)
      verticalPadding: Style.space(6)
      inputMethodHints: Qt.ImhFormattedNumbersOnly
      Keys.onTabPressed: root.walk(proteinField, 1)
      Keys.onBacktabPressed: root.walk(proteinField, -1)
      Keys.onReturnPressed: root.submit()
      Keys.onEscapePressed: { text = ""; root.forceActiveFocus() }
    }
    TextField {
      id: carbsField
      Layout.preferredWidth: Style.space(44)
      placeholderText: root.t("meal.carbsPlaceholder")
      foreground: root.foreground
      font.family: root.fontFamily
      horizontalPadding: Style.space(6)
      verticalPadding: Style.space(6)
      inputMethodHints: Qt.ImhFormattedNumbersOnly
      Keys.onTabPressed: root.walk(carbsField, 1)
      Keys.onBacktabPressed: root.walk(carbsField, -1)
      Keys.onReturnPressed: root.submit()
      Keys.onEscapePressed: { text = ""; root.forceActiveFocus() }
    }
    TextField {
      id: fatField
      Layout.preferredWidth: Style.space(44)
      placeholderText: root.t("meal.fatPlaceholder")
      foreground: root.foreground
      font.family: root.fontFamily
      horizontalPadding: Style.space(6)
      verticalPadding: Style.space(6)
      inputMethodHints: Qt.ImhFormattedNumbersOnly
      Keys.onTabPressed: root.walk(fatField, 1)
      Keys.onBacktabPressed: root.walk(fatField, -1)
      Keys.onReturnPressed: root.submit()
      Keys.onEscapePressed: { text = ""; root.forceActiveFocus() }
    }
    PanelActionButton {
      // md-content-save (U+F0193)
      iconText: "󰆓"
      tooltipText: root.t("foods.save")
      foreground: Commons.Color.accent
      fontFamily: root.fontFamily
      onClicked: root.submit()
    }
  }

  Text {
    visible: root.error
    textFormat: Text.PlainText
    text: root.t("foods.needData")
    color: Commons.Color.urgent
    font.family: root.fontFamily
    font.pixelSize: Style.font.caption
  }
}
