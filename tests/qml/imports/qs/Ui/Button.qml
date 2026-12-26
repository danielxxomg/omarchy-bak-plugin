import QtQuick

Rectangle {
  property string text: ""
  property string iconText: ""
  property real iconSize: 12
  property bool iconSpinning: false
  property bool bordered: false
  property bool selected: false
  property color foreground: "#ffffff"
  property color accent: "#38bdf8"
  property color background: "transparent"
  property real fontSize: 12
  property real horizontalPadding: 8
  property real verticalPadding: 4
  property string tooltipText: ""

  signal clicked()

  implicitWidth: Math.max(48, labelText.implicitWidth + horizontalPadding * 2)
  implicitHeight: Math.max(24, labelText.implicitHeight + verticalPadding * 2)
  color: background

  Text {
    id: labelText
    anchors.centerIn: parent
    text: parent.text !== "" ? parent.text : parent.iconText
    textFormat: Text.PlainText
    color: parent.foreground
  }

  MouseArea {
    anchors.fill: parent
    enabled: parent.enabled
    onClicked: parent.clicked()
  }
}
