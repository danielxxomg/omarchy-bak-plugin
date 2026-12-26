import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../BakModel.js" as BakModel

Column {
  id: root

  property var service: null
  signal openConfig()

  width: parent ? parent.width : Style.space(400)
  spacing: Style.spacing.md

  readonly property var doctor: root.service ? root.service.doctorResult : null
  readonly property bool bakMissing: Boolean(root.service && root.service.bakMissing)
  readonly property bool isChecking: Boolean(root.service && root.service.activeOperation === "doctor")
  readonly property bool showSkeleton: root.isChecking && !root.doctor
  readonly property var checks: (root.doctor && Array.isArray(root.doctor.checks)) ? root.doctor.checks : []
  readonly property var exclusions: (root.doctor && root.doctor.omarchyExclusions) ? root.doctor.omarchyExclusions : null
  readonly property var exclusionRules: (root.exclusions && Array.isArray(root.exclusions.rules)) ? root.exclusions.rules : []
  readonly property var brokenSymlinks: (root.doctor && Array.isArray(root.doctor.brokenSymlinks)) ? root.doctor.brokenSymlinks : []

  readonly property bool credsEnabled: root.doctor
    ? Boolean(root.doctor.includeCredentials)
    : Boolean(root.service && root.service.includeCredentials)
  readonly property string credsEnabledAt: (root.doctor && root.doctor.includeCredentialsEnabledAt)
    ? String(root.doctor.includeCredentialsEnabledAt)
    : (root.service && root.service.includeCredentialsEnabledAt ? String(root.service.includeCredentialsEnabledAt) : "")

  readonly property var counts: {
    let pass = 0
    let warn = 0
    let fail = 0
    let skip = 0
    for (let i = 0; i < root.checks.length; i++) {
      const s = String(root.checks[i] && root.checks[i].status ? root.checks[i].status : "").toLowerCase()
      if (s === "pass") pass++
      else if (s === "warn") warn++
      else if (s === "fail") fail++
      else skip++
    }
    return { pass: pass, warn: warn, fail: fail, skip: skip }
  }

  readonly property string summaryTone: {
    if (!root.doctor) return "muted"
    if (root.doctor.healthy) return "accent"
    return root.counts.fail > 0 ? "urgent" : "warning"
  }

  readonly property color summaryColor: root.toneColor(root.summaryTone)
  readonly property color subtleText: Util.alpha(Commons.Color.popups.text, 0.78)
  readonly property string summaryLabel: {
    if (!root.doctor) return "Not checked yet"
    return root.doctor.healthy ? "Healthy" : "Needs attention"
  }

  property bool rulesExpanded: false
  property bool rulesExpandTouched: false

  readonly property bool effectiveRulesExpanded: root.rulesExpandTouched
    ? root.rulesExpanded
    : (root.exclusionRules.length > 0 && root.exclusionRules.length <= 4)

  function toneColor(tone) {
    if (tone === "accent" || tone === "pass") return Commons.Color.accent
    if (tone === "warning" || tone === "warn") return Commons.Color.warning
    if (tone === "urgent" || tone === "fail") return Commons.Color.urgent
    return root.subtleText
  }

  function statusPillLabel(status) {
    const s = String(status || "").toLowerCase()
    if (s === "pass") return "PASS"
    if (s === "warn") return "WARN"
    if (s === "fail") return "FAIL"
    return "SKIP"
  }

  function formatCheckTitle(checkId) {
    const raw = String(checkId || "").trim()
    if (!raw) return "Check"
    const cleaned = raw.replace(/[-_]+/g, " ")
    return cleaned.charAt(0).toUpperCase() + cleaned.slice(1)
  }

  function formatTimestamp(ts) {
    if (!ts) return ""
    return BakModel.shortTimestamp(String(ts))
  }

  // Top summary strip — semantic tone comes from doctor.healthy, never exit code.
  Rectangle {
    width: parent.width
    radius: Style.cornerRadius
    color: Util.alpha(root.summaryColor, 0.12)
    border.width: Style.normalBorderWidth
    border.color: Util.alpha(root.summaryColor, 0.28)
    implicitHeight: summaryRow.implicitHeight + Style.spacing.md * 2

    Behavior on color {
      ColorAnimation {
        duration: Style.duration(160)
        easing.type: Easing.Bezier
        easing.bezierCurve: Style.easeOut
      }
    }

    RowLayout {
      id: summaryRow
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: Style.spacing.lg
      anchors.rightMargin: Style.spacing.lg
      spacing: Style.spacing.md

      Column {
        Layout.fillWidth: true
        spacing: Style.spacing.xxs

        Row {
          spacing: Style.spacing.sm

          Rectangle {
            width: Style.space(8)
            height: Style.space(8)
            radius: width / 2
            color: root.summaryColor
            anchors.verticalCenter: parent.verticalCenter
          }

          Text {
            textFormat: Text.PlainText
            text: root.summaryLabel
            color: Commons.Color.foreground
            font.family: Style.font.family
            font.pixelSize: Style.font.subtitle
            font.bold: true
            anchors.verticalCenter: parent.verticalCenter
          }
        }

        Text {
          textFormat: Text.PlainText
          width: parent.width
          wrapMode: Text.Wrap
          color: root.subtleText
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          text: root.doctor
            ? (root.counts.pass + " pass · " + root.counts.warn + " warn · "
               + root.counts.fail + " fail · " + root.counts.skip + " skip")
            : (root.bakMissing
               ? "bak CLI is not available on PATH."
               : "Checks permissions, symlinks, exclusions, and scheduler health.")
        }
      }

      Button {
        text: root.isChecking ? "Checking..." : "Run check"
        iconText: "󰑐"
        bordered: true
        iconSpinning: root.isChecking
        enabled: Boolean(root.service && !root.service.busy && !root.bakMissing)
        opacity: enabled ? 1.0 : 0.5
        onClicked: if (root.service) root.service.loadDoctor()
      }
    }
  }

  // bakMissing unavailable note.
  Rectangle {
    visible: root.bakMissing
    width: parent.width
    radius: Style.cornerRadius
    color: Util.alpha(Commons.Color.urgent, 0.10)
    implicitHeight: missingText.implicitHeight + Style.spacing.md * 2

    Text {
      id: missingText
      textFormat: Text.PlainText
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: Style.spacing.lg
      anchors.rightMargin: Style.spacing.lg
      wrapMode: Text.Wrap
      color: Commons.Color.foreground
      font.family: Style.font.family
      font.pixelSize: Style.font.bodySmall
      text: "Diagnostics unavailable: install bak-cli and make sure `bak` is on PATH."
    }
  }

  // Loading skeleton while doctor runs without prior results.
  Column {
    visible: root.showSkeleton
    width: parent.width
    spacing: Style.spacing.sm

    Repeater {
      model: 4
      Rectangle {
        required property int index
        width: parent.width
        height: Style.space(40)
        radius: Style.cornerRadius
        color: Util.alpha(Commons.Color.foreground, 0.06)

        Row {
          anchors.fill: parent
          anchors.leftMargin: Style.spacing.md
          anchors.rightMargin: Style.spacing.md
          spacing: Style.spacing.md

          Rectangle {
            width: Style.space(42)
            height: Style.space(18)
            radius: Style.cornerRadius
            color: Util.alpha(Commons.Color.foreground, 0.10)
            anchors.verticalCenter: parent.verticalCenter
          }

          Column {
            width: parent.width - Style.space(54)
            spacing: Style.spacing.xs
            anchors.verticalCenter: parent.verticalCenter

            Rectangle {
              width: parent.width * (index % 2 === 0 ? 0.42 : 0.56)
              height: Style.space(10)
              radius: Style.space(3)
              color: Util.alpha(Commons.Color.foreground, 0.10)
            }

            Rectangle {
              width: parent.width * (index % 2 === 0 ? 0.85 : 0.72)
              height: Style.space(8)
              radius: Style.space(3)
              color: Util.alpha(Commons.Color.foreground, 0.07)
            }
          }
        }
      }
    }
  }

  // Quiet scheduler note (bak 2.0.0 behavior).
  Rectangle {
    visible: Boolean(root.service && root.service.schedulerQuietNote)
    width: parent.width
    radius: Style.cornerRadius
    color: Util.alpha(Commons.Color.muted, 0.14)
    implicitHeight: quietText.implicitHeight + Style.spacing.md * 2

    Text {
      id: quietText
      textFormat: Text.PlainText
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: Style.spacing.lg
      anchors.rightMargin: Style.spacing.lg
      wrapMode: Text.Wrap
      color: Commons.Color.foreground
      font.family: Style.font.family
      font.pixelSize: Style.font.bodySmall
      text: "Quiet system note: bak 2.0.0 only updates scheduler.last_run_at when a scheduled run creates a snapshot. A clean system with no changes can appear stale even while the timer runs normally."
    }
  }

  // Legacy v1 store detected read-only.
  Rectangle {
    visible: Boolean(root.doctor && root.doctor.v1DetectedReadOnly)
    width: parent.width
    radius: Style.cornerRadius
    color: Util.alpha(Commons.Color.accent, 0.10)
    implicitHeight: v1Row.implicitHeight + Style.spacing.md * 2

    RowLayout {
      id: v1Row
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: Style.spacing.lg
      anchors.rightMargin: Style.spacing.lg
      spacing: Style.spacing.md

      Rectangle {
        radius: Style.cornerRadius
        color: Util.alpha(Commons.Color.accent, 0.18)
        implicitWidth: v1Pill.implicitWidth + Style.spacing.md * 2
        implicitHeight: v1Pill.implicitHeight + Style.spacing.xs * 2
        Layout.alignment: Qt.AlignTop

        Text {
          id: v1Pill
          textFormat: Text.PlainText
          anchors.centerIn: parent
          text: "V1 READ-ONLY"
          color: Commons.Color.accent
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          font.bold: true
        }
      }

      Text {
        textFormat: Text.PlainText
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        color: Commons.Color.foreground
        font.family: Style.font.family
        font.pixelSize: Style.font.bodySmall
        text: "Legacy v1 backup store detected in read-only mode. bak v2 leaves it untouched."
      }
    }
  }

  // Empty prompt before first check.
  Text {
    visible: !root.doctor && !root.showSkeleton && !root.bakMissing
    width: parent.width
    textFormat: Text.PlainText
    wrapMode: Text.Wrap
    color: root.subtleText
    font.family: Style.font.family
    font.pixelSize: Style.font.bodySmall
    text: "Run check to inspect store permissions, symlinks, Omarchy exclusions, and scheduler status."
  }

  // All checks (no hard cap of 8).
  Column {
    visible: Boolean(root.doctor && !root.showSkeleton)
    width: parent.width
    spacing: Style.spacing.sm

    PanelSectionHeader {
      text: "Checks (" + root.checks.length + ")"
      foreground: Commons.Color.popups.text
      width: parent.width
    }

    Text {
      visible: root.checks.length === 0
      width: parent.width
      textFormat: Text.PlainText
      wrapMode: Text.Wrap
      color: root.subtleText
      font.family: Style.font.family
      font.pixelSize: Style.font.bodySmall
      text: "No diagnostic checks returned."
    }

    Column {
      visible: root.checks.length > 0
      width: parent.width
      spacing: 0

      Repeater {
        model: root.checks

        Item {
          id: checkItem
          required property var modelData
          required property int index

          readonly property string rawStatus: String(modelData && modelData.status ? modelData.status : "skip").toLowerCase()
          readonly property color pillColor: root.toneColor(rawStatus)
          readonly property string checkId: String(modelData && modelData.id ? modelData.id : "")
          readonly property string checkMessage: String(modelData && modelData.message ? modelData.message : "")
          readonly property string checkHint: String(modelData && modelData.hint ? modelData.hint : "")

          width: parent.width
          implicitHeight: checkContent.implicitHeight + (index > 0 ? 1 : 0)

          PanelSeparator {
            visible: checkItem.index > 0
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
          }

          RowLayout {
            id: checkContent
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.topMargin: (checkItem.index > 0 ? 1 : 0) + Style.spacing.md
            spacing: Style.spacing.md

            Rectangle {
              Layout.preferredWidth: Style.space(46)
              Layout.alignment: Qt.AlignTop
              Layout.topMargin: Style.spacing.hairline
              implicitHeight: statusText.implicitHeight + Style.spacing.xs * 2
              radius: Style.cornerRadius
              color: Util.alpha(checkItem.pillColor, 0.16)

              Text {
                id: statusText
                textFormat: Text.PlainText
                anchors.centerIn: parent
                text: root.statusPillLabel(checkItem.rawStatus)
                color: checkItem.pillColor
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
                font.bold: true
              }
            }

            Column {
              Layout.fillWidth: true
              Layout.bottomMargin: Style.spacing.md
              spacing: Style.spacing.xxs

              Text {
                textFormat: Text.PlainText
                width: parent.width
                wrapMode: Text.Wrap
                color: Commons.Color.foreground
                font.family: Style.font.family
                font.pixelSize: Style.font.body
                font.bold: true
                text: root.formatCheckTitle(checkItem.checkId)
              }

              Text {
                visible: checkItem.checkMessage !== ""
                textFormat: Text.PlainText
                width: parent.width
                wrapMode: Text.Wrap
                color: Commons.Color.foreground
                font.family: Style.font.family
                font.pixelSize: Style.font.bodySmall
                opacity: 0.88
                text: checkItem.checkMessage
              }

              Text {
                visible: checkItem.checkHint !== ""
                textFormat: Text.PlainText
                width: parent.width
                wrapMode: Text.Wrap
                color: root.subtleText
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
                text: checkItem.checkHint
              }
            }
          }
        }
      }
    }
  }

  // Omarchy exclusions section.
  PanelSeparator {
    visible: Boolean(root.exclusions && !root.showSkeleton)
  }

  Column {
    visible: Boolean(root.exclusions && !root.showSkeleton)
    width: parent.width
    spacing: Style.spacing.sm

    PanelSectionHeader {
      text: "Omarchy exclusions"
      width: parent.width
    }

    Flow {
      width: parent.width
      spacing: Style.spacing.sm

      Rectangle {
        radius: Style.cornerRadius
        color: Util.alpha(root.exclusions && root.exclusions.detected ? Commons.Color.accent : Commons.Color.muted, 0.14)
        implicitWidth: detectedLabel.implicitWidth + Style.spacing.md * 2
        implicitHeight: detectedLabel.implicitHeight + Style.spacing.xs * 2

        Text {
          id: detectedLabel
          textFormat: Text.PlainText
          anchors.centerIn: parent
          color: root.exclusions && root.exclusions.detected ? Commons.Color.accent : root.subtleText
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          font.bold: true
          text: root.exclusions && root.exclusions.detected ? "Detected" : "Not detected"
        }
      }

      Rectangle {
        radius: Style.cornerRadius
        color: Util.alpha(root.exclusions && root.exclusions.accountStoreExcluded ? Commons.Color.accent : Commons.Color.muted, 0.12)
        implicitWidth: acctLabel.implicitWidth + Style.spacing.md * 2
        implicitHeight: acctLabel.implicitHeight + Style.spacing.xs * 2

        Text {
          id: acctLabel
          textFormat: Text.PlainText
          anchors.centerIn: parent
          color: Commons.Color.foreground
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          text: "Account store excluded: " + (root.exclusions && root.exclusions.accountStoreExcluded ? "Yes" : "No")
        }
      }

      Rectangle {
        radius: Style.cornerRadius
        color: Util.alpha(Commons.Color.foreground, 0.08)
        implicitWidth: skippedLabel.implicitWidth + Style.spacing.md * 2
        implicitHeight: skippedLabel.implicitHeight + Style.spacing.xs * 2

        Text {
          id: skippedLabel
          textFormat: Text.PlainText
          anchors.centerIn: parent
          color: Commons.Color.foreground
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          text: "Skipped symlinks: " + (root.exclusions ? Number(root.exclusions.skippedSymlinkCount || 0) : 0)
        }
      }
    }

    Button {
      visible: root.exclusionRules.length > 0
      text: (root.effectiveRulesExpanded ? "▾ Hide " : "▸ Show ")
        + root.exclusionRules.length
        + (root.exclusionRules.length === 1 ? " rule" : " rules")
      fontSize: Style.font.caption
      horizontalPadding: Style.spacing.sm
      verticalPadding: Style.spacing.xs
      onClicked: {
        root.rulesExpanded = !root.effectiveRulesExpanded
        root.rulesExpandTouched = true
      }
    }

    Flow {
      visible: root.exclusionRules.length > 0 && root.effectiveRulesExpanded
      width: parent.width
      spacing: Style.spacing.xs

      Repeater {
        model: root.exclusionRules

        Rectangle {
          required property var modelData
          radius: Style.cornerRadius
          color: Util.alpha(Commons.Color.foreground, 0.07)
          width: Math.min(parent.width, ruleText.implicitWidth + Style.spacing.md * 2)
          implicitHeight: ruleText.implicitHeight + Style.spacing.xs * 2

          Text {
            id: ruleText
            textFormat: Text.PlainText
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: Style.spacing.md
            anchors.rightMargin: Style.spacing.md
            wrapMode: Text.WrapAnywhere
            color: Commons.Color.foreground
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
            text: String(modelData || "")
          }
        }
      }
    }
  }

  // Broken symlinks section (only when non-empty).
  PanelSeparator {
    visible: root.brokenSymlinks.length > 0 && !root.showSkeleton
  }

  Column {
    visible: root.brokenSymlinks.length > 0 && !root.showSkeleton
    width: parent.width
    spacing: Style.spacing.sm

    PanelSectionHeader {
      text: "Broken symlinks (" + root.brokenSymlinks.length + ")"
      foreground: Commons.Color.warning
      width: parent.width
    }

    Rectangle {
      width: parent.width
      radius: Style.cornerRadius
      color: Util.alpha(Commons.Color.warning, 0.10)
      implicitHeight: brokenList.implicitHeight + Style.spacing.sm * 2

      Column {
        id: brokenList
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Style.spacing.sm
        spacing: Style.spacing.sm

        Repeater {
          model: root.brokenSymlinks

          Column {
            id: symlinkEntry
            required property var modelData
            required property int index

            width: parent.width
            spacing: Style.spacing.xxs

            PanelSeparator {
              visible: symlinkEntry.index > 0
              foreground: Commons.Color.warning
              strength: 0.20
            }

            RowLayout {
              width: parent.width
              spacing: Style.spacing.sm

              Text {
                textFormat: Text.PlainText
                Layout.fillWidth: true
                wrapMode: Text.WrapAnywhere
                color: Commons.Color.foreground
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
                font.bold: true
                text: String(symlinkEntry.modelData && symlinkEntry.modelData.path ? symlinkEntry.modelData.path : "")
              }

              Rectangle {
                visible: Boolean(symlinkEntry.modelData && symlinkEntry.modelData.agent)
                Layout.alignment: Qt.AlignTop
                radius: Style.cornerRadius
                color: Util.alpha(Commons.Color.warning, 0.20)
                implicitWidth: agentTag.implicitWidth + Style.spacing.sm * 2
                implicitHeight: agentTag.implicitHeight + Style.spacing.hairline * 2

                Text {
                  id: agentTag
                  textFormat: Text.PlainText
                  anchors.centerIn: parent
                  color: Commons.Color.warning
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                  text: String(symlinkEntry.modelData && symlinkEntry.modelData.agent ? symlinkEntry.modelData.agent : "")
                }
              }
            }

            Text {
              visible: Boolean(symlinkEntry.modelData && symlinkEntry.modelData.reason)
              textFormat: Text.PlainText
              width: parent.width
              wrapMode: Text.Wrap
              color: root.subtleText
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
              text: String(symlinkEntry.modelData && symlinkEntry.modelData.reason ? symlinkEntry.modelData.reason : "")
            }
          }
        }
      }
    }
  }

  // Security summary line.
  PanelSeparator {}

  RowLayout {
    width: parent.width
    spacing: Style.spacing.md

    Column {
      Layout.fillWidth: true
      spacing: Style.spacing.xxs

      Row {
        spacing: Style.spacing.sm

        Text {
          textFormat: Text.PlainText
          color: Commons.Color.foreground
          font.family: Style.font.family
          font.pixelSize: Style.font.bodySmall
          text: "Include credentials"
          anchors.verticalCenter: parent.verticalCenter
        }

        Rectangle {
          radius: Style.cornerRadius
          color: Util.alpha(root.credsEnabled ? Commons.Color.warning : Commons.Color.accent, 0.16)
          implicitWidth: credsPill.implicitWidth + Style.spacing.md * 2
          implicitHeight: credsPill.implicitHeight + Style.spacing.hairline * 2
          anchors.verticalCenter: parent.verticalCenter

          Text {
            id: credsPill
            textFormat: Text.PlainText
            anchors.centerIn: parent
            color: root.credsEnabled ? Commons.Color.warning : Commons.Color.accent
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
            font.bold: true
            text: root.credsEnabled ? "ON" : "OFF"
          }
        }
      }

      Text {
        textFormat: Text.PlainText
        width: parent.width
        wrapMode: Text.Wrap
        color: root.subtleText
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
        text: root.credsEnabled
          ? (root.credsEnabledAt !== ""
             ? "Enabled at " + root.formatTimestamp(root.credsEnabledAt)
             : "Tier-1 credential files are included in backups.")
          : "Recommended: credential files are excluded from backups."
      }
    }

    Button {
      text: "Open Config"
      bordered: true
      onClicked: root.openConfig()
    }
  }
}
