import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "BakModel.js" as BakModel

PopupCard {
  id: root

  property var service: null
  // View modes: "main" | "undo-confirm" | "diff" | "doctor" | "creds-confirm"
  property string viewMode: "main"
  property bool credsAckChecked: false

  readonly property bool svcOk: service !== null
  readonly property bool bakMissing: svcOk && service.bakMissing === true
  readonly property bool includeCreds: svcOk && service.includeCredentials === true
  readonly property bool schedulerStale: svcOk && service.schedulerStale === true
  readonly property bool busy: svcOk && service.busy === true
  readonly property var recentList: svcOk && Array.isArray(service.recentSnapshots) ? service.recentSnapshots : []
  readonly property var undoPreview: svcOk ? service.undoPreview : null
  readonly property var diffResult: svcOk ? service.diffResult : null
  readonly property var doctorResult: svcOk ? service.doctorResult : null

  contentWidth: fittedContentWidth(Style.space(360), Style.space(420))
  contentHeight: fittedContentHeight(bodyCol.implicitHeight, Style.space(540))

  onOpenChanged: {
    if (!open) {
      viewMode = "main"
      credsAckChecked = false
      if (service) service.cancelUndoPreview()
    }
  }

  Column {
    id: bodyCol
    width: parent ? parent.width : Style.space(332)
    spacing: Style.spacing.md

    Connections {
      target: root.service
      function onUndoPreviewChanged() {
        if (root.open && root.service && root.service.undoPreview) {
          root.viewMode = "undo-confirm"
        }
      }
      function onDiffResultChanged() {
        if (root.open && root.service && root.service.diffResult && root.viewMode === "diff") {
          // View already active; bindings refresh automatically.
        }
      }
    }

    // Header
    RowLayout {
      width: parent.width
      spacing: Style.spacing.sm

      Text {
        text: "bak"
        textFormat: Text.PlainText
        color: Commons.Color.popups.text
        font.family: Style.font.family
        font.pixelSize: Style.font.title
        font.bold: true
        Layout.alignment: Qt.AlignVCenter
      }

      Rectangle {
        visible: root.includeCreds
        Layout.alignment: Qt.AlignVCenter
        radius: Math.max(2, Style.cornerRadius)
        color: Util.alpha(Commons.Color.warning, 0.2)
        border.color: Commons.Color.warning
        border.width: 1
        implicitWidth: hdrCredsText.implicitWidth + Style.space(8)
        implicitHeight: hdrCredsText.implicitHeight + Style.space(4)

        Text {
          id: hdrCredsText
          anchors.centerIn: parent
          text: "CREDS ON"
          textFormat: Text.PlainText
          color: Commons.Color.warning
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          font.bold: true
        }
      }

      Item {
        Layout.fillWidth: true
        Layout.minimumWidth: Style.space(4)
        Layout.preferredHeight: 1
      }

      Text {
        Layout.alignment: Qt.AlignVCenter
        Layout.maximumWidth: Math.max(Style.space(80), Math.round(bodyCol.width * 0.55))
        elide: Text.ElideRight
        text: root.svcOk ? BakModel.statusSummary(root.service) : "no service"
        textFormat: Text.PlainText
        color: root.bakMissing || (root.svcOk && root.service.repoState === "error")
          ? Commons.Color.urgent
          : (root.schedulerStale || root.includeCreds || (root.svcOk && root.service.repoState === "degraded")
            ? Commons.Color.warning
            : Commons.Color.muted)
        font.family: Style.font.family
        font.pixelSize: Style.font.bodySmall
      }
    }

    // Error / notice banners
    Rectangle {
      visible: root.svcOk && root.service.lastError !== ""
      width: parent.width
      radius: Style.cornerRadius
      color: Util.alpha(Commons.Color.urgent, 0.16)
      border.color: Commons.Color.urgent
      border.width: 1
      implicitHeight: errText.implicitHeight + Style.space(10)

      Text {
        id: errText
        anchors.fill: parent
        anchors.margins: Style.space(5)
        text: root.svcOk ? root.service.lastError : ""
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        color: Commons.Color.urgent
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }
    }

    Rectangle {
      visible: root.svcOk && root.service.lastNotice !== ""
      width: parent.width
      radius: Style.cornerRadius
      color: Util.alpha(Commons.Color.accent, 0.14)
      border.color: Commons.Color.accent
      border.width: 1
      implicitHeight: noticeText.implicitHeight + Style.space(10)

      Text {
        id: noticeText
        anchors.fill: parent
        anchors.margins: Style.space(5)
        text: root.svcOk ? root.service.lastNotice : ""
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        color: Commons.Color.popups.text
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }
    }

    PanelSeparator {
      width: parent.width
    }

    // Main View
    Column {
      visible: root.viewMode === "main"
      width: parent.width
      spacing: Style.spacing.md

      Text {
        visible: !root.svcOk
        width: parent.width
        text: "Service unavailable under this bar host. Open under the built-in Omarchy bar to use shared bak polling."
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        color: Commons.Color.muted
        font.family: Style.font.family
        font.pixelSize: Style.font.bodySmall
      }

      Text {
        visible: root.bakMissing
        width: parent.width
        text: "bak CLI was not found on PATH. Install bak via cargo install bak-cli --locked or GitHub Releases (v2.0.0+) and click Refresh."
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        color: Commons.Color.urgent
        font.family: Style.font.family
        font.pixelSize: Style.font.bodySmall
      }

      // Summary rows
      Column {
        visible: root.svcOk && !root.bakMissing
        width: parent.width
        spacing: Style.space(4)

        Row {
          width: parent.width
          Text {
            width: parent.width * 0.42
            text: "Last snapshot"
            textFormat: Text.PlainText
            color: Commons.Color.muted
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
          }
          Text {
            width: parent.width * 0.58
            horizontalAlignment: Text.AlignRight
            elide: Text.ElideMiddle
            text: root.service && root.service.lastSnapshot
              ? BakModel.shortTimestamp(root.service.lastSnapshot.createdAt)
              : "none"
            textFormat: Text.PlainText
            color: Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
          }
        }

        Row {
          width: parent.width
          Text {
            width: parent.width * 0.42
            text: "Scheduler"
            textFormat: Text.PlainText
            color: Commons.Color.muted
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
          }
          Text {
            width: parent.width * 0.58
            horizontalAlignment: Text.AlignRight
            text: !root.service || !root.service.schedulerInstalled
              ? "not installed"
              : (root.schedulerStale ? "stale heartbeat" : (root.service.schedulerBackend || "active"))
            textFormat: Text.PlainText
            color: root.schedulerStale ? Commons.Color.warning : Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
          }
        }

        Row {
          width: parent.width
          Text {
            width: parent.width * 0.42
            text: "Credentials"
            textFormat: Text.PlainText
            color: Commons.Color.muted
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
          }
          Text {
            width: parent.width * 0.58
            horizontalAlignment: Text.AlignRight
            text: root.includeCreds
              ? ("INCLUDED" + (root.service.includeCredentialsEnabledAt ? (" (" + BakModel.shortTimestamp(root.service.includeCredentialsEnabledAt) + ")") : ""))
              : "Excluded (default)"
            textFormat: Text.PlainText
            color: root.includeCreds ? Commons.Color.warning : Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
            font.bold: root.includeCreds
          }
        }
      }

      // Action bar
      Row {
        width: parent.width
        spacing: Style.spacing.sm

        Button {
          text: root.busy ? "Working..." : "Snap Now"
          enabled: root.svcOk && !root.bakMissing && !root.busy
          onClicked: if (root.service) root.service.snapNow()
        }

        Button {
          text: "Undo..."
          enabled: root.svcOk && !root.bakMissing && !root.busy
          onClicked: if (root.service) root.service.requestUndoPreview()
        }

        Button {
          text: "Diff"
          enabled: root.svcOk && !root.bakMissing && !root.busy
          onClicked: {
            root.viewMode = "diff"
            if (root.service) root.service.openDiff()
          }
        }

        Button {
          text: "Doctor"
          enabled: root.svcOk && !root.bakMissing && !root.busy
          onClicked: {
            root.viewMode = "doctor"
            if (root.service) root.service.runDoctor()
          }
        }
      }

      PanelSeparator {
        width: parent.width
      }

      PanelSectionHeader {
        text: "Recent snapshots"
      }

      Text {
        visible: root.recentList.length === 0
        text: "No snapshots recorded yet."
        textFormat: Text.PlainText
        color: Commons.Color.muted
        font.family: Style.font.family
        font.pixelSize: Style.font.bodySmall
      }

      Column {
        width: parent.width
        spacing: Style.space(4)

        Repeater {
          model: Math.min(root.recentList.length, 6)

          Rectangle {
            readonly property var snap: root.recentList[index]
            width: bodyCol.width
            radius: Math.max(2, Style.cornerRadius)
            color: Style.normalFill
            border.color: Style.normalBorderColor
            border.width: 1
            implicitHeight: snapRow.implicitHeight + Style.space(8)

            Row {
              id: snapRow
              anchors.fill: parent
              anchors.margins: Style.space(4)
              spacing: Style.space(6)

              Column {
                width: parent.width - Style.space(76)
                spacing: 1

                Text {
                  width: parent.width
                  elide: Text.ElideRight
                  text: snap.label ? snap.label : snap.id
                  textFormat: Text.PlainText
                  color: Commons.Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.bodySmall
                }

                Text {
                  width: parent.width
                  elide: Text.ElideRight
                  text: BakModel.shortTimestamp(snap.createdAt)
                    + " · " + snap.reason
                    + " · " + snap.fileCount + " files"
                  textFormat: Text.PlainText
                  color: Commons.Color.muted
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                }
              }

              Text {
                width: Style.space(70)
                anchors.verticalCenter: parent.verticalCenter
                horizontalAlignment: Text.AlignRight
                text: snap.containsCredentials ? "CREDS" : BakModel.formatBytes(snap.dedupBytes)
                textFormat: Text.PlainText
                color: snap.containsCredentials ? Commons.Color.warning : Commons.Color.muted
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
                font.bold: snap.containsCredentials
              }
            }
          }
        }
      }

      PanelSeparator {
        width: parent.width
      }

      // Credential policy control opens an explicit confirmation screen — never 1-click toggle.
      Row {
        width: parent.width
        spacing: Style.spacing.sm

        Button {
          text: root.includeCreds ? "Disable Credentials..." : "Enable Credentials..."
          enabled: root.svcOk && !root.bakMissing && !root.busy
          onClicked: {
            root.credsAckChecked = false
            root.viewMode = "creds-confirm"
          }
        }

        Button {
          text: "Refresh"
          enabled: root.svcOk && !root.busy
          onClicked: if (root.service) root.service.refresh()
        }
      }
    }

    // Two-phase Undo Preview + Confirmation View
    Column {
      visible: root.viewMode === "undo-confirm"
      width: parent.width
      spacing: Style.spacing.md

      PanelSectionHeader {
        text: "Confirm Undo (Two-Phase)"
      }

      Text {
        width: parent.width
        wrapMode: Text.Wrap
        text: root.undoPreview
          ? ("Target: " + root.undoPreview.targetSnapshotId + " · expires " + BakModel.shortTimestamp(root.undoPreview.expiresAt))
          : "Loading preview..."
        textFormat: Text.PlainText
        color: Commons.Color.popups.text
        font.family: Style.font.family
        font.pixelSize: Style.font.bodySmall
      }

      Text {
        visible: root.undoPreview && root.undoPreview.skippedCredentialCount > 0
        width: parent.width
        wrapMode: Text.Wrap
        text: root.undoPreview
          ? (root.undoPreview.skippedCredentialCount + " credential-flagged file(s) skipped by policy.")
          : ""
        textFormat: Text.PlainText
        color: Commons.Color.warning
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }

      Column {
        width: parent.width
        spacing: Style.space(3)

        Repeater {
          model: root.undoPreview && Array.isArray(root.undoPreview.files)
            ? Math.min(root.undoPreview.files.length, 10)
            : 0

          Text {
            readonly property var f: root.undoPreview.files[index]
            width: bodyCol.width
            elide: Text.ElideMiddle
            text: f.action + ": " + f.path
            textFormat: Text.PlainText
            color: f.isCredential ? Commons.Color.warning : Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
          }
        }
      }

      Text {
        width: parent.width
        wrapMode: Text.Wrap
        text: "A pre-restore safety snapshot is created before applying changes."
        textFormat: Text.PlainText
        color: Commons.Color.muted
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }

      Row {
        spacing: Style.spacing.sm

        Button {
          text: "Cancel"
          onClicked: {
            if (root.service) root.service.cancelUndoPreview()
            root.viewMode = "main"
          }
        }

        Button {
          text: "Confirm Undo"
          enabled: root.svcOk && !root.busy && root.undoPreview && root.undoPreview.confirmToken !== ""
          onClicked: {
            if (root.service) root.service.confirmUndo()
            root.viewMode = "main"
          }
        }
      }
    }

    // Read-only Redacted Diff View
    Column {
      visible: root.viewMode === "diff"
      width: parent.width
      spacing: Style.spacing.md

      PanelSectionHeader {
        text: "Diff (credentials redacted)"
      }

      Text {
        visible: !root.diffResult
        text: root.busy ? "Loading diff..." : "No diff data."
        textFormat: Text.PlainText
        color: Commons.Color.muted
        font.family: Style.font.family
        font.pixelSize: Style.font.bodySmall
      }

      Column {
        visible: root.diffResult !== null
        width: parent.width
        spacing: Style.space(4)

        Repeater {
          model: root.diffResult && Array.isArray(root.diffResult.files)
            ? Math.min(root.diffResult.files.length, 8)
            : 0

          Rectangle {
            readonly property var df: root.diffResult.files[index]
            width: bodyCol.width
            radius: Math.max(2, Style.cornerRadius)
            color: Style.normalFill
            border.color: df.redacted ? Commons.Color.warning : Style.normalBorderColor
            border.width: 1
            implicitHeight: diffCol.implicitHeight + Style.space(8)

            Column {
              id: diffCol
              anchors.fill: parent
              anchors.margins: Style.space(4)
              spacing: 2

              Text {
                width: parent.width
                elide: Text.ElideMiddle
                text: "[" + df.status + "] " + df.path
                textFormat: Text.PlainText
                color: df.redacted ? Commons.Color.warning : Commons.Color.popups.text
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
                font.bold: df.redacted
              }

              Text {
                visible: df.hunk !== ""
                width: parent.width
                wrapMode: Text.WrapAnywhere
                maximumLineCount: 4
                elide: Text.ElideRight
                text: df.redacted ? "[REDACTED: credential file]" : df.hunk
                textFormat: Text.PlainText
                color: Commons.Color.muted
                font.family: Style.font.family
                font.pixelSize: Math.max(8, Style.font.caption - 1)
              }
            }
          }
        }

        Text {
          visible: root.diffResult && root.diffResult.truncated
          text: "Output truncated for safety bounds."
          textFormat: Text.PlainText
          color: Commons.Color.muted
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }
      }

      Button {
        text: "Back"
        onClicked: root.viewMode = "main"
      }
    }

    // Doctor Summary View
    Column {
      visible: root.viewMode === "doctor"
      width: parent.width
      spacing: Style.spacing.md

      PanelSectionHeader {
        text: "Doctor Summary"
      }

      Text {
        visible: !root.doctorResult
        text: root.busy ? "Running bak doctor..." : "No doctor report."
        textFormat: Text.PlainText
        color: Commons.Color.muted
        font.family: Style.font.family
        font.pixelSize: Style.font.bodySmall
      }

      Column {
        visible: root.doctorResult !== null
        width: parent.width
        spacing: Style.space(4)

        Text {
          width: parent.width
          wrapMode: Text.Wrap
          text: root.doctorResult
            ? ("Overall: " + (root.doctorResult.healthy ? "healthy" : "attention needed")
              + " · Omarchy exclusions: " + (root.doctorResult.accountStoreExcluded ? "active" : "check"))
            : ""
          textFormat: Text.PlainText
          color: Commons.Color.popups.text
          font.family: Style.font.family
          font.pixelSize: Style.font.bodySmall
        }

        Repeater {
          model: root.doctorResult && Array.isArray(root.doctorResult.checks)
            ? Math.min(root.doctorResult.checks.length, 8)
            : 0

          Text {
            readonly property var ck: root.doctorResult.checks[index]
            width: bodyCol.width
            wrapMode: Text.Wrap
            text: "[" + ck.status.toUpperCase() + "] " + ck.id + ": " + ck.message
            textFormat: Text.PlainText
            color: ck.status === "fail"
              ? Commons.Color.urgent
              : (ck.status === "warn" ? Commons.Color.warning : Commons.Color.popups.text)
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
          }
        }
      }

      Button {
        text: "Back"
        onClicked: root.viewMode = "main"
      }
    }

    // Explicit In-Panel Credential Opt-In Confirmation View (never 1-click toggle)
    Column {
      visible: root.viewMode === "creds-confirm"
      width: parent.width
      spacing: Style.spacing.md

      PanelSectionHeader {
        text: root.includeCreds ? "Disable Credential Inclusion" : "Enable Credential Inclusion"
      }

      Rectangle {
        width: parent.width
        radius: Style.cornerRadius
        color: Util.alpha(Commons.Color.warning, 0.14)
        border.color: Commons.Color.warning
        border.width: 1
        implicitHeight: credsWarnText.implicitHeight + Style.space(12)

        Text {
          id: credsWarnText
          anchors.fill: parent
          anchors.margins: Style.space(6)
          wrapMode: Text.Wrap
          textFormat: Text.PlainText
          color: Commons.Color.popups.text
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          text: root.includeCreds
            ? "Disabling returns bak to its safe default: rotating OAuth/login files are excluded from future local snapshots. Existing snapshot history is unchanged."
            : "Enabling lets bak include credential files in local 0700 snapshots. Exports still require explicit double-confirmation and age encryption. This plugin, IPC, and MCP never read or display secret values, and Omarchy's account store stays excluded."
        }
      }

      Button {
        visible: !root.includeCreds
        text: root.credsAckChecked
          ? "[x] I understand the local snapshot & encrypted-export rules"
          : "[ ] I understand the local snapshot & encrypted-export rules"
        onClicked: root.credsAckChecked = !root.credsAckChecked
      }

      Row {
        spacing: Style.spacing.sm

        Button {
          text: "Cancel"
          onClicked: {
            root.credsAckChecked = false
            root.viewMode = "main"
          }
        }

        Button {
          text: root.includeCreds ? "Disable (Safe Default)" : "Confirm Enable"
          enabled: root.svcOk && !root.busy && (root.includeCreds || root.credsAckChecked)
          onClicked: {
            if (root.service) {
              root.service.setIncludeCredentials(!root.includeCreds, root.credsAckChecked || root.includeCreds)
            }
            root.credsAckChecked = false
            root.viewMode = "main"
          }
        }
      }
    }
  }
}
