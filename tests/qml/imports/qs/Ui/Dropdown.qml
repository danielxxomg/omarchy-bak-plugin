import QtQuick

Item {
  property bool showLabel: true
  property bool popupOpen: false
  property var options: []
  property var value: ""
  property real rowHeight: 26

  signal changed(var nextValue)

  implicitWidth: 180
  implicitHeight: rowHeight
}
