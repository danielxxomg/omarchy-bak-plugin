import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../BakParsers.js" as BakParsers

Column {
  id: root

  property var service: null
  property var expandedPaths: ({})
  readonly property bool dropdownOpen: compareDropdown.popupOpen
  readonly property color subtleText: Util.alpha(Commons.Color.popups.text, 0.80)

  signal backRequested()
  signal requestRestorePath(string snapId, string path)

  readonly property bool svcOk: root.service !== null
  readonly property bool bakMissing: root.svcOk && root.service.bakMissing === true
  readonly property bool isBusy: root.svcOk && root.service.busy === true
  readonly property bool isDiffLoading: root.svcOk && root.service.activeOperation === "diff"
  readonly property var diff: root.svcOk ? root.service.diffResult : null
  readonly property string diffFrom: root.svcOk ? String(root.service.diffFrom || "") : ""
  readonly property string diffTo: root.svcOk ? String(root.service.diffTo || "") : ""
  readonly property bool diffStatOnly: root.svcOk && root.service.diffStatOnly === true
  readonly property string diffPathFilter: root.svcOk ? String(root.service.diffPathFilter || "") : ""
  readonly property var recentSnapshots: root.svcOk && Array.isArray(root.service.recentSnapshots) ? root.service.recentSnapshots : []
  readonly property var lastSnapshot: root.svcOk ? root.service.lastSnapshot : null
  readonly property var files: root.diff && Array.isArray(root.diff.files) ? root.diff.files : []
  readonly property int totalFileCount: root.diff && Number.isFinite(Number(root.diff.totalFileCount))
    ? Math.max(root.files.length, Math.round(Number(root.diff.totalFileCount)))
    : root.files.length
  readonly property bool filesTruncated: (root.diff && root.diff.filesTruncated === true)
    || root.totalFileCount > root.files.length
  readonly property int hiddenFileCount: Math.max(0, root.totalFileCount - root.files.length)

  readonly property string effectiveFrom: {
    if (root.diffFrom !== "") return root.diffFrom
    if (root.diff && root.diff.from) return String(root.diff.from)
    return ""
  }

  readonly property string effectiveTo: {
    if (root.diffTo !== "") return root.diffTo
    if (root.diff && root.diff.to) return String(root.diff.to)
    return "live"
  }

  readonly property string targetRestoreSnapId: {
    if (root.diffFrom !== "") return root.diffFrom
    if (root.diff && root.diff.from) return String(root.diff.from)
    if (root.lastSnapshot && root.lastSnapshot.id) return String(root.lastSnapshot.id)
    return ""
  }

  readonly property int totalAdded: {
    let sum = 0
    for (let i = 0; i < root.files.length; i++) {
      if (!root.isFileRedacted(root.files[i])) {
        sum += Math.max(0, Number(root.files[i].linesAdded) || 0)
      }
    }
    return sum
  }

  readonly property int totalRemoved: {
    let sum = 0
    for (let i = 0; i < root.files.length; i++) {
      if (!root.isFileRedacted(root.files[i])) {
        sum += Math.max(0, Number(root.files[i].linesRemoved) || 0)
      }
    }
    return sum
  }

  readonly property string prevForCurrentFrom: {
    if (!root.diffFrom || root.recentSnapshots.length < 2) return ""
    for (let i = 0; i < root.recentSnapshots.length - 1; i++) {
      if (String(root.recentSnapshots[i].id || "") === root.diffFrom) {
        return String(root.recentSnapshots[i + 1].id || "")
      }
    }
    return ""
  }

  readonly property var compareOptions: {
    const opts = [{ value: "", label: "Latest → Live" }]
    if (root.recentSnapshots.length >= 2) {
      opts.push({
        value: String(root.recentSnapshots[1].id) + ".." + String(root.recentSnapshots[0].id),
        label: "Previous → Latest"
      })
    }
    for (let i = 0; i < root.recentSnapshots.length; i++) {
      const s = root.recentSnapshots[i]
      if (!s || !s.id) continue
      const label = s.label ? BakParsers.clipText(s.label, 18) : root.shortRef(s.id)
      opts.push({ value: String(s.id), label: label + " → Live" })
    }
    return opts
  }

  readonly property string currentCompareValue: {
    if (root.diffFrom !== "" && root.diffTo !== "" && root.diffTo !== "live") {
      return root.diffFrom + ".." + root.diffTo
    }
    return root.diffFrom
  }

  width: parent ? parent.width : Style.space(412)
  spacing: Style.spacing.md

  Connections {
    target: root.service
    function onDiffResultChanged() {
      root.expandedPaths = ({})
    }
  }

  function shortRef(ref) {
    const s = String(ref || "")
    if (!s || s === "live") return "Live"
    if (s.length <= 16) return s
    return s.slice(0, 8) + "…" + s.slice(-6)
  }

  function isFileRedacted(file) {
    if (!file) return false
    return file.redacted === true
      || String(file.status || "") === "skipped_credential"
      || BakParsers.isCredentialPath(String(file.path || ""))
  }

  function statusTag(status, redacted) {
    if (redacted) return "RED"
    const s = String(status || "").toLowerCase()
    if (s === "added" || s === "a") return "A"
    if (s === "deleted" || s === "removed" || s === "d") return "D"
    if (s === "renamed" || s === "r") return "R"
    if (s === "type_changed") return "T"
    if (s === "modified" || s === "m") return "M"
    if (s === "unchanged") return "="
    return "?"
  }

  function statusColor(status, redacted) {
    if (redacted) return Commons.Color.warning
    const s = String(status || "").toLowerCase()
    if (s === "added" || s === "a") return Commons.Color.accent
    if (s === "deleted" || s === "removed" || s === "d") return Commons.Color.urgent
    if (s === "modified" || s === "m" || s === "renamed" || s === "r" || s === "type_changed") return Commons.Color.warning
    return root.subtleText
  }

  function isExpanded(path) {
    if (root.diff && root.diff.statOnly) return false
    const key = String(path || "")
    if (Object.prototype.hasOwnProperty.call(root.expandedPaths, key)) {
      return root.expandedPaths[key] === true
    }
    return root.files.length <= 6
  }

  function toggleExpanded(path) {
    const key = String(path || "")
    const currently = root.isExpanded(key)
    const next = Object.assign({}, root.expandedPaths)
    next[key] = !currently
    root.expandedPaths = next
  }

  function applyCompareSelection(val) {
    if (!root.svcOk) return
    const v = String(val || "")
    if (v === "") {
      root.service.loadDiff("", "", root.diffStatOnly, root.diffPathFilter)
      return
    }
    const parts = v.split("..")
    if (parts.length === 2) {
      root.service.loadDiff(parts[0], parts[1], root.diffStatOnly, root.diffPathFilter)
    } else {
      root.service.loadDiff(v, "", root.diffStatOnly, root.diffPathFilter)
    }
  }

  // Header bar.
  RowLayout {
    width: parent.width
    spacing: Style.spacing.sm

    Button {
      text: "← Back"
      fontSize: Style.font.caption
      horizontalPadding: Style.spacing.md
      verticalPadding: Style.spacing.xs
      bordered: true
      onClicked: root.backRequested()
    }

    Text {
      text: "Diff"
      textFormat: Text.PlainText
      color: Commons.Color.popups.text
      font.family: Style.font.family
      font.pixelSize: Style.font.title
      font.bold: true
    }

    Text {
      Layout.fillWidth: true
      text: (root.effectiveFrom ? root.shortRef(root.effectiveFrom) : "Latest")
        + " → " + root.shortRef(root.effectiveTo)
      textFormat: Text.PlainText
      color: root.subtleText
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
      elide: Text.ElideRight
    }

    Button {
      text: root.diffStatOnly ? "Stat" : "Patch"
      fontSize: Style.font.caption
      horizontalPadding: Style.spacing.md
      verticalPadding: Style.spacing.xs
      bordered: true
      selected: root.diffStatOnly
      enabled: !root.isDiffLoading && !root.bakMissing
      opacity: enabled ? 1.0 : 0.45
      onClicked: {
        if (root.svcOk) {
          root.service.loadDiff(root.diffFrom, root.diffTo, !root.diffStatOnly, root.diffPathFilter)
        }
      }
    }

    Button {
      iconText: "󰑐"
      iconSpinning: root.isDiffLoading
      horizontalPadding: Style.spacing.sm
      verticalPadding: Style.spacing.xs
      bordered: true
      enabled: !root.isDiffLoading && !root.bakMissing
      opacity: enabled ? 1.0 : 0.45
      onClicked: {
        if (root.svcOk) {
          root.service.loadDiff(root.diffFrom, root.diffTo, root.diffStatOnly, root.diffPathFilter)
        }
      }
    }
  }

  // Compare selector + active path filter chip.
  Flow {
    visible: !root.bakMissing
    width: parent.width
    spacing: Style.spacing.xs

    Dropdown {
      id: compareDropdown
      visible: root.compareOptions.length > 1
      showLabel: false
      options: root.compareOptions
      value: root.currentCompareValue
      width: Math.min(parent.width, Style.space(220))
      rowHeight: Style.space(26)
      onChanged: function(val) { root.applyCompareSelection(val) }
    }

    Button {
      visible: root.diffFrom !== "" && root.diffTo !== "" && root.diffTo !== "live"
      text: root.shortRef(root.diffFrom) + " → Live"
      fontSize: Style.font.caption
      horizontalPadding: Style.spacing.sm
      verticalPadding: Style.spacing.xs
      bordered: true
      enabled: !root.isDiffLoading
      opacity: enabled ? 1.0 : 0.45
      onClicked: if (root.svcOk) root.service.loadDiff(root.diffFrom, "", root.diffStatOnly, root.diffPathFilter)
    }

    Button {
      visible: root.prevForCurrentFrom !== ""
      text: "Prev → " + root.shortRef(root.diffFrom)
      fontSize: Style.font.caption
      horizontalPadding: Style.spacing.sm
      verticalPadding: Style.spacing.xs
      bordered: true
      enabled: !root.isDiffLoading
      opacity: enabled ? 1.0 : 0.45
      onClicked: if (root.svcOk) root.service.loadDiff(root.prevForCurrentFrom, root.diffFrom, root.diffStatOnly, root.diffPathFilter)
    }

    Button {
      visible: root.diffPathFilter !== ""
      text: BakParsers.clipText(root.diffPathFilter, 26) + " ×"
      fontSize: Style.font.caption
      horizontalPadding: Style.spacing.sm
      verticalPadding: Style.spacing.xs
      bordered: true
      selected: true
      onClicked: if (root.svcOk) root.service.loadDiff(root.diffFrom, root.diffTo, root.diffStatOnly, "")
    }
  }

  // Unavailable CLI state.
  Rectangle {
    visible: root.bakMissing
    width: parent.width
    radius: Style.cornerRadius
    color: Util.alpha(Commons.Color.urgent, 0.10)
    implicitHeight: diffMissingText.implicitHeight + Style.spacing.lg * 2

    Text {
      id: diffMissingText
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.margins: Style.spacing.lg
      text: "Diff view is unavailable because bak is not on PATH."
      textFormat: Text.PlainText
      color: Commons.Color.urgent
      font.family: Style.font.family
      font.pixelSize: Style.font.bodySmall
      wrapMode: Text.Wrap
    }
  }

  // Loading skeleton while diff command runs.
  Column {
    visible: !root.bakMissing && root.isDiffLoading
    width: parent.width
    spacing: Style.spacing.sm

    Repeater {
      model: 3
      Rectangle {
        width: parent.width
        implicitHeight: Style.space(62)
        radius: Style.cornerRadius
        color: Util.alpha(Commons.Color.foreground, 0.08)
      }
    }
  }

  // Summary line.
  RowLayout {
    visible: !root.bakMissing && !root.isDiffLoading && root.diff !== null
    width: parent.width
    spacing: Style.spacing.sm

    Text {
      text: String(root.files.length) + " file" + (root.files.length === 1 ? "" : "s")
      textFormat: Text.PlainText
      color: Commons.Color.popups.text
      font.family: Style.font.family
      font.pixelSize: Style.font.bodySmall
      font.bold: true
    }

    Text {
      text: "+" + String(root.totalAdded)
      textFormat: Text.PlainText
      color: Commons.Color.accent
      font.family: Style.font.family
      font.pixelSize: Style.font.bodySmall
    }

    Text {
      text: "-" + String(root.totalRemoved)
      textFormat: Text.PlainText
      color: Commons.Color.urgent
      font.family: Style.font.family
      font.pixelSize: Style.font.bodySmall
    }

    Item {
      Layout.fillWidth: true
      Layout.preferredHeight: 1
    }

    Rectangle {
      visible: root.diff !== null && root.diff.truncated === true
      radius: Math.max(2, Style.cornerRadius)
      color: Util.alpha(Commons.Color.warning, 0.14)
      implicitWidth: truncText.implicitWidth + Style.spacing.sm * 2
      implicitHeight: truncText.implicitHeight + Style.spacing.xxs * 2

      Text {
        id: truncText
        anchors.centerIn: parent
        text: root.filesTruncated && root.hiddenFileCount > 0
          ? ("+" + root.hiddenFileCount + " more file" + (root.hiddenFileCount === 1 ? "" : "s"))
          : "Truncated"
        textFormat: Text.PlainText
        color: Commons.Color.warning
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }
    }
  }

  // Empty / not-loaded state.
  Rectangle {
    visible: !root.bakMissing && !root.isDiffLoading && (root.diff === null || root.files.length === 0)
    width: parent.width
    radius: Style.cornerRadius
    color: Util.alpha(Commons.Color.foreground, 0.05)
    implicitHeight: diffEmptyCol.implicitHeight + Style.spacing.xl * 2

    Column {
      id: diffEmptyCol
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: Style.spacing.xl
      spacing: Style.spacing.md

      Text {
        width: parent.width
        text: root.diff === null ? "No diff loaded yet" : "No changes detected"
        textFormat: Text.PlainText
        color: Commons.Color.popups.text
        font.family: Style.font.family
        font.pixelSize: Style.font.subtitle
        font.bold: true
        wrapMode: Text.Wrap
      }

      Text {
        width: parent.width
        text: root.diff === null
          ? "Load the latest diff to inspect changed agent configuration files."
          : ((root.effectiveFrom ? root.shortRef(root.effectiveFrom) : "Latest") + " matches " + root.shortRef(root.effectiveTo) + ".")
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
          visible: root.diff === null
          text: "Load latest diff"
          bordered: true
          selected: true
          onClicked: if (root.svcOk) root.service.loadDiff("", "", root.diffStatOnly, root.diffPathFilter)
        }

        Button {
          visible: root.diff !== null && root.diffPathFilter !== ""
          text: "Clear path filter"
          bordered: true
          onClicked: if (root.svcOk) root.service.loadDiff(root.diffFrom, root.diffTo, root.diffStatOnly, "")
        }
      }
    }
  }

  // All diff files (no hard cap; parent Flickable scrolls).
  Column {
    visible: !root.bakMissing && !root.isDiffLoading && root.files.length > 0
    width: parent.width
    spacing: 0

    Repeater {
      model: root.files

      Column {
        id: fileBlock
        readonly property bool redacted: root.isFileRedacted(modelData)
        readonly property bool expanded: root.isExpanded(modelData.path)
        readonly property bool canExpand: !root.diffStatOnly && (fileBlock.redacted || modelData.binary === true || Boolean(modelData.hunk))
        readonly property var hunkLines: fileBlock.redacted || modelData.binary === true || !modelData.hunk
          ? []
          : BakParsers.parseHunkLines(String(modelData.hunk))

        width: parent.width
        spacing: 0

        PanelSeparator {
          visible: index > 0
          width: parent.width
          strength: 0.10
        }

        // File summary header row.
        Rectangle {
          width: parent.width
          color: fileHeaderHover.hovered
            ? Style.hoverFillFor(Commons.Color.foreground, Commons.Color.accent)
            : "transparent"
          implicitHeight: fileHdrCol.implicitHeight + Style.spacing.sm * 2

          Behavior on color { ColorAnimation { duration: Style.duration(80) } }

          HoverHandler {
            id: fileHeaderHover
          }

          Column {
            id: fileHdrCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: Style.spacing.xs
            anchors.rightMargin: Style.spacing.xs
            spacing: Style.spacing.xs

            RowLayout {
              width: parent.width
              spacing: Style.spacing.xs

              // Toggle area (chevron + status + path).
              Item {
                Layout.fillWidth: true
                implicitHeight: toggleRow.implicitHeight

                RowLayout {
                  id: toggleRow
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                  spacing: Style.spacing.xs

                  Text {
                    visible: fileBlock.canExpand
                    text: fileBlock.expanded ? "▾" : "▸"
                    textFormat: Text.PlainText
                    color: root.subtleText
                    font.family: Style.font.family
                    font.pixelSize: Style.font.caption
                  }

                  Rectangle {
                    radius: Math.max(2, Style.cornerRadius)
                    color: Util.alpha(root.statusColor(modelData.status, fileBlock.redacted), 0.14)
                    implicitWidth: stText.implicitWidth + Style.spacing.sm * 2
                    implicitHeight: stText.implicitHeight + Style.spacing.xxs * 2

                    Text {
                      id: stText
                      anchors.centerIn: parent
                      text: root.statusTag(modelData.status, fileBlock.redacted)
                      textFormat: Text.PlainText
                      color: root.statusColor(modelData.status, fileBlock.redacted)
                      font.family: Style.font.family
                      font.pixelSize: Style.font.caption
                      font.bold: true
                    }
                  }

                  Text {
                    Layout.fillWidth: true
                    text: String(modelData.path || "")
                    textFormat: Text.PlainText
                    color: Commons.Color.popups.text
                    font.family: Style.font.family
                    font.pixelSize: Style.font.bodySmall
                    elide: Text.ElideLeft
                  }
                }

                MouseArea {
                  visible: fileBlock.canExpand
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.toggleExpanded(modelData.path)
                }
              }

              Text {
                visible: !fileBlock.redacted && Number(modelData.linesAdded) > 0
                text: "+" + String(modelData.linesAdded)
                textFormat: Text.PlainText
                color: Commons.Color.accent
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
              }

              Text {
                visible: !fileBlock.redacted && Number(modelData.linesRemoved) > 0
                text: "-" + String(modelData.linesRemoved)
                textFormat: Text.PlainText
                color: Commons.Color.urgent
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
              }
            }

            // Secondary metadata & safe inline restore action.
            Flow {
              width: parent.width
              spacing: Style.spacing.xs

              Rectangle {
                visible: Boolean(modelData.agent)
                radius: Math.max(2, Style.cornerRadius)
                color: Util.alpha(Commons.Color.foreground, 0.08)
                implicitWidth: agentBadgeText.implicitWidth + Style.spacing.sm * 2
                implicitHeight: agentBadgeText.implicitHeight + Style.spacing.xxs * 2

                Text {
                  id: agentBadgeText
                  anchors.centerIn: parent
                  text: String(modelData.agent || "")
                  textFormat: Text.PlainText
                  color: root.subtleText
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                }
              }

              Rectangle {
                visible: modelData.binary === true
                radius: Math.max(2, Style.cornerRadius)
                color: Util.alpha(Commons.Color.foreground, 0.08)
                implicitWidth: binBadgeText.implicitWidth + Style.spacing.sm * 2
                implicitHeight: binBadgeText.implicitHeight + Style.spacing.xxs * 2

                Text {
                  id: binBadgeText
                  anchors.centerIn: parent
                  text: "binary"
                  textFormat: Text.PlainText
                  color: root.subtleText
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                }
              }

              Rectangle {
                visible: fileBlock.redacted
                radius: Math.max(2, Style.cornerRadius)
                color: Util.alpha(Commons.Color.warning, 0.14)
                implicitWidth: redBadgeText.implicitWidth + Style.spacing.sm * 2
                implicitHeight: redBadgeText.implicitHeight + Style.spacing.xxs * 2

                Text {
                  id: redBadgeText
                  anchors.centerIn: parent
                  text: "REDACTED"
                  textFormat: Text.PlainText
                  color: Commons.Color.warning
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                  font.bold: true
                }
              }

              Button {
                visible: root.targetRestoreSnapId !== "" && !fileBlock.redacted
                text: "Restore file"
                fontSize: Style.font.caption
                horizontalPadding: Style.spacing.sm
                verticalPadding: Style.spacing.xxs
                bordered: true
                enabled: !root.isBusy
                opacity: enabled ? 1.0 : 0.45
                onClicked: root.requestRestorePath(root.targetRestoreSnapId, String(modelData.path || ""))
              }
            }
          }
        }

        // Expanded hunk preview (only when patch mode is active).
        Column {
          visible: !root.diffStatOnly && fileBlock.expanded
          width: parent.width
          spacing: 0
          bottomPadding: Style.spacing.sm

          Text {
            width: parent.width
            topPadding: Style.spacing.xxs
            bottomPadding: Style.spacing.xs
            leftPadding: Style.spacing.xs
            rightPadding: Style.spacing.xs
            text: String(modelData.path || "")
            textFormat: Text.PlainText
            color: root.subtleText
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
            wrapMode: Text.WrapAnywhere
          }

          Rectangle {
            visible: fileBlock.redacted
            width: parent.width
            radius: Math.max(2, Style.cornerRadius)
            color: Util.alpha(Commons.Color.warning, 0.12)
            implicitHeight: redHunkText.implicitHeight + Style.spacing.sm * 2

            Text {
              id: redHunkText
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              anchors.margins: Style.spacing.md
              text: BakParsers.REDACTED_PLACEHOLDER
              textFormat: Text.PlainText
              color: Commons.Color.warning
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
              wrapMode: Text.Wrap
            }
          }

          Rectangle {
            visible: !fileBlock.redacted && modelData.binary === true
            width: parent.width
            radius: Math.max(2, Style.cornerRadius)
            color: Util.alpha(Commons.Color.foreground, 0.05)
            implicitHeight: binHunkText.implicitHeight + Style.spacing.sm * 2

            Text {
              id: binHunkText
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              anchors.margins: Style.spacing.md
              text: "Binary file — hunk preview unavailable."
              textFormat: Text.PlainText
              color: root.subtleText
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
              wrapMode: Text.Wrap
            }
          }

          Rectangle {
            visible: !fileBlock.redacted && modelData.binary !== true && fileBlock.hunkLines.length === 0
            width: parent.width
            radius: Math.max(2, Style.cornerRadius)
            color: Util.alpha(Commons.Color.foreground, 0.05)
            implicitHeight: noHunkText.implicitHeight + Style.spacing.sm * 2

            Text {
              id: noHunkText
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              anchors.margins: Style.spacing.md
              text: "No textual hunk available."
              textFormat: Text.PlainText
              color: root.subtleText
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
              wrapMode: Text.Wrap
            }
          }

          Rectangle {
            visible: !fileBlock.redacted && modelData.binary !== true && fileBlock.hunkLines.length > 0
            width: parent.width
            radius: Math.max(2, Style.cornerRadius)
            color: Util.alpha(Commons.Color.background, 0.45)
            clip: true
            implicitHeight: hunkCol.implicitHeight + Style.spacing.xs * 2

            Column {
              id: hunkCol
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.top: parent.top
              anchors.topMargin: Style.spacing.xs
              spacing: 0

              Repeater {
                model: fileBlock.hunkLines

                Rectangle {
                  readonly property string lineKind: String(modelData.kind || "ctx")
                  width: parent.width
                  color: lineKind === "add"
                    ? Util.alpha(Commons.Color.accent, 0.12)
                    : (lineKind === "del"
                      ? Util.alpha(Commons.Color.urgent, 0.12)
                      : (lineKind === "redacted"
                        ? Util.alpha(Commons.Color.warning, 0.12)
                        : (lineKind === "meta"
                          ? Util.alpha(Commons.Color.foreground, 0.05)
                          : "transparent")))
                  implicitHeight: hunkLineText.implicitHeight + Style.space(2)

                  Text {
                    id: hunkLineText
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: Style.spacing.sm
                    anchors.rightMargin: Style.spacing.sm
                    text: lineKind === "redacted" ? BakParsers.REDACTED_PLACEHOLDER : String(modelData.text || "")
                    textFormat: Text.PlainText
                    color: lineKind === "add"
                      ? Commons.Color.accent
                      : (lineKind === "del"
                        ? Commons.Color.urgent
                        : (lineKind === "redacted"
                          ? Commons.Color.warning
                          : (lineKind === "meta"
                            ? root.subtleText
                            : Commons.Color.foreground)))
                    font.family: Style.font.family
                    font.pixelSize: Style.font.caption
                    wrapMode: Text.WrapAnywhere
                  }
                }
              }
            }
          }
        }
      }
    }
    Text {
      visible: root.filesTruncated && root.hiddenFileCount > 0
      width: parent.width
      topPadding: Style.spacing.sm
      leftPadding: Style.spacing.xs
      rightPadding: Style.spacing.xs
      text: "+" + root.hiddenFileCount + " more file" + (root.hiddenFileCount === 1 ? "" : "s")
        + " not shown (showing first " + root.files.length + " of " + root.totalFileCount + ")."
      textFormat: Text.PlainText
      color: root.subtleText
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
      wrapMode: Text.Wrap
    }
  }
}
