import QtQuick

Item {
  property string iconText: ""
  property real fontSize: 12
  property real size: 20
  property color foreground: "#ffffff"
  property color hoverColor: "#ffffff"
  property string tooltipText: ""

  signal clicked()

  implicitWidth: size
  implicitHeight: size
}
