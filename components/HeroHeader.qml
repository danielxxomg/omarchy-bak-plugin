import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../BakParsers.js" as BakParsers
import "../BakPresenters.js" as BakPresenters

Rectangle {
  id: root

  property var service: null
  property bool compact: false

  signal snapRequested()
  signal refreshRequested()
  signal credsBadgeClicked()

  readonly property bool svcOk: root.service !== null
  readonly property bool bakMissing: root.svcOk && root.service.bakMissing === true
  readonly property string repoState: root.svcOk ? String(root.service.repoState || "loading") : "unavailable"
  readonly property int driftedCount: root.svcOk ? Math.max(0, Number(root.service.driftedCount || 0)) : 0
  readonly property bool schedulerStale: root.svcOk && root.service.schedulerStale === true
  readonly property bool schedulerQuietNote: root.svcOk && root.service.schedulerQuietNote === true
  readonly property bool includeCreds: root.svcOk && root.service.includeCredentials === true
  readonly property bool hasError: root.svcOk && String(root.service.lastError || "") !== ""
  readonly property bool busy: root.svcOk && root.service.busy === true
  readonly property string activeOp: root.svcOk ? String(root.service.activeOperation || "") : ""
  readonly property bool isSnapping: root.busy && root.activeOp === "snap"
  readonly property bool isRefreshing: root.busy && (root.activeOp === "status" || root.activeOp === "list")
  readonly property int agentCount: root.svcOk && Array.isArray(root.service.trackedAgents) ? root.service.trackedAgents.length : 0

  readonly property string toneName: root.svcOk
    ? BakPresenters.statusTone(
        root.repoState,
        root.bakMissing,
        root.schedulerStale && !root.schedulerQuietNote,
        root.includeCreds,
        root.hasError
      )
    : "muted"

  readonly property color toneColor: {
    if (root.toneName === "urgent") return Commons.Color.urgent
    if (root.toneName === "warning") return Commons.Color.warning
    if (root.toneName === "accent" || root.toneName === "clean") return Commons.Color.accent
    return Commons.Color.muted
  }

  readonly property string statusGlyph: {
    if (!root.svcOk || root.bakMissing || root.repoState === "error") return "\udb82\udd9d"
    if (root.repoState === "degraded" || root.repoState === "drifted" || root.includeCreds || (root.schedulerStale && !root.schedulerQuietNote)) {
      return "\udb83\udecc"
    }
    if (root.repoState === "clean") return "\udb81\udd65"
    return "\udb80\udc3c"
  }

  readonly property string headlineText: {
    if (!root.svcOk) return "Service unavailable"
    return BakPresenters.statusHeadline(root.repoState, root.bakMissing, root.driftedCount)
  }

  readonly property string subtitleText: {
    if (!root.svcOk) return "Open under built-in Omarchy bar"
    if (root.bakMissing) return "bak CLI not found on PATH"
    var parts = []
    if (root.repoState === "uninitialized") {
      parts.push("No snapshots yet")
    } else if (root.service.lastSnapshot && root.service.lastSnapshot.createdAt) {
      const age = BakParsers.relativeAge(root.service.lastSnapshot.createdAt)
      if (age !== "") parts.push("Last " + age)
    } else if (root.service.loading === true) {
      parts.push("Checking status...")
    }
    if (root.driftedCount > 0) parts.push(root.driftedCount + " drifted")
    if (root.agentCount > 0) parts.push(root.agentCount + (root.agentCount === 1 ? " agent" : " agents"))
    return parts.join(" · ")
  }

  width: parent ? parent.width : implicitWidth
  implicitWidth: Style.space(380)
  implicitHeight: heroRow.implicitHeight + (root.compact ? Style.spacing.md : Style.spacing.lg) * 2
  radius: Style.cornerRadius
  color: Util.alpha(root.toneColor, 0.10)
  border.color: Util.alpha(root.toneColor, 0.28)
  border.width: 1

  Behavior on color { ColorAnimation { duration: Style.duration(160) } }
  Behavior on border.color { ColorAnimation { duration: Style.duration(160) } }

  RowLayout {
    id: heroRow
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    anchors.leftMargin: Style.spacing.lg
    anchors.rightMargin: Style.spacing.md
    spacing: Style.spacing.md

    Rectangle {
      Layout.alignment: Qt.AlignVCenter
      Layout.preferredWidth: root.compact ? Style.space(26) : Style.space(32)
      Layout.preferredHeight: root.compact ? Style.space(26) : Style.space(32)
      radius: Math.max(Style.cornerRadius, Style.space(6))
      color: Util.alpha(root.toneColor, 0.16)

      Text {
        anchors.centerIn: parent
        text: root.statusGlyph
        textFormat: Text.PlainText
        color: root.toneColor
        font.family: Style.font.family
        font.pixelSize: root.compact ? Style.font.title : Style.font.iconLarge
      }
    }

    Column {
      Layout.fillWidth: true
      Layout.alignment: Qt.AlignVCenter
      spacing: Style.space(1)

      Text {
        width: parent.width
        text: root.headlineText
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: Commons.Color.popups.text
        font.family: Style.font.family
        font.pixelSize: root.compact ? Style.font.subtitle : Style.font.title
        font.bold: true
      }

      Text {
        visible: root.subtitleText !== ""
        width: parent.width
        text: root.subtitleText
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: Util.alpha(Commons.Color.popups.text, 0.78)
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }
    }

    // Clickable warning pill when credential inclusion is enabled
    Rectangle {
      visible: root.includeCreds
      Layout.alignment: Qt.AlignVCenter
      radius: Math.max(2, Style.cornerRadius)
      color: credsMouse.containsMouse
        ? Util.alpha(Commons.Color.warning, 0.24)
        : Util.alpha(Commons.Color.warning, 0.14)
      border.color: Util.alpha(Commons.Color.warning, 0.42)
      border.width: 1
      implicitWidth: credsRow.implicitWidth + Style.space(10)
      implicitHeight: Style.space(22)

      Behavior on color { ColorAnimation { duration: Style.duration(120) } }

      Row {
        id: credsRow
        anchors.centerIn: parent
        spacing: Style.space(3)

        Text {
          anchors.verticalCenter: parent.verticalCenter
          text: "\udb80\udf0b"
          textFormat: Text.PlainText
          color: Commons.Color.warning
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }

        Text {
          anchors.verticalCenter: parent.verticalCenter
          text: "CREDS"
          textFormat: Text.PlainText
          color: Commons.Color.warning
          font.family: Style.font.family
          font.pixelSize: Math.max(9, Style.font.caption - 1)
          font.bold: true
        }
      }

      MouseArea {
        id: credsMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.credsBadgeClicked()
      }
    }

    Button {
      Layout.alignment: Qt.AlignVCenter
      iconText: root.isSnapping ? "\udb81\udc50" : "\udb80\udd00"
      text: root.compact ? "" : (root.isSnapping ? "Snapping" : "Snap")
      iconSpinning: root.isSnapping
      bordered: true
      fontSize: Style.font.bodySmall
      iconSize: Style.font.iconSmall
      horizontalPadding: root.compact ? Style.spacing.sm : Style.spacing.md
      verticalPadding: Style.spacing.xs
      background: Util.alpha(Commons.Color.accent, 0.14)
      foreground: Commons.Color.popups.text
      accent: Commons.Color.accent
      tooltipText: "Create snapshot (s)"
      enabled: root.svcOk && !root.bakMissing && !root.busy
      onClicked: root.snapRequested()
    }

    Button {
      Layout.alignment: Qt.AlignVCenter
      iconText: "\udb81\udc50"
      iconSpinning: root.isRefreshing
      bordered: false
      iconSize: Style.font.iconSmall
      horizontalPadding: Style.spacing.sm
      verticalPadding: Style.spacing.xs
      foreground: Util.alpha(Commons.Color.popups.text, 0.78)
      accent: Commons.Color.accent
      tooltipText: "Refresh status (r)"
      enabled: root.svcOk && !root.busy
      onClicked: root.refreshRequested()
    }
  }
}
