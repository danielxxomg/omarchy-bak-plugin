import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../BakParsers.js" as BakParsers
import "../components"

Column {
  id: root

  property var service: null
  property int cursorIndex: -1

  signal openDiff(string fromRef, string toRef, string pathFilter)
  signal requestRestore(string snapId, var paths)
  signal snapWithLabel(string label)

  readonly property bool svcOk: root.service !== null
  readonly property bool bakMissing: root.svcOk && root.service.bakMissing === true
  readonly property bool isBusy: root.svcOk && root.service.busy === true
  readonly property bool listLoading: root.svcOk && root.service.activeOperation === "list"
  readonly property bool listLoadingMore: root.svcOk && root.service.listLoadingMore === true
  readonly property var recentSnapshots: root.svcOk && Array.isArray(root.service.recentSnapshots) ? root.service.recentSnapshots : []
  readonly property var trackedAgents: root.svcOk && Array.isArray(root.service.trackedAgents) ? root.service.trackedAgents : []
  readonly property string listNextCursor: root.svcOk ? String(root.service.listNextCursor || "") : ""
  readonly property string listAgentFilter: root.svcOk ? String(root.service.listAgentFilter || "") : ""
  readonly property color subtleText: Util.alpha(Commons.Color.popups.text, 0.80)

  readonly property var filterAgents: {
    const seen = Object.create(null)
    const out = [""]
    seen[""] = true
    for (let i = 0; i < root.trackedAgents.length; i++) {
      const a = String(root.trackedAgents[i] || "").trim()
      if (a && !seen[a]) {
        seen[a] = true
        out.push(a)
      }
    }
    for (let j = 0; j < root.recentSnapshots.length; j++) {
      const snap = root.recentSnapshots[j]
      if (!snap || !Array.isArray(snap.agents)) continue
      for (let k = 0; k < snap.agents.length; k++) {
        const sa = String(snap.agents[k] || "").trim()
        if (sa && !seen[sa]) {
          seen[sa] = true
          out.push(sa)
        }
      }
    }
    if (root.listAgentFilter && !seen[root.listAgentFilter]) {
      out.push(root.listAgentFilter)
    }
    return out
  }

  readonly property bool showSkeleton: !root.bakMissing && root.listLoading && !root.listLoadingMore && root.recentSnapshots.length === 0
  readonly property bool showEmpty: !root.bakMissing && !root.showSkeleton && root.recentSnapshots.length === 0

  width: parent ? parent.width : Style.space(412)
  spacing: Style.spacing.md

  function activateCursor() {
    if (root.bakMissing) return
    if (root.cursorIndex >= 0 && root.cursorIndex < root.recentSnapshots.length) {
      const snap = root.recentSnapshots[root.cursorIndex]
      if (snap && snap.id) root.openDiff(String(snap.id), "", "")
    }
  }

  function submitLabelSnap() {
    if (root.isBusy || root.bakMissing) return
    const cleaned = BakParsers.sanitizeLabel(historyLabelField.text)
    root.snapWithLabel(cleaned)
    historyLabelField.text = ""
    historyLabelField.focus = false
  }

  // Unavailable CLI notice.
  Rectangle {
    visible: root.bakMissing
    width: parent.width
    radius: Style.cornerRadius
    color: Util.alpha(Commons.Color.urgent, 0.10)
    implicitHeight: histMissingText.implicitHeight + Style.spacing.lg * 2

    Text {
      id: histMissingText
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.margins: Style.spacing.lg
      text: "Snapshot history is unavailable because bak is not on PATH."
      textFormat: Text.PlainText
      color: Commons.Color.urgent
      font.family: Style.font.family
      font.pixelSize: Style.font.bodySmall
      wrapMode: Text.Wrap
    }
  }

  // Inline quick snap with label.
  RowLayout {
    visible: !root.bakMissing
    width: parent.width
    spacing: Style.spacing.sm

    TextField {
      id: historyLabelField
      Layout.fillWidth: true
      placeholderText: "Optional snapshot label..."
      maximumLength: 128
      enabled: !root.isBusy
      onAccepted: root.submitLabelSnap()
      Keys.onEscapePressed: function(event) {
        focus = false
        event.accepted = true
      }
    }

    Button {
      text: root.isBusy && root.svcOk && root.service.activeOperation === "snap"
        ? "Saving..."
        : (historyLabelField.text.trim().length > 0 ? "Save labeled" : "Save")
      bordered: true
      selected: true
      enabled: !root.isBusy
      opacity: enabled ? 1.0 : 0.45
      onClicked: root.submitLabelSnap()
    }
  }

  // Wrapping agent filter chips.
  Flow {
    visible: !root.bakMissing && root.filterAgents.length > 1
    width: parent.width
    spacing: Style.spacing.xs

    Repeater {
      model: root.filterAgents

      Button {
        readonly property string agentId: String(modelData || "")
        text: agentId === "" ? "All" : agentId
        fontSize: Style.font.caption
        horizontalPadding: Style.spacing.md
        verticalPadding: Style.spacing.xs
        bordered: true
        selected: root.listAgentFilter === agentId
        enabled: !root.listLoading
        opacity: enabled ? 1.0 : 0.55
        onClicked: {
          if (root.svcOk) root.service.refreshHistory(agentId, false)
        }
      }
    }
  }

  // Loading skeleton.
  Column {
    visible: root.showSkeleton
    width: parent.width
    spacing: Style.spacing.sm

    Repeater {
      model: 4
      Rectangle {
        width: parent.width
        implicitHeight: Style.space(58)
        radius: Style.cornerRadius
        color: Util.alpha(Commons.Color.foreground, 0.08)
      }
    }
  }

  // Empty or filter-empty state.
  Rectangle {
    visible: root.showEmpty
    width: parent.width
    radius: Style.cornerRadius
    color: Util.alpha(Commons.Color.foreground, 0.05)
    implicitHeight: emptyCol.implicitHeight + Style.spacing.xl * 2

    Column {
      id: emptyCol
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: Style.spacing.xl
      spacing: Style.spacing.md

      Text {
        width: parent.width
        text: root.listAgentFilter !== ""
          ? ("No snapshots for " + root.listAgentFilter)
          : "No snapshots yet"
        textFormat: Text.PlainText
        color: Commons.Color.popups.text
        font.family: Style.font.family
        font.pixelSize: Style.font.subtitle
        font.bold: true
        wrapMode: Text.Wrap
      }

      Text {
        width: parent.width
        text: root.listAgentFilter !== ""
          ? "Try clearing the agent filter or taking a new snapshot."
          : "Take your first snapshot to inspect history, diffs, and safe restores here."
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
          visible: root.listAgentFilter !== ""
          text: "Clear filter"
          bordered: true
          selected: true
          onClicked: if (root.svcOk) root.service.refreshHistory("", false)
        }

        Button {
          visible: root.listAgentFilter === ""
          text: "Create first snapshot"
          bordered: true
          selected: true
          enabled: !root.isBusy
          opacity: enabled ? 1.0 : 0.45
          onClicked: root.snapWithLabel("")
        }
      }
    }
  }

  // Full snapshot list (no hard cap).
  Column {
    visible: !root.bakMissing && root.recentSnapshots.length > 0
    width: parent.width
    spacing: 0

    Repeater {
      model: root.recentSnapshots

      Column {
        width: parent.width
        spacing: 0

        PanelSeparator {
          visible: index > 0
          width: parent.width
          strength: 0.08
        }

        SnapshotRow {
          width: parent.width
          snapshot: modelData
          cursorActive: root.cursorIndex === index
          showActions: true
          actionsEnabled: !root.isBusy
          alwaysShowShortId: true
          clickOpensDiff: false
          onDiffRequested: function(snapId) { root.openDiff(snapId, "", "") }
          onRestoreRequested: function(snapId) { root.requestRestore(snapId, []) }
        }
      }
    }
  }

  // Pagination & count footer.
  Column {
    visible: !root.bakMissing && root.recentSnapshots.length > 0
    width: parent.width
    spacing: Style.spacing.sm

    Button {
      visible: root.listNextCursor !== ""
      width: parent.width
      text: root.listLoadingMore ? "Loading..." : "Load more"
      bordered: true
      enabled: !root.listLoadingMore && !root.isBusy
      opacity: enabled ? 1.0 : 0.45
      onClicked: {
        if (root.svcOk) root.service.refreshHistory(root.listAgentFilter, true)
      }
    }

    Text {
      width: parent.width
      horizontalAlignment: Text.AlignHCenter
      text: String(root.recentSnapshots.length)
        + (root.listNextCursor !== "" ? "+ snapshots loaded" : (" snapshot" + (root.recentSnapshots.length === 1 ? "" : "s")))
        + (root.listAgentFilter !== "" ? (" · filter: " + root.listAgentFilter) : "")
      textFormat: Text.PlainText
      color: root.subtleText
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
      elide: Text.ElideRight
    }
  }
}
