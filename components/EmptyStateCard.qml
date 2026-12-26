import QtQuick
import qs.Commons
import qs.Commons as Commons

Rectangle {
  id: root

  property string title: ""
  property string description: ""
  property int titleSize: Style.font.subtitle
  property color subtleText: Util.alpha(Commons.Color.popups.text, 0.80)
  default property alias actions: actionsFlow.data

  width: parent ? parent.width : Style.space(400)
  radius: Style.cornerRadius
  color: Util.alpha(Commons.Color.foreground, 0.05)
  implicitHeight: contentCol.implicitHeight + Style.spacing.xl * 2

  Column {
    id: contentCol
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    anchors.margins: Style.spacing.xl
    spacing: Style.spacing.md

    Text {
      width: parent.width
      text: root.title
      textFormat: Text.PlainText
      color: Commons.Color.popups.text
      font.family: Style.font.family
      font.pixelSize: root.titleSize
      font.bold: true
      wrapMode: Text.Wrap
    }

    Text {
      width: parent.width
      text: root.description
      textFormat: Text.PlainText
      color: root.subtleText
      font.family: Style.font.family
      font.pixelSize: Style.font.bodySmall
      wrapMode: Text.Wrap
    }

    Flow {
      id: actionsFlow
      width: parent.width
      spacing: Style.spacing.sm
    }
  }
}
