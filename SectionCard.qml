import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Rounded card wrapping one panel section: a faint surface over the panel
// background with a hairline border, so sections read as groups instead of a
// flat list of separators.
Item {
  id: root

  property color foreground: Commons.Color.foreground
  property real padding: Style.space(10)

  default property alias content: contentColumn.data

  implicitHeight: contentColumn.implicitHeight + 2 * padding

  readonly property color _tint: Qt.rgba(foreground.r, foreground.g, foreground.b, 0.04)
  readonly property color _border: Qt.rgba(foreground.r, foreground.g, foreground.b, 0.10)

  Rectangle {
    anchors.fill: parent
    radius: Style.cornerRadius
    color: root._tint
    border.width: 1
    border.color: root._border
  }

  Column {
    id: contentColumn
    x: root.padding
    y: root.padding
    width: root.width - 2 * root.padding
    spacing: Style.space(8)
  }
}