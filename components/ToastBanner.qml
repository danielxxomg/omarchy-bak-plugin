import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Item {
  id: root

  property string errorText: ""
  property string errorHint: ""
  property bool errorRetryable: false
  property string noticeText: ""
  property string busyText: ""

  signal retryRequested()
  signal dismissErrorRequested()
  signal dismissNoticeRequested()

  readonly property string mode: root.errorText !== ""
    ? "error"
    : (root.noticeText !== "" ? "notice" : (root.busyText !== "" ? "busy" : ""))
  readonly property color toneColor: root.mode === "error"
    ? Commons.Color.urgent
    : (root.mode === "notice" ? Commons.Color.accent : Commons.Color.muted)

  visible: root.mode !== ""
  implicitHeight: root.mode !== "" ? banner.implicitHeight : 0
  implicitWidth: Style.space(360)

  Rectangle {
    id: banner
    width: root.width
    radius: Style.cornerRadius
    color: Util.alpha(root.toneColor, root.mode === "busy" ? 0.08 : 0.12)
    border.color: Util.alpha(root.toneColor, root.mode === "busy" ? 0.18 : 0.28)
    border.width: 1
    implicitHeight: innerRow.implicitHeight + Style.spacing.md * 2

    Behavior on color { ColorAnimation { duration: Style.duration(140) } }

    RowLayout {
      id: innerRow
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: Style.spacing.lg
      anchors.rightMargin: Style.spacing.md
      spacing: Style.spacing.md

      Text {
        Layout.alignment: root.mode === "error" && root.errorHint !== "" ? Qt.AlignTop : Qt.AlignVCenter
        Layout.topMargin: root.mode === "error" && root.errorHint !== "" ? Style.space(1) : 0
        text: root.mode === "error"
          ? "\udb80\udc26"
          : (root.mode === "notice" ? "\udb80\udd2c" : "\udb81\udc50")
        textFormat: Text.PlainText
        color: root.toneColor
        font.family: Style.font.family
        font.pixelSize: Style.font.body
        transformOrigin: Item.Center

        RotationAnimation on rotation {
          from: 0
          to: 360
          duration: Style.duration(900)
          loops: Animation.Infinite
          running: root.mode === "busy" && !Style.reduceMotion
        }
      }

      Column {
        Layout.fillWidth: true
        Layout.alignment: Qt.AlignVCenter
        spacing: Style.space(2)

        Text {
          width: parent.width
          text: root.mode === "error"
            ? root.errorText
            : (root.mode === "notice" ? root.noticeText : root.busyText)
          textFormat: Text.PlainText
          wrapMode: Text.Wrap
          maximumLineCount: 3
          elide: Text.ElideRight
          color: root.mode === "error" ? Commons.Color.urgent : Commons.Color.popups.text
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }

        Text {
          visible: root.mode === "error" && root.errorHint !== ""
          width: parent.width
          text: root.errorHint
          textFormat: Text.PlainText
          wrapMode: Text.Wrap
          maximumLineCount: 2
          elide: Text.ElideRight
          color: Commons.Color.muted
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }
      }

      Button {
        visible: root.mode === "error" && root.errorRetryable
        Layout.alignment: Qt.AlignVCenter
        text: "Retry"
        bordered: true
        fontSize: Style.font.caption
        horizontalPadding: Style.spacing.md
        verticalPadding: Style.spacing.xs
        foreground: Commons.Color.urgent
        accent: Commons.Color.urgent
        onClicked: root.retryRequested()
      }

      PanelActionButton {
        visible: root.mode === "error" || root.mode === "notice"
        Layout.alignment: Qt.AlignVCenter
        iconText: "\udb80\udd56"
        fontSize: Style.font.caption
        size: Style.space(20)
        foreground: Commons.Color.muted
        hoverColor: root.mode === "error" ? Commons.Color.urgent : Commons.Color.popups.text
        tooltipText: "Dismiss"
        onClicked: {
          if (root.mode === "error") root.dismissErrorRequested()
          else root.dismissNoticeRequested()
        }
      }
    }
  }
}
