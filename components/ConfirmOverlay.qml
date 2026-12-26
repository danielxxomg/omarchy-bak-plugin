import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../BakParsers.js" as BakParsers
import "../BakPresenters.js" as BakPresenters

Column {
  id: root

  // "" | "restore" | "undo" | "creds" | "schedule-install" | "schedule-remove"
  property string mode: ""
  property var service: null
  property string scheduleInterval: "30m"

  signal cancelRequested()
  signal confirmed(string mode)
  signal rerunPreviewRequested()

  property bool credsAckChecked: false
  property double nowMs: Date.now()

  readonly property bool isRestoreOrUndo: root.mode === "restore" || root.mode === "undo"
  readonly property bool isSchedule: root.mode === "schedule-install" || root.mode === "schedule-remove"
  readonly property bool svcOk: root.service !== null
  readonly property bool busy: root.svcOk && root.service.busy === true
  readonly property var pending: root.svcOk ? root.service.pendingAction : null
  readonly property string confirmToken: root.pending && root.pending.confirmToken ? String(root.pending.confirmToken) : ""
  readonly property bool tokenFormatValid: root.confirmToken !== "" && BakParsers.validConfirmToken(root.confirmToken)
  readonly property double expiresMs: root.pending && root.pending.expiresAt ? Date.parse(String(root.pending.expiresAt)) : NaN
  readonly property int remainingSec: Number.isFinite(root.expiresMs)
    ? Math.floor((root.expiresMs - root.nowMs) / 1000)
    : -1
  readonly property bool tokenExpired: Number.isFinite(root.expiresMs) && root.remainingSec <= 0
  readonly property var fileList: root.pending && Array.isArray(root.pending.files) ? root.pending.files : []
  readonly property int totalFileCount: root.pending && Number.isFinite(Number(root.pending.totalFileCount))
    ? Math.max(root.fileList.length, Math.round(Number(root.pending.totalFileCount)))
    : root.fileList.length
  readonly property bool filesTruncated: (root.pending && root.pending.filesTruncated === true)
    || root.totalFileCount > root.fileList.length
  readonly property var warningList: {
    const raw = root.pending && Array.isArray(root.pending.warnings) ? root.pending.warnings : []
    const out = []
    for (let i = 0; i < raw.length; i++) {
      const msg = String(raw[i] || "")
      if (!msg || /^dry-run only: pass --confirm-token/i.test(msg)) continue
      out.push(msg)
    }
    return out
  }
  readonly property int skippedCreds: root.pending ? Math.max(0, Number(root.pending.skippedCredentialCount || 0)) : 0
  readonly property bool anyCredentialFile: {
    for (let i = 0; i < root.fileList.length; i++) {
      if (root.fileList[i] && root.fileList[i].isCredential === true) return true
    }
    return false
  }
  readonly property string lastErrorCode: root.svcOk ? String(root.service.lastErrorCode || "") : ""
  readonly property string lastErrorHint: root.svcOk ? String(root.service.lastErrorHint || "") : ""
  readonly property var previewContext: root.svcOk ? root.service.lastPreviewContext : null
  readonly property var previewState: BakPresenters.confirmPreviewState(
    root.mode,
    root.pending,
    root.lastErrorCode,
    root.previewContext,
    root.tokenExpired
  )
  readonly property bool needsRerunPreview: root.previewState.needsRerunPreview === true
  readonly property bool canRerunPreview: root.previewState.canRerunPreview === true
  readonly property string scheduleBackendRaw: {
    if (root.svcOk && root.service.scheduleData && root.service.scheduleData.backend) {
      return String(root.service.scheduleData.backend)
    }
    if (root.svcOk && root.service.schedulerBackend) {
      return String(root.service.schedulerBackend)
    }
    return ""
  }
  readonly property string scheduleBackendLabel: BakPresenters.scheduleBackendLabel(root.scheduleBackendRaw)
  readonly property bool canConfirm: {
    if (!root.svcOk || root.busy) return false
    if (root.isRestoreOrUndo) return root.pending !== null && root.tokenFormatValid && !root.tokenExpired
    if (root.mode === "creds") return root.credsAckChecked
    if (root.isSchedule) return root.service.bakMissing !== true
    return false
  }

  readonly property string headingText: {
    if (root.mode === "restore") return "Confirm Restore"
    if (root.mode === "undo") return "Confirm Undo"
    if (root.mode === "creds") return "Enable Credential Backups"
    if (root.mode === "schedule-install") return "Install Scheduled Backups"
    if (root.mode === "schedule-remove") return "Remove Scheduled Backups"
    return "Confirm Action"
  }

  readonly property string expiryLabel: {
    if (!root.tokenFormatValid) return "Invalid token"
    if (!Number.isFinite(root.expiresMs)) return "Token ready"
    if (root.tokenExpired) return "Expired"
    var mins = Math.floor(root.remainingSec / 60)
    var secs = root.remainingSec % 60
    return mins > 0 ? ("Expires in " + mins + "m " + secs + "s") : ("Expires in " + secs + "s")
  }

  readonly property string confirmLabel: {
    if (root.busy) return "Working..."
    if (root.mode === "restore") return "Confirm Restore"
    if (root.mode === "undo") return "Confirm Undo"
    if (root.mode === "creds") return "Enable Credentials"
    if (root.mode === "schedule-install") return "Install Timer"
    if (root.mode === "schedule-remove") return "Remove Timer"
    return "Confirm"
  }

  onModeChanged: {
    root.credsAckChecked = false
    root.nowMs = Date.now()
  }
  onVisibleChanged: {
    if (!root.visible) root.credsAckChecked = false
    else root.nowMs = Date.now()
  }

  width: parent ? parent.width : Style.space(380)
  spacing: Style.spacing.md

  Timer {
    interval: 1000
    repeat: true
    running: root.visible && root.isRestoreOrUndo && root.pending !== null
    onTriggered: root.nowMs = Date.now()
  }

  // Heading row
  RowLayout {
    width: parent.width
    spacing: Style.spacing.sm

    Text {
      Layout.alignment: Qt.AlignVCenter
      text: root.mode === "creds" ? "\udb80\udf0b"
        : (root.isSchedule ? "\udb80\udd50" : "\udb82\udd9b")
      textFormat: Text.PlainText
      color: root.mode === "creds" || root.anyCredentialFile || root.tokenExpired
        ? Commons.Color.warning
        : Commons.Color.accent
      font.family: Style.font.family
      font.pixelSize: Style.font.icon
    }

    Text {
      Layout.fillWidth: true
      Layout.alignment: Qt.AlignVCenter
      text: root.headingText
      textFormat: Text.PlainText
      elide: Text.ElideRight
      color: Commons.Color.popups.text
      font.family: Style.font.family
      font.pixelSize: Style.font.title
      font.bold: true
    }

    // Token validity pill for restore/undo
    Rectangle {
      visible: root.isRestoreOrUndo && root.pending !== null
      Layout.alignment: Qt.AlignVCenter
      radius: Math.max(2, Style.cornerRadius)
      color: Util.alpha(
        root.tokenFormatValid && !root.tokenExpired ? Commons.Color.accent : Commons.Color.urgent,
        0.16
      )
      implicitWidth: expiryText.implicitWidth + Style.space(10)
      implicitHeight: expiryText.implicitHeight + Style.space(4)

      Text {
        id: expiryText
        anchors.centerIn: parent
        text: root.expiryLabel
        textFormat: Text.PlainText
        color: root.tokenFormatValid && !root.tokenExpired ? Commons.Color.accent : Commons.Color.urgent
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
        font.bold: true
      }
    }
  }

  // Restore / Undo body
  Column {
    visible: root.isRestoreOrUndo
    width: parent.width
    spacing: Style.spacing.sm

    Rectangle {
      width: parent.width
      radius: Style.cornerRadius
      color: Util.alpha(Commons.Color.popups.text, 0.05)
      implicitHeight: targetCol.implicitHeight + Style.spacing.md * 2

      Column {
        id: targetCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: Style.spacing.lg
        anchors.rightMargin: Style.spacing.lg
        spacing: Style.space(2)

        Text {
          width: parent.width
          text: root.busy && root.pending === null
            ? "Refreshing dry-run preview..."
            : root.previewState.targetText
          textFormat: Text.PlainText
          wrapMode: root.pending === null ? Text.Wrap : Text.NoWrap
          elide: root.pending === null ? Text.ElideNone : Text.ElideMiddle
          color: Commons.Color.popups.text
          font.family: Style.font.family
          font.pixelSize: Style.font.bodySmall
        }

        Button {
          visible: root.needsRerunPreview && !root.busy
          text: "Re-run preview"
          bordered: true
          fontSize: Style.font.caption
          horizontalPadding: Style.spacing.md
          verticalPadding: Style.spacing.xs
          accent: Commons.Color.warning
          foreground: Commons.Color.warning
          onClicked: root.rerunPreviewRequested()
        }

        Text {
          width: parent.width
          text: "A pre-restore safety snapshot is created automatically before applying changes."
          textFormat: Text.PlainText
          wrapMode: Text.Wrap
          color: Util.alpha(Commons.Color.popups.text, 0.78)
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }
      }
    }

    // Credential warning banner when applicable
    Rectangle {
      visible: root.skippedCreds > 0 || root.anyCredentialFile
      width: parent.width
      radius: Style.cornerRadius
      color: Util.alpha(Commons.Color.warning, 0.12)
      border.color: Util.alpha(Commons.Color.warning, 0.30)
      border.width: 1
      implicitHeight: credNoteText.implicitHeight + Style.spacing.md * 2

      Text {
        id: credNoteText
        anchors.fill: parent
        anchors.margins: Style.spacing.md
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
        color: Commons.Color.warning
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
        text: {
          var lines = []
          if (root.anyCredentialFile) lines.push("One or more planned file actions touch credential-flagged files.")
          if (root.skippedCreds > 0) lines.push(root.skippedCreds + " credential-flagged file(s) will be skipped by policy.")
          return lines.join(" ")
        }
      }
    }

    // Warnings list (all warnings)
    Column {
      visible: root.warningList.length > 0
      width: parent.width
      spacing: Style.space(3)

      Repeater {
        model: root.warningList.length

        Rectangle {
          width: root.width
          radius: Style.cornerRadius
          color: Util.alpha(Commons.Color.warning, 0.09)
          implicitHeight: warnLine.implicitHeight + Style.spacing.sm * 2

          Text {
            id: warnLine
            anchors.fill: parent
            anchors.margins: Style.spacing.sm
            text: String(root.warningList[index] || "")
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            color: Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
          }
        }
      }
    }

    // File actions header
    RowLayout {
      visible: root.pending !== null
      width: parent.width

      Text {
        text: "Planned file actions (" + root.fileList.length + ")"
        textFormat: Text.PlainText
        color: Util.alpha(Commons.Color.popups.text, 0.78)
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }
    }

    // Scrollable file list — shows ALL returned files with no hard cap
    Rectangle {
      visible: root.pending !== null && root.fileList.length > 0
      width: parent.width
      radius: Style.cornerRadius
      color: Util.alpha(Commons.Color.popups.text, 0.03)
      border.color: Util.alpha(Commons.Color.popups.text, 0.10)
      border.width: 1
      implicitHeight: Math.min(filesCol.implicitHeight + Style.spacing.sm * 2, Style.space(180))

      Flickable {
        id: filesFlick
        anchors.fill: parent
        anchors.margins: Style.spacing.sm
        clip: true
        contentWidth: width
        contentHeight: filesCol.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick

        Column {
          id: filesCol
          width: filesFlick.width
          spacing: Style.space(3)

          Repeater {
            model: root.fileList.length

            Rectangle {
              id: fileItem
              readonly property var entry: root.fileList[index] || ({})
              readonly property bool isCred: entry.isCredential === true
              readonly property string actionName: String(entry.action || "restore")
              width: filesCol.width
              radius: Math.max(2, Style.cornerRadius - 1)
              color: fileItem.isCred
                ? Util.alpha(Commons.Color.warning, 0.10)
                : Util.alpha(Commons.Color.popups.text, 0.03)
              implicitHeight: fileRow.implicitHeight + Style.space(6)

              RowLayout {
                id: fileRow
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: Style.space(6)
                anchors.rightMargin: Style.space(6)
                spacing: Style.space(6)

                Rectangle {
                  Layout.alignment: Qt.AlignVCenter
                  radius: Math.max(2, Style.cornerRadius - 1)
                  color: Util.alpha(
                    fileItem.isCred ? Commons.Color.warning
                      : (fileItem.actionName === "delete" || fileItem.actionName === "remove"
                        ? Commons.Color.urgent
                        : Commons.Color.accent),
                    0.16
                  )
                  implicitWidth: actionLbl.implicitWidth + Style.space(8)
                  implicitHeight: actionLbl.implicitHeight + Style.space(2)

                  Text {
                    id: actionLbl
                    anchors.centerIn: parent
                    text: fileItem.actionName
                    textFormat: Text.PlainText
                    color: fileItem.isCred ? Commons.Color.warning
                      : (fileItem.actionName === "delete" || fileItem.actionName === "remove"
                        ? Commons.Color.urgent
                        : Commons.Color.accent)
                    font.family: Style.font.family
                    font.pixelSize: Math.max(8, Style.font.caption - 1)
                    font.bold: true
                  }
                }

                Text {
                  Layout.fillWidth: true
                  Layout.alignment: Qt.AlignVCenter
                  text: String(fileItem.entry.path || "")
                  textFormat: Text.PlainText
                  elide: Text.ElideMiddle
                  color: fileItem.isCred ? Commons.Color.warning : Commons.Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                }

                Rectangle {
                  visible: fileItem.isCred
                  Layout.alignment: Qt.AlignVCenter
                  radius: Math.max(2, Style.cornerRadius - 1)
                  color: Util.alpha(Commons.Color.warning, 0.22)
                  implicitWidth: credTag.implicitWidth + Style.space(6)
                  implicitHeight: credTag.implicitHeight + Style.space(2)

                  Text {
                    id: credTag
                    anchors.centerIn: parent
                    text: "CRED"
                    textFormat: Text.PlainText
                    color: Commons.Color.warning
                    font.family: Style.font.family
                    font.pixelSize: Math.max(8, Style.font.caption - 1)
                    font.bold: true
                  }
                }
              }
            }
          }
        }
      }
    }

    Text {
      visible: root.pending !== null && root.filesTruncated
      width: parent.width
      text: root.totalFileCount > root.fileList.length
        ? ("+" + (root.totalFileCount - root.fileList.length) + " more file(s) not shown")
        : "Additional file(s) truncated for safety bounds."
      textFormat: Text.PlainText
      color: Util.alpha(Commons.Color.popups.text, 0.76)
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
    }

    Text {
      visible: root.pending !== null && root.fileList.length === 0
      width: parent.width
      text: "No file changes in this preview."
      textFormat: Text.PlainText
      color: Util.alpha(Commons.Color.popups.text, 0.78)
      font.family: Style.font.family
      font.pixelSize: Style.font.bodySmall
    }
  }

  // Credentials opt-in body
  Column {
    visible: root.mode === "creds"
    width: parent.width
    spacing: Style.spacing.md

    Rectangle {
      width: parent.width
      radius: Style.cornerRadius
      color: Util.alpha(Commons.Color.warning, 0.12)
      border.color: Util.alpha(Commons.Color.warning, 0.32)
      border.width: 1
      implicitHeight: credsWarnBody.implicitHeight + Style.spacing.lg * 2

      Text {
        id: credsWarnBody
        anchors.fill: parent
        anchors.margins: Style.spacing.lg
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
        color: Commons.Color.popups.text
        font.family: Style.font.family
        font.pixelSize: Style.font.bodySmall
        text: "Enabling include_credentials allows bak to store Tier-1 agent credential and OAuth files in local 0700 snapshots. Export bundles still require explicit double-confirmation and age encryption. This plugin, IPC, and MCP never read or display secret values, and Omarchy's account store stays excluded."
      }
    }

    // Custom accessible checkbox (no raw [x] button)
    BorderSurface {
      id: ackRow
      width: parent.width
      radius: Style.cornerRadius
      color: root.credsAckChecked
        ? Util.alpha(Commons.Color.warning, 0.10)
        : (ackMouse.containsMouse || ackRow.activeFocus
          ? Style.hoverFillFor(Commons.Color.popups.text, Commons.Color.warning)
          : Style.normalFillFor(Commons.Color.popups.text, Commons.Color.warning))
      borderSpec: Border.controlSpec(
        ackRow.activeFocus ? "focus" : (root.credsAckChecked || ackMouse.containsMouse ? "hover-cursor" : "normal"),
        Commons.Color.popups.text,
        Commons.Color.warning
      )
      implicitHeight: ackInner.implicitHeight + Style.spacing.md * 2
      activeFocusOnTab: true
      Accessible.role: Accessible.CheckBox
      Accessible.checked: root.credsAckChecked
      Accessible.name: ackLabel.text
      Accessible.onPressAction: {
        ackRow.forceActiveFocus()
        root.credsAckChecked = !root.credsAckChecked
      }
      Keys.onSpacePressed: root.credsAckChecked = !root.credsAckChecked
      Keys.onReturnPressed: root.credsAckChecked = !root.credsAckChecked
      Keys.onEnterPressed: root.credsAckChecked = !root.credsAckChecked

      RowLayout {
        id: ackInner
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: Style.spacing.lg
        anchors.rightMargin: Style.spacing.lg
        spacing: Style.spacing.md

        Rectangle {
          Layout.alignment: Qt.AlignVCenter
          Layout.preferredWidth: Style.space(16)
          Layout.preferredHeight: Style.space(16)
          radius: Math.max(2, Math.min(Style.cornerRadius, Style.space(4)))
          color: root.credsAckChecked ? Commons.Color.warning : "transparent"
          border.color: root.credsAckChecked ? Commons.Color.warning : Commons.Color.muted
          border.width: Math.max(1, Style.space(1.5))

          Behavior on color { ColorAnimation { duration: Style.duration(120) } }

          Text {
            anchors.centerIn: parent
            visible: root.credsAckChecked
            text: "\udb80\udd2c"
            textFormat: Text.PlainText
            color: Commons.Color.popups.background
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
            font.bold: true
          }
        }

        Text {
          id: ackLabel
          Layout.fillWidth: true
          Layout.alignment: Qt.AlignVCenter
          wrapMode: Text.Wrap
          textFormat: Text.PlainText
          text: "I understand Tier-1 credential files will be stored in local snapshots and exports still require age encryption."
          color: Commons.Color.popups.text
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }
      }

      MouseArea {
        id: ackMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
          ackRow.forceActiveFocus()
          root.credsAckChecked = !root.credsAckChecked
        }
      }
    }
  }

  // Schedule install / remove body
  Rectangle {
    visible: root.isSchedule
    width: parent.width
    radius: Style.cornerRadius
    color: Util.alpha(
      root.mode === "schedule-remove" ? Commons.Color.warning : Commons.Color.accent,
      0.10
    )
    border.color: Util.alpha(
      root.mode === "schedule-remove" ? Commons.Color.warning : Commons.Color.accent,
      0.28
    )
    border.width: 1
    implicitHeight: schedText.implicitHeight + Style.spacing.lg * 2

    Text {
      id: schedText
      anchors.fill: parent
      anchors.margins: Style.spacing.lg
      wrapMode: Text.Wrap
      textFormat: Text.PlainText
      color: Commons.Color.popups.text
      font.family: Style.font.family
      font.pixelSize: Style.font.bodySmall
      text: root.mode === "schedule-install"
        ? ("This runs bak schedule install to create or update the "
            + root.scheduleBackendLabel + " running every "
            + root.scheduleInterval + ". No system-wide configuration is modified.")
        : ("This runs bak schedule remove to disable and delete the "
            + root.scheduleBackendLabel + ". Existing snapshots are kept.")
    }
  }

  // Inline error feedback keeps user informed if confirmation fails
  Rectangle {
    visible: root.svcOk && String(root.service.lastError || "") !== ""
    width: parent.width
    radius: Style.cornerRadius
    color: Util.alpha(Commons.Color.urgent, 0.12)
    border.color: Util.alpha(Commons.Color.urgent, 0.30)
    border.width: 1
    implicitHeight: inlineErrCol.implicitHeight + Style.spacing.sm * 2

    Column {
      id: inlineErrCol
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: Style.spacing.sm
      anchors.rightMargin: Style.spacing.sm
      spacing: Style.space(2)

      Text {
        width: parent.width
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
        color: Commons.Color.urgent
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
        text: root.svcOk ? String(root.service.lastError || "") : ""
      }

      Text {
        visible: root.lastErrorHint !== ""
        width: parent.width
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
        color: Commons.Color.muted
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
        text: root.lastErrorHint
      }
    }
  }

  // Action buttons
  RowLayout {
    width: parent.width
    spacing: Style.spacing.sm

    Item {
      Layout.fillWidth: true
      Layout.preferredHeight: 1
    }

    Button {
      text: "Cancel"
      bordered: true
      fontSize: Style.font.bodySmall
      foreground: Commons.Color.popups.text
      onClicked: root.cancelRequested()
    }

    Button {
      text: root.confirmLabel
      bordered: true
      enabled: root.canConfirm
      opacity: enabled ? 1.0 : 0.45
      fontSize: Style.font.bodySmall
      background: root.canConfirm
        ? Util.alpha(
            root.mode === "creds" || root.mode === "schedule-remove" || root.anyCredentialFile
              ? Commons.Color.warning
              : Commons.Color.accent,
            0.18
          )
        : "transparent"
      foreground: root.mode === "creds" || root.mode === "schedule-remove" || root.anyCredentialFile
        ? Commons.Color.warning
        : Commons.Color.popups.text
      accent: root.mode === "creds" || root.mode === "schedule-remove" || root.anyCredentialFile
        ? Commons.Color.warning
        : Commons.Color.accent
      onClicked: root.confirmed(root.mode)

      Behavior on opacity { NumberAnimation { duration: Style.duration(120) } }
    }
  }
}
