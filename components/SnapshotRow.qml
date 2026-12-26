import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../BakParsers.js" as BakParsers

CursorSurface {
  id: root

  property var snapshot: ({})
  property bool cursorActive: false
  property bool showActions: false
  property bool actionsEnabled: true
  property bool alwaysShowShortId: false
  property bool clickOpensDiff: false

  signal diffRequested(string snapId)
  signal restoreRequested(string snapId)

  readonly property color subtleText: Util.alpha(Commons.Color.popups.text, 0.80)
  readonly property string snapId: root.snapshot && root.snapshot.id ? String(root.snapshot.id) : ""
  readonly property string shortSnapId: BakParsers.shortSnapshotId(root.snapId)
  readonly property string reason: root.snapshot && root.snapshot.reason ? String(root.snapshot.reason) : "manual"
  readonly property bool isWarnReason: root.reason === "pre-restore" || root.reason === "pre-export"
  readonly property bool isAccentReason: root.reason === "scheduled" || root.reason === "hook"
  readonly property color reasonTint: root.isWarnReason
    ? Commons.Color.warning
    : (root.isAccentReason ? Commons.Color.accent : Commons.Color.foreground)
  readonly property color reasonTextColor: root.isWarnReason
    ? Commons.Color.warning
    : (root.isAccentReason ? Commons.Color.accent : root.subtleText)
  readonly property string ageText: {
    const iso = root.snapshot && root.snapshot.createdAt ? String(root.snapshot.createdAt) : ""
    const rel = BakParsers.relativeAge(iso)
    return rel ? rel : BakParsers.shortTimestamp(iso)
  }
  readonly property string subtitleText: {
    const label = root.snapshot && root.snapshot.label ? String(root.snapshot.label) : ""
    const fileCount = root.snapshot ? Number(root.snapshot.fileCount || 0) : 0
    const dedupBytes = root.snapshot ? root.snapshot.dedupBytes : 0
    const agents = root.snapshot && Array.isArray(root.snapshot.agents) ? root.snapshot.agents : []
    const prefix = (root.alwaysShowShortId || label !== "") ? (root.shortSnapId + " · ") : ""
    return prefix
      + String(fileCount) + " file" + (fileCount === 1 ? "" : "s")
      + " · " + BakParsers.formatBytes(dedupBytes)
      + (agents.length > 0 ? (" · " + agents.join(", ")) : "")
  }

  width: parent ? parent.width : Style.space(380)
  hasCursor: root.cursorActive || (root.clickOpensDiff ? rowMouse.containsMouse : rowHover.hovered)
  implicitHeight: rowCol.implicitHeight + Style.spacing.md * 2

  HoverHandler {
    id: rowHover
    enabled: !root.clickOpensDiff
  }

  MouseArea {
    id: rowMouse
    visible: root.clickOpensDiff
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: root.diffRequested(root.snapId)
  }

  Column {
    id: rowCol
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    anchors.leftMargin: Style.spacing.md
    anchors.rightMargin: Style.spacing.md
    spacing: root.showActions ? Style.spacing.xs : Style.spacing.xxs

    RowLayout {
      width: parent.width
      spacing: Style.spacing.sm

      Text {
        Layout.fillWidth: true
        text: root.snapshot && root.snapshot.label ? String(root.snapshot.label) : root.shortSnapId
        textFormat: Text.PlainText
        color: Commons.Color.popups.text
        font.family: Style.font.family
        font.pixelSize: Style.font.bodySmall
        font.bold: Boolean(root.snapshot && root.snapshot.label)
        elide: Text.ElideRight
      }

      Rectangle {
        radius: Math.max(2, Style.cornerRadius)
        color: Util.alpha(root.reasonTint, 0.12)
        implicitWidth: reasonText.implicitWidth + Style.spacing.sm * 2
        implicitHeight: reasonText.implicitHeight + Style.spacing.xxs * 2

        Text {
          id: reasonText
          anchors.centerIn: parent
          text: root.reason
          textFormat: Text.PlainText
          color: root.reasonTextColor
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }
      }

      Rectangle {
        visible: Boolean(root.snapshot && root.snapshot.containsCredentials === true)
        radius: Math.max(2, Style.cornerRadius)
        color: Util.alpha(Commons.Color.warning, 0.14)
        implicitWidth: credsBadgeText.implicitWidth + Style.spacing.sm * 2
        implicitHeight: credsBadgeText.implicitHeight + Style.spacing.xxs * 2

        Text {
          id: credsBadgeText
          anchors.centerIn: parent
          text: "creds"
          textFormat: Text.PlainText
          color: Commons.Color.warning
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }
      }

      Rectangle {
        visible: Boolean(root.snapshot && root.snapshot.containsRotatingAuth === true)
        radius: Math.max(2, Style.cornerRadius)
        color: Util.alpha(Commons.Color.foreground, 0.08)
        implicitWidth: authBadgeText.implicitWidth + Style.spacing.sm * 2
        implicitHeight: authBadgeText.implicitHeight + Style.spacing.xxs * 2

        Text {
          id: authBadgeText
          anchors.centerIn: parent
          text: "auth"
          textFormat: Text.PlainText
          color: root.subtleText
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }
      }

      Text {
        text: root.ageText
        textFormat: Text.PlainText
        color: root.subtleText
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }
    }

    Text {
      width: parent.width
      text: root.subtitleText
      textFormat: Text.PlainText
      color: root.subtleText
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
      elide: Text.ElideRight
    }

    Row {
      visible: root.showActions
      spacing: Style.spacing.sm

      Button {
        text: "Diff"
        fontSize: Style.font.caption
        horizontalPadding: Style.spacing.md
        verticalPadding: Style.spacing.xxs
        bordered: true
        onClicked: root.diffRequested(root.snapId)
      }

      Button {
        text: "Restore"
        fontSize: Style.font.caption
        horizontalPadding: Style.spacing.md
        verticalPadding: Style.spacing.xxs
        bordered: true
        enabled: root.actionsEnabled
        opacity: enabled ? 1.0 : 0.45
        onClicked: root.restoreRequested(root.snapId)
      }
    }
  }
}
