import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Item {
  id: root

  property string label: ""
  property string value: ""
  property string meta: ""
  property string tone: "neutral"
  property bool hasCursor: false

  signal clicked()
  signal hovered(bool isHovered)

  readonly property color toneColor: {
    if (root.tone === "accent") return Commons.Color.accent
    if (root.tone === "warning") return Commons.Color.warning
    if (root.tone === "urgent") return Commons.Color.urgent
    if (root.tone === "muted") return Util.alpha(Commons.Color.popups.text, 0.78)
    return Commons.Color.popups.text
  }

  readonly property color surfaceTint: {
    if (root.tone === "neutral" || root.tone === "muted") {
      return Util.alpha(Commons.Color.popups.text, 0.05)
    }
    return Util.alpha(root.toneColor, 0.10)
  }

  readonly property bool _hot: root.hasCursor || mouse.containsMouse

  implicitHeight: contentCol.implicitHeight + Style.spacing.md * 2
  implicitWidth: Style.space(96)

  Rectangle {
    anchors.fill: parent
    radius: Style.cornerRadius
    color: root.surfaceTint
    Behavior on color { ColorAnimation { duration: Style.duration(140) } }
  }

  CursorSurface {
    anchors.fill: parent
    hasCursor: root._hot
    foreground: Commons.Color.popups.text
    accent: root.tone === "warning" || root.tone === "urgent" ? root.toneColor : Commons.Color.accent
    fill: Util.alpha(root.tone === "neutral" ? Commons.Color.popups.text : root.toneColor, 0.14)
  }

  Column {
    id: contentCol
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    anchors.leftMargin: Style.spacing.lg
    anchors.rightMargin: Style.spacing.lg
    spacing: Style.space(2)

    Text {
      width: parent.width
      text: root.value
      textFormat: Text.PlainText
      elide: Text.ElideRight
      color: root.tone === "neutral" ? Commons.Color.popups.text : root.toneColor
      font.family: Style.font.family
      font.pixelSize: Style.font.heading
      font.bold: true
    }

    Text {
      width: parent.width
      text: root.label
      textFormat: Text.PlainText
      elide: Text.ElideRight
      color: Util.alpha(Commons.Color.popups.text, 0.76)
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
    }

    Text {
      visible: root.meta !== ""
      width: parent.width
      text: root.meta
      textFormat: Text.PlainText
      elide: Text.ElideRight
      color: root.tone === "warning" || root.tone === "urgent"
        ? root.toneColor
        : Util.alpha(Commons.Color.popups.text, 0.78)
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
    }
  }

  MouseArea {
    id: mouse
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onContainsMouseChanged: root.hovered(containsMouse)
    onClicked: root.clicked()
  }
}
