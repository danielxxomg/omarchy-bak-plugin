import QtQuick

Item {
  property bool checked: false
  property bool interactive: true
  property bool busy: false
  property color accent: "#38bdf8"

  signal toggled()

  implicitWidth: 36
  implicitHeight: 20
}
