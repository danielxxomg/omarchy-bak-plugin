import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../BakModel.js" as BakModel
import "../components"

Column {
  id: root

  property var service: null
  property int cursorIndex: -1

  signal openTab(string tabId)
  signal openDiff(string fromRef, string toRef, string pathFilter)
  signal openConfirm(string mode, string payload)
  signal snapWithLabel(string label)

  readonly property bool svcOk: root.service !== null
  readonly property bool bakMissing: root.svcOk && root.service.bakMissing === true
  readonly property string repoState: root.svcOk ? String(root.service.repoState || "loading") : "unavailable"
  readonly property bool isLoading: root.svcOk && root.service.loading === true
  readonly property bool isBusy: root.svcOk && root.service.busy === true
  readonly property int driftedCount: root.svcOk ? Math.max(0, Number(root.service.driftedCount) || 0) : 0
  readonly property var trackedAgents: root.svcOk && Array.isArray(root.service.trackedAgents) ? root.service.trackedAgents : []
  readonly property var lastSnapshot: root.svcOk ? root.service.lastSnapshot : null
  readonly property var recentSnapshots: root.svcOk && Array.isArray(root.service.recentSnapshots) ? root.service.recentSnapshots : []
  readonly property string listNextCursor: root.svcOk ? String(root.service.listNextCursor || "") : ""
  readonly property var statusWarnings: root.svcOk && Array.isArray(root.service.statusWarnings) ? root.service.statusWarnings : []
  readonly property bool schedulerInstalled: root.svcOk && root.service.schedulerInstalled === true
  readonly property bool schedulerEnabled: root.svcOk && root.service.schedulerEnabled !== false
  readonly property int schedulerIntervalSeconds: root.svcOk ? Math.max(0, Number(root.service.schedulerIntervalSeconds) || 0) : 0
  readonly property bool schedulerStale: root.svcOk && root.service.schedulerStale === true
  readonly property bool schedulerQuietNote: root.svcOk && root.service.schedulerQuietNote === true
  readonly property bool includeCredentials: root.svcOk && root.service.includeCredentials === true
  readonly property string includeCredentialsEnabledAt: root.svcOk ? String(root.service.includeCredentialsEnabledAt || "") : ""
  readonly property color subtleText: Util.alpha(Commons.Color.popups.text, 0.80)

  readonly property var filteredWarnings: {
    if (!root.includeCredentials) return root.statusWarnings
    const out = []
    for (let i = 0; i < root.statusWarnings.length; i++) {
      const w = String(root.statusWarnings[i] || "")
      if (/include_credentials|credentials?\s+(?:are\s+)?(?:on|enabled|backup|inclusion|mode)/i.test(w)) continue
      out.push(w)
    }
    return out
  }

  readonly property var previewSnapshots: root.recentSnapshots.slice(0, 3)
  readonly property bool hasMoreSnapshots: root.recentSnapshots.length > 3 || root.listNextCursor !== ""
  readonly property bool showSkeleton: root.isLoading && !root.lastSnapshot && !root.bakMissing && root.repoState !== "uninitialized"
  readonly property bool showUninitialized: !root.bakMissing && root.repoState === "uninitialized"
  readonly property bool showNormal: !root.bakMissing && !root.showUninitialized && !root.showSkeleton

  width: parent ? parent.width : Style.space(412)
  spacing: Style.spacing.lg

  function formatInterval(seconds) {
    const s = Math.max(0, Math.round(Number(seconds) || 0))
    if (s <= 0) return "Manual"
    if (s % 3600 === 0) return String(s / 3600) + "h"
    if (s % 60 === 0) return String(s / 60) + "m"
    return String(s) + "s"
  }

  function snapshotAge(iso) {
    const rel = BakModel.relativeAge(iso)
    if (rel) return rel
    return BakModel.shortTimestamp(iso)
  }

  function shortId(id) {
    const s = String(id || "")
    if (s.length <= 16) return s
    return s.slice(0, 8) + "…" + s.slice(-6)
  }

  function activateCursor() {
    if (!root.showNormal) return
    if (root.cursorIndex === 0) {
      root.openDiff("", "", "")
      return
    }
    if (root.cursorIndex === 1) {
      root.openTab("history")
      return
    }
    if (root.cursorIndex === 2) {
      root.openTab(root.schedulerStale && !root.schedulerQuietNote ? "doctor" : "config")
      return
    }
    const snapIdx = root.cursorIndex - 3
    if (snapIdx >= 0 && snapIdx < root.previewSnapshots.length) {
      const snap = root.previewSnapshots[snapIdx]
      if (snap && snap.id) root.openDiff(String(snap.id), "", "")
    }
  }

  function reasonColor(reason) {
    if (reason === "pre-restore" || reason === "pre-export") return Commons.Color.warning
    if (reason === "scheduled" || reason === "hook") return Commons.Color.accent
    return Commons.Color.foreground
  }

  function submitQuickSnap() {
    if (root.isBusy || root.bakMissing) return
    const cleaned = BakModel.sanitizeLabel(snapLabelField.text)
    root.snapWithLabel(cleaned)
    snapLabelField.text = ""
    snapLabelField.focus = false
  }

  // Missing CLI state — never shows stale snapshot data.
  Rectangle {
    visible: root.bakMissing
    width: parent.width
    radius: Style.cornerRadius
    color: Util.alpha(Commons.Color.urgent, 0.10)
    border.color: Util.alpha(Commons.Color.urgent, 0.28)
    border.width: 1
    implicitHeight: missingCol.implicitHeight + Style.spacing.xl * 2

    Column {
      id: missingCol
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: Style.spacing.xl
      spacing: Style.spacing.md

      Text {
        width: parent.width
        text: "bak CLI not found"
        textFormat: Text.PlainText
        color: Commons.Color.urgent
        font.family: Style.font.family
        font.pixelSize: Style.font.title
        font.bold: true
        wrapMode: Text.Wrap
      }

      Text {
        width: parent.width
        text: "Install bak 2.0.0 and ensure it is on PATH, then refresh. You can install via cargo or GitHub Releases:"
        textFormat: Text.PlainText
        color: Commons.Color.popups.text
        font.family: Style.font.family
        font.pixelSize: Style.font.bodySmall
        wrapMode: Text.Wrap
      }

      Rectangle {
        width: parent.width
        radius: Math.max(2, Style.cornerRadius)
        color: Util.alpha(Commons.Color.background, 0.55)
        implicitHeight: installCmdText.implicitHeight + Style.spacing.md * 2

        Text {
          id: installCmdText
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          anchors.margins: Style.spacing.md
          text: "cargo install bak-cli --locked"
          textFormat: Text.PlainText
          color: Commons.Color.foreground
          font.family: Style.font.family
          font.pixelSize: Style.font.bodySmall
          wrapMode: Text.WrapAnywhere
        }
      }

      Text {
        width: parent.width
        text: "Or download a release binary from github.com/danielxxomg/bak-cli/releases."
        textFormat: Text.PlainText
        color: root.subtleText
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
        wrapMode: Text.Wrap
      }

      Button {
        text: root.isBusy ? "Checking..." : "Refresh"
        iconText: "󰑐"
        iconSpinning: root.isBusy && root.svcOk && root.service.activeOperation === "status"
        bordered: true
        enabled: !root.isBusy
        opacity: enabled ? 1.0 : 0.45
        onClicked: if (root.svcOk) root.service.refresh()
      }
    }
  }

  // Uninitialized repository welcome state.
  Rectangle {
    visible: root.showUninitialized
    width: parent.width
    radius: Style.cornerRadius
    color: Util.alpha(Commons.Color.foreground, 0.05)
    implicitHeight: uninitCol.implicitHeight + Style.spacing.xl * 2

    Column {
      id: uninitCol
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: Style.spacing.xl
      spacing: Style.spacing.md

      Text {
        width: parent.width
        text: "No snapshots yet"
        textFormat: Text.PlainText
        color: Commons.Color.popups.text
        font.family: Style.font.family
        font.pixelSize: Style.font.title
        font.bold: true
        wrapMode: Text.Wrap
      }

      Text {
        width: parent.width
        text: root.trackedAgents.length > 0
          ? ("Ready to snapshot " + root.trackedAgents.length + " detected agent config" + (root.trackedAgents.length === 1 ? "" : "s") + ": " + root.trackedAgents.join(", ") + ".")
          : "Create your first local snapshot to start tracking changes across your agent configurations."
        textFormat: Text.PlainText
        color: root.subtleText
        font.family: Style.font.family
        font.pixelSize: Style.font.bodySmall
        wrapMode: Text.Wrap
      }

      Flow {
        width: parent.width
        spacing: Style.spacing.sm

        Button {
          text: root.isBusy ? "Creating..." : "Create first snapshot"
          bordered: true
          selected: true
          enabled: !root.isBusy
          opacity: enabled ? 1.0 : 0.45
          onClicked: root.snapWithLabel("")
        }

        Button {
          text: "Run doctor"
          bordered: true
          onClicked: root.openTab("doctor")
        }
      }
    }
  }

  // Initial loading skeleton (3 subtle rows matching stats + actions + preview).
  Column {
    visible: root.showSkeleton
    width: parent.width
    spacing: Style.spacing.md

    RowLayout {
      width: parent.width
      spacing: Style.spacing.sm

      Repeater {
        model: 3
        Rectangle {
          Layout.fillWidth: true
          Layout.preferredWidth: 1
          implicitHeight: Style.space(58)
          radius: Style.cornerRadius
          color: Util.alpha(Commons.Color.foreground, 0.08)
        }
      }
    }

    Rectangle {
      width: parent.width
      implicitHeight: Style.space(32)
      radius: Style.cornerRadius
      color: Util.alpha(Commons.Color.foreground, 0.08)
    }

    Repeater {
      model: 3
      Rectangle {
        width: parent.width
        implicitHeight: Style.space(42)
        radius: Style.cornerRadius
        color: Util.alpha(Commons.Color.foreground, 0.08)
      }
    }
  }

  // Normal populated overview.
  Column {
    visible: root.showNormal
    width: parent.width
    spacing: Style.spacing.lg

    // Equal-width stat tiles.
    RowLayout {
      width: parent.width
      spacing: Style.spacing.sm

      StatTile {
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredWidth: 1
        hasCursor: root.cursorIndex === 0
        label: "Drifted"
        value: String(root.driftedCount)
        meta: root.trackedAgents.length > 0
          ? (root.trackedAgents.length + (root.trackedAgents.length === 1 ? " agent" : " agents"))
          : "No agents"
        tone: root.repoState === "error"
          ? "urgent"
          : (root.driftedCount > 0 || root.repoState === "degraded" ? "warning" : "accent")
        onClicked: root.openDiff("", "", "")
      }

      StatTile {
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredWidth: 1
        hasCursor: root.cursorIndex === 1
        label: "Snapshots"
        value: String(root.recentSnapshots.length) + (root.listNextCursor !== "" ? "+" : "")
        meta: root.lastSnapshot
          ? (BakModel.formatBytes(root.lastSnapshot.dedupBytes) + " · " + root.snapshotAge(root.lastSnapshot.createdAt))
          : "None yet"
        tone: "muted"
        onClicked: root.openTab("history")
      }

      StatTile {
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredWidth: 1
        hasCursor: root.cursorIndex === 2
        label: "Scheduler"
        value: root.schedulerInstalled && root.schedulerEnabled
          ? root.formatInterval(root.schedulerIntervalSeconds)
          : (root.schedulerInstalled ? "Paused" : "Manual")
        meta: !root.schedulerInstalled || !root.schedulerEnabled
          ? "Off"
          : (root.schedulerQuietNote ? "Quiet" : (root.schedulerStale ? "Stale" : "Active"))
        tone: root.schedulerStale && !root.schedulerQuietNote
          ? "warning"
          : (root.schedulerQuietNote || !root.schedulerInstalled || !root.schedulerEnabled ? "muted" : "accent")
        onClicked: root.openTab(root.schedulerStale && !root.schedulerQuietNote ? "doctor" : "config")
      }
    }

    // Actionable status alerts (only rendered when present).
    Column {
      visible: root.filteredWarnings.length > 0 || root.schedulerQuietNote || root.includeCredentials
      width: parent.width
      spacing: Style.spacing.xs

      Repeater {
        model: root.filteredWarnings

        Rectangle {
          width: parent.width
          radius: Style.cornerRadius
          color: Util.alpha(Commons.Color.warning, 0.10)
          implicitHeight: warnText.implicitHeight + Style.spacing.sm * 2

          Text {
            id: warnText
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.margins: Style.spacing.md
            text: BakModel.clipText(modelData, 200)
            textFormat: Text.PlainText
            color: Commons.Color.warning
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
            wrapMode: Text.Wrap
          }
        }
      }

      Rectangle {
        visible: root.schedulerQuietNote
        width: parent.width
        radius: Style.cornerRadius
        color: Util.alpha(Commons.Color.foreground, 0.06)
        implicitHeight: quietNoteText.implicitHeight + Style.spacing.sm * 2

        Text {
          id: quietNoteText
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          anchors.margins: Style.spacing.md
          text: "No changes to record: quiet systems do not bump last_run_at when a scheduled run skips an identical snapshot, so the timer is not necessarily broken."
          textFormat: Text.PlainText
          color: root.subtleText
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          wrapMode: Text.Wrap
        }
      }

      Rectangle {
        visible: root.includeCredentials
        width: parent.width
        radius: Style.cornerRadius
        color: Util.alpha(Commons.Color.warning, 0.10)
        implicitHeight: Math.max(credsRow.implicitHeight + Style.spacing.sm * 2, Style.space(30))

        RowLayout {
          id: credsRow
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          anchors.leftMargin: Style.spacing.md
          anchors.rightMargin: Style.spacing.sm
          spacing: Style.spacing.sm

          Text {
            Layout.fillWidth: true
            text: "Credential backups are ON" + (root.includeCredentialsEnabledAt ? (" (since " + BakModel.shortTimestamp(root.includeCredentialsEnabledAt) + ")") : "")
            textFormat: Text.PlainText
            color: Commons.Color.warning
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
            wrapMode: Text.Wrap
          }

          Button {
            text: "Manage"
            fontSize: Style.font.caption
            horizontalPadding: Style.spacing.md
            verticalPadding: Style.spacing.xs
            onClicked: root.openTab("config")
          }
        }
      }
    }

    // Quick actions (wrapping Flow for narrow widths / large font scale).
    Flow {
      width: parent.width
      spacing: Style.spacing.sm

      Button {
        text: "Diff latest"
        bordered: true
        enabled: root.lastSnapshot !== null
        opacity: enabled ? 1.0 : 0.45
        onClicked: root.openDiff("", "", "")
      }

      Button {
        text: "Undo last restore"
        bordered: true
        enabled: !root.isBusy && root.lastSnapshot !== null
        opacity: enabled ? 1.0 : 0.45
        onClicked: if (root.svcOk) root.service.previewUndo()
      }

      Button {
        text: "Run doctor"
        bordered: true
        onClicked: root.openTab("doctor")
      }
    }

    // Quick snapshot bar.
    RowLayout {
      width: parent.width
      spacing: Style.spacing.sm

      TextField {
        id: snapLabelField
        Layout.fillWidth: true
        placeholderText: "Optional snapshot label..."
        maximumLength: 128
        enabled: !root.isBusy && !root.bakMissing
        onAccepted: root.submitQuickSnap()
        Keys.onEscapePressed: function(event) {
          focus = false
          event.accepted = true
        }
      }

      Button {
        text: root.isBusy && root.svcOk && root.service.activeOperation === "snap"
          ? "Saving..."
          : (snapLabelField.text.trim().length > 0 ? "Save labeled" : "Save")
        bordered: true
        selected: true
        enabled: !root.isBusy && !root.bakMissing
        opacity: enabled ? 1.0 : 0.45
        onClicked: root.submitQuickSnap()
      }
    }

    PanelSeparator {
      width: parent.width
    }

    // Latest snapshots preview (top 3).
    Column {
      width: parent.width
      spacing: Style.spacing.xs

      RowLayout {
        width: parent.width
        spacing: Style.spacing.sm

        Text {
          text: "Recent snapshots"
          textFormat: Text.PlainText
          color: root.subtleText
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          font.bold: true
          Layout.fillWidth: true
          elide: Text.ElideRight
        }

        Button {
          visible: root.hasMoreSnapshots
          text: "View all →"
          fontSize: Style.font.caption
          horizontalPadding: Style.spacing.sm
          verticalPadding: Style.spacing.xxs
          onClicked: root.openTab("history")
        }
      }

      Text {
        visible: root.previewSnapshots.length === 0
        width: parent.width
        text: "No snapshots returned yet."
        textFormat: Text.PlainText
        color: root.subtleText
        font.family: Style.font.family
        font.pixelSize: Style.font.bodySmall
        wrapMode: Text.Wrap
      }

      Repeater {
        model: root.previewSnapshots

        CursorSurface {
          id: snapRow
          width: parent.width
          hasCursor: root.cursorIndex === (3 + index) || rowMouse.containsMouse
          implicitHeight: rowCol.implicitHeight + Style.spacing.md * 2

          MouseArea {
            id: rowMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.openDiff(String(modelData.id || ""), "", "")
          }

          Column {
            id: rowCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: Style.spacing.md
            anchors.rightMargin: Style.spacing.md
            spacing: Style.spacing.xxs

            RowLayout {
              width: parent.width
              spacing: Style.spacing.sm

              Text {
                Layout.fillWidth: true
                text: modelData.label ? String(modelData.label) : root.shortId(modelData.id)
                textFormat: Text.PlainText
                color: Commons.Color.popups.text
                font.family: Style.font.family
                font.pixelSize: Style.font.bodySmall
                font.bold: Boolean(modelData.label)
                elide: Text.ElideRight
              }

              Rectangle {
                radius: Math.max(2, Style.cornerRadius)
                color: Util.alpha(root.reasonColor(modelData.reason), 0.12)
                implicitWidth: reasonText.implicitWidth + Style.spacing.sm * 2
                implicitHeight: reasonText.implicitHeight + Style.spacing.xxs * 2

                Text {
                  id: reasonText
                  anchors.centerIn: parent
                  text: String(modelData.reason || "manual")
                  textFormat: Text.PlainText
                  color: modelData.reason === "pre-restore" || modelData.reason === "pre-export"
                    ? Commons.Color.warning
                    : (modelData.reason === "scheduled" || modelData.reason === "hook"
                      ? Commons.Color.accent
                      : root.subtleText)
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                }
              }

              Rectangle {
                visible: modelData.containsCredentials === true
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
                visible: modelData.containsRotatingAuth === true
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
                text: root.snapshotAge(modelData.createdAt)
                textFormat: Text.PlainText
                color: root.subtleText
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
              }
            }

            Text {
              width: parent.width
              text: (modelData.label ? (root.shortId(modelData.id) + " · ") : "")
                + String(modelData.fileCount || 0) + " file" + (Number(modelData.fileCount) === 1 ? "" : "s")
                + " · " + BakModel.formatBytes(modelData.dedupBytes)
                + (Array.isArray(modelData.agents) && modelData.agents.length > 0 ? (" · " + modelData.agents.join(", ")) : "")
              textFormat: Text.PlainText
              color: root.subtleText
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
              elide: Text.ElideRight
            }
          }
        }
      }
    }
  }
}
