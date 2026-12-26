import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "BakModel.js" as BakModel

BarWidget {
  id: root
  moduleName: "io.github.danielxxomg.bak"

  readonly property var bakService: bar && bar.shell && typeof bar.shell.serviceFor === "function"
    ? bar.shell.serviceFor(root.moduleName)
    : null
  readonly property bool serviceAvailable: bakService !== null
  readonly property bool includeCredentials: bakService ? bakService.includeCredentials === true : false
  readonly property bool schedulerStale: bakService ? bakService.schedulerStale === true : false
  readonly property bool bakMissing: bakService ? bakService.bakMissing === true : false
  readonly property string bakState: bakService ? String(bakService.repoState || "loading") : "unavailable"
  readonly property int driftedCount: bakService ? Number(bakService.driftedCount || 0) : 0
  readonly property bool isWarningState: includeCredentials || schedulerStale || bakMissing || bakState === "error" || bakState === "degraded"
  readonly property bool opened: popupLoader.item ? popupLoader.item.open === true : false

  readonly property string tooltipSummary: {
    if (!serviceAvailable) return "bak: service unavailable"
    var parts = ["bak: " + BakModel.statusSummary(bakService)]
    if (bakService.busy === true) parts.push("working...")
    else if (bakService.lastError) parts.push(String(bakService.lastError))
    else if (bakService.lastNotice) parts.push(String(bakService.lastNotice))
    if (schedulerStale) parts.push("scheduler heartbeat stale")
    if (includeCredentials) parts.push("CREDS ON (local snapshots include credentials)")
    parts.push("Left-click: panel · Right-click: snap now · Middle-click: refresh")
    return parts.join(" · ")
  }

  function ensurePopupLoaded() {
    if (!root.bar || popupLoader.status !== Loader.Null) return
    popupLoader.setSource(Qt.resolvedUrl("BakPopup.qml"), {
      anchorItem: root,
      bar: root.bar,
      owner: root,
      service: root.bakService
    })
  }

  function open() {
    root.ensurePopupLoaded()
    if (!popupLoader.item) return
    popupLoader.item.open = true
    if (root.bakService) root.bakService.refresh()
  }

  function close() {
    if (popupLoader.item) popupLoader.item.open = false
  }

  function toggle() {
    if (root.opened) root.close()
    else root.open()
  }

  function activate(mouseButton) {
    if (mouseButton === Qt.RightButton) {
      if (root.bakService) root.bakService.snapNow()
      return
    }
    if (mouseButton === Qt.MiddleButton) {
      if (root.bakService) root.bakService.refresh()
      return
    }
    root.toggle()
  }

  function syncSettingsToService() {
    if (!root.bakService) return
    var pollSeconds = Number(root.setting("pollIntervalSeconds", 60))
    if (Number.isFinite(pollSeconds) && pollSeconds >= 15 && pollSeconds <= 3600) {
      root.bakService.pollIntervalMs = Math.round(pollSeconds * 1000)
    }
    var limit = Number(root.setting("recentLimit", 10))
    if (Number.isFinite(limit) && limit >= 1 && limit <= 50) {
      root.bakService.recentLimit = Math.round(limit)
    }
  }

  onBakServiceChanged: {
    syncSettingsToService()
    if (popupLoader.item) popupLoader.item.service = root.bakService
  }
  onSettingsChanged: syncSettingsToService()
  Component.onCompleted: {
    syncSettingsToService()
    ensurePopupLoaded()
  }

  implicitWidth: row.implicitWidth
  implicitHeight: barSize

  Item {
    id: contentBox
    anchors.fill: parent

    Row {
      id: row
      anchors.centerIn: parent
      spacing: Style.space(4)
      visible: !root.vertical

      WidgetButton {
        id: statusButton
        bar: root.bar
        text: BakModel.barLabel(
          !root.serviceAvailable || root.bakMissing,
          root.bakState,
          root.driftedCount,
          root.schedulerStale,
          false
        )
        active: root.bakMissing || root.bakState === "error" || root.bakState === "degraded" || root.schedulerStale
        activeColor: root.bakMissing || root.bakState === "error"
          ? Commons.Color.urgent
          : Commons.Color.warning
        tooltipText: root.tooltipSummary
        onPressed: function(mouseButton) { root.activate(mouseButton) }
      }

      Rectangle {
        id: credsPill
        visible: root.includeCredentials
        anchors.verticalCenter: parent.verticalCenter
        radius: Math.max(2, Style.cornerRadius)
        color: Util.alpha(Commons.Color.warning, 0.22)
        border.color: Commons.Color.warning
        border.width: 1
        implicitWidth: credsLabel.implicitWidth + Style.space(8)
        implicitHeight: Math.max(Style.space(16), credsLabel.implicitHeight + Style.space(2))

        Text {
          id: credsLabel
          anchors.centerIn: parent
          text: "CREDS ON"
          textFormat: Text.PlainText
          color: Commons.Color.warning
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Math.max(8, Style.font.caption - 1)
          font.bold: true
        }

        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: root.toggle()
        }
      }
    }

    Column {
      id: col
      anchors.centerIn: parent
      spacing: Style.space(2)
      visible: root.vertical

      WidgetButton {
        id: vButton
        bar: root.bar
        text: BakModel.barLabel(
          !root.serviceAvailable || root.bakMissing,
          root.bakState,
          root.driftedCount,
          root.schedulerStale,
          true
        )
        active: root.isWarningState
        activeColor: root.bakMissing || root.bakState === "error"
          ? Commons.Color.urgent
          : Commons.Color.warning
        tooltipText: root.tooltipSummary
        onPressed: function(mouseButton) { root.activate(mouseButton) }
      }

      Rectangle {
        visible: root.includeCredentials
        anchors.horizontalCenter: parent.horizontalCenter
        width: Style.space(8)
        height: Style.space(8)
        radius: width / 2
        color: Commons.Color.warning
      }
    }
  }

  Loader {
    id: popupLoader
  }

  onBarChanged: {
    if (!root.bar) return
    ensurePopupLoaded()
    if (popupLoader.item) {
      popupLoader.item.bar = root.bar
      popupLoader.item.anchorItem = root
    }
  }
}
