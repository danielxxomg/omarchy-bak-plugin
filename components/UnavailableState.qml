import QtQuick
import qs.Commons
import qs.Commons as Commons

Rectangle {
  id: root

  property string message: ""
  property color toneColor: Commons.Color.urgent
  property real toneOpacity: 0.10
  property color textColor: Commons.Color.foreground
  property int fontSize: Style.font.bodySmall

  width: parent ? parent.width : Style.space(400)
  radius: Style.cornerRadius
  color: Util.alpha(root.toneColor, root.toneOpacity)
  implicitHeight: noteText.implicitHeight + Style.spacing.md * 2

  Text {
    id: noteText
    textFormat: Text.PlainText
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    anchors.leftMargin: Style.spacing.lg
    anchors.rightMargin: Style.spacing.lg
    wrapMode: Text.Wrap
    color: root.textColor
    font.family: Style.font.family
    font.pixelSize: root.fontSize
    text: root.message
  }
}
