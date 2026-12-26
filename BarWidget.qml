import QtQuick
import Quickshell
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
  readonly property bool schedulerQuietNote: bakService ? bakService.schedulerQuietNote === true : false
  readonly property bool bakMissing: bakService ? bakService.bakMissing === true : false
  readonly property bool hasError: bakService ? String(bakService.lastError || "") !== "" : false
  readonly property string bakState: bakService ? String(bakService.repoState || "loading") : "unavailable"
  readonly property int driftedCount: bakService ? Math.max(0, Number(bakService.driftedCount || 0)) : 0
  readonly property bool busy: bakService ? bakService.busy === true : false
  readonly property string barDisplay: String(root.setting("barDisplay", "compact")) === "label" ? "label" : "compact"
  readonly property real windowScale: root.QsWindow.window ? root.QsWindow.window.devicePixelRatio : 1
  readonly property int crispRenderType: root.windowScale % 1 !== 0 ? Text.QtRendering : Text.NativeRendering

  readonly property bool isUrgentState: !root.serviceAvailable || root.bakMissing || root.bakState === "error" || root.hasError
  readonly property bool isWarningState: root.includeCredentials || (root.schedulerStale && !root.schedulerQuietNote) || root.bakState === "degraded"
  readonly property bool isActiveState: root.isUrgentState || root.isWarningState || root.driftedCount > 0
  readonly property bool showCornerDot: root.isUrgentState || root.isWarningState
  readonly property string driftBadgeText: root.driftedCount > 9 ? "9+" : (root.driftedCount > 0 ? String(root.driftedCount) : "")

  readonly property color baseForeground: bar ? bar.barForeground : Commons.Color.bar.text
  readonly property color glyphColor: root.isUrgentState
    ? Commons.Color.urgent
    : (root.isWarningState ? Commons.Color.warning : root.baseForeground)
  readonly property color badgeColor: root.isUrgentState
    ? Commons.Color.urgent
    : (root.isWarningState ? Commons.Color.warning : Commons.Color.accent)
  readonly property color dotColor: root.isUrgentState ? Commons.Color.urgent : Commons.Color.warning
  readonly property color cutoutColor: Commons.Color.bar.background

  readonly property string barGlyph: {
    if (root.isUrgentState) return "\udb82\udd9d"
    if (root.isWarningState || root.driftedCount > 0) return "\udb83\udecc"
    if (root.bakState === "clean") return "\udb81\udd65"
    return "\udb80\udc3c"
  }

  readonly property string compactLabel: {
    if (!root.serviceAvailable) return "bak ?"
    const badge = BakModel.barBadgeText(root.driftedCount, root.bakMissing, root.hasError || root.bakState === "error")
    if (root.bakMissing || root.hasError || root.bakState === "error") return badge
    if (root.includeCredentials) return "CREDS"
    const age = root.bakService.lastSnapshot && root.bakService.lastSnapshot.createdAt
      ? BakModel.relativeAge(root.bakService.lastSnapshot.createdAt).replace(" ago", "")
      : ""
    if (root.driftedCount > 0) return age !== "" ? age : "drifted"
    if (root.schedulerStale && !root.schedulerQuietNote) return age !== "" ? ("stale · " + age) : "stale"
    return age !== "" ? age : (root.bakState === "uninitialized" ? "init" : "clean")
  }

  readonly property string tooltipSummary: {
    if (!root.serviceAvailable) return "bak: service unavailable"
    var parts = ["bak: " + BakModel.statusHeadline(root.bakState, root.bakMissing, root.driftedCount)]
    if (root.bakService.lastSnapshot && root.bakService.lastSnapshot.createdAt) {
      const age = BakModel.relativeAge(root.bakService.lastSnapshot.createdAt)
      if (age !== "") parts.push("last " + age)
    }
    if (root.busy) parts.push("working...")
    else if (root.hasError) parts.push(BakModel.clipText(root.bakService.lastError, 80))
    if (root.schedulerStale && !root.schedulerQuietNote) parts.push("scheduler stale")
    if (root.includeCredentials) parts.push("CREDS ON")
    parts.push("L: open  M: refresh  R: snap")
    return BakModel.clipText(parts.join(" · "), 220)
  }

  readonly property bool opened: popupLoader.item ? popupLoader.item.open === true : false
  readonly property bool popoutSwitchClosing: popupLoader.item ? popupLoader.item.popoutSwitchClosing === true : false

  property var _registeredBar: null
  property int _lastSyncedPollSec: -1
  property int _lastSyncedLimit: -1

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
  }

  function close() {
    if (popupLoader.item) popupLoader.item.open = false
  }

  function closeForPopoutSwitch() {
    if (popupLoader.item && typeof popupLoader.item.closeForPopoutSwitch === "function") {
      popupLoader.item.closeForPopoutSwitch()
    } else {
      root.close()
    }
  }

  function toggle() {
    if (root.opened) root.close()
    else root.open()
  }

  function activate(mouseButton) {
    if (root.bar) root.bar.hideTooltip(root)
    if (mouseButton === Qt.RightButton) {
      if (root.bakService) root.bakService.snapNow("")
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
    var rawPoll = Number(root.setting("pollIntervalSeconds", 60))
    var pollSeconds = Number.isFinite(rawPoll) ? Math.max(15, Math.min(3600, Math.round(rawPoll))) : 60
    if (pollSeconds !== root._lastSyncedPollSec || root.bakService.pollIntervalSeconds !== pollSeconds) {
      root._lastSyncedPollSec = pollSeconds
      root.bakService.pollIntervalSeconds = pollSeconds
    }
    var rawLimit = Number(root.setting("recentLimit", 10))
    var limit = Number.isFinite(rawLimit) ? Math.max(1, Math.min(50, Math.round(rawLimit))) : 10
    if (limit !== root._lastSyncedLimit || root.bakService.recentLimit !== limit) {
      root._lastSyncedLimit = limit
      root.bakService.recentLimit = limit
    }
  }

  function syncClickRegistration() {
    if (root._registeredBar && root._registeredBar.unregisterClickTarget) {
      root._registeredBar.unregisterClickTarget(root)
    }
    root._registeredBar = root.bar
    if (root._registeredBar && root._registeredBar.registerClickTarget) {
      root._registeredBar.registerClickTarget(root)
    }
  }

  onBakServiceChanged: {
    root._lastSyncedPollSec = -1
    root._lastSyncedLimit = -1
    syncSettingsToService()
    if (popupLoader.item) popupLoader.item.service = root.bakService
  }
  onSettingsChanged: syncSettingsToService()
  onBarChanged: {
    syncClickRegistration()
    if (!root.bar) return
    ensurePopupLoaded()
    if (popupLoader.item) {
      popupLoader.item.bar = root.bar
      popupLoader.item.anchorItem = root
    }
  }
  Component.onCompleted: {
    syncClickRegistration()
    syncSettingsToService()
    ensurePopupLoaded()
  }
  Component.onDestruction: {
    if (root._registeredBar && root._registeredBar.unregisterClickTarget) {
      root._registeredBar.unregisterClickTarget(root)
    }
  }

  implicitWidth: root.vertical ? root.barSize : hRoot.implicitWidth
  implicitHeight: root.vertical ? col.implicitHeight : root.barSize

  property real pressScale: mainMouse.pressedButtons !== Qt.NoButton ? 0.90 : 1
  Behavior on pressScale {
    NumberAnimation {
      duration: Style.duration(160)
      easing.type: Easing.Bezier
      easing.bezierCurve: Style.easeOut
    }
  }

  // Horizontal layout (compact glyph+badges or label mode)
  Item {
    id: hRoot
    visible: !root.vertical
    anchors.centerIn: parent
    implicitWidth: hRow.implicitWidth + (root.barDisplay === "label" ? Style.space(8) : 0)
    implicitHeight: root.barSize
    scale: root.pressScale

    Row {
      id: hRow
      anchors.centerIn: parent
      spacing: Style.space(4)

      Item {
        id: hIconSlot
        width: Math.max(
          Style.bar.iconSlot,
          root.driftBadgeText.length > 1
            ? Style.bar.iconSlot + Style.space(6)
            : (root.driftBadgeText !== "" ? Style.bar.iconSlot + Style.space(4) : Style.bar.iconSlot)
        )
        height: root.barSize

        OpticalGlyph {
          anchors.centerIn: parent
          width: Style.bar.iconCanvas
          height: Style.bar.iconCanvas
          text: root.barGlyph
          fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
          fontSize: Style.bar.iconFont
          paintedSize: Style.bar.iconSize
          color: root.glyphColor
        }

        // Top-right numeric drift count badge with bar-background cutout
        Rectangle {
          visible: root.driftBadgeText !== ""
          anchors.right: parent.right
          anchors.top: parent.top
          anchors.rightMargin: Style.space(1)
          anchors.topMargin: Math.max(1, Math.round((root.barSize - Style.bar.iconCanvas) / 2) - Style.space(3))
          radius: height / 2
          color: root.badgeColor
          border.color: root.cutoutColor
          border.width: Math.max(1, Style.space(1))
          implicitWidth: Math.max(Style.space(12), hBadgeText.implicitWidth + Style.space(7))
          implicitHeight: Style.space(12)

          Text {
            id: hBadgeText
            anchors.centerIn: parent
            text: root.driftBadgeText
            textFormat: Text.PlainText
            renderType: root.crispRenderType
            color: root.cutoutColor
            font.family: root.bar ? root.bar.fontFamily : Style.font.family
            font.pixelSize: Math.max(7, Style.space(8))
            font.bold: true
          }
        }

        // Bottom-right semantic alert dot (creds / stale / error / missing)
        Rectangle {
          visible: root.showCornerDot
          anchors.right: parent.right
          anchors.bottom: parent.bottom
          anchors.rightMargin: Style.space(2)
          anchors.bottomMargin: Math.max(1, Math.round((root.barSize - Style.bar.iconCanvas) / 2) - Style.space(2))
          width: Style.space(7)
          height: width
          radius: width / 2
          color: root.dotColor
          border.color: root.cutoutColor
          border.width: Math.max(1, Style.space(1))
        }
      }

      Text {
        visible: root.barDisplay === "label"
        anchors.verticalCenter: parent.verticalCenter
        text: root.compactLabel
        textFormat: Text.PlainText
        renderType: root.crispRenderType
        color: root.glyphColor
        font.family: root.bar ? root.bar.fontFamily : Style.font.family
        font.pixelSize: Style.font.bodySmall
        font.bold: root.includeCredentials && root.driftedCount === 0
      }
    }

    MouseArea {
      id: mainMouse
      anchors.fill: parent
      acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onEntered: if (root.bar) root.bar.showTooltip(root, root.tooltipSummary)
      onExited: if (root.bar) root.bar.hideTooltip(root)
      onClicked: function(mouse) { root.activate(mouse.button) }
    }
  }

  // Vertical layout
  Column {
    id: col
    visible: root.vertical
    anchors.centerIn: parent
    spacing: Style.space(2)

    Item {
      id: vIconSlot
      width: root.barSize
      height: Style.bar.iconSlot
      scale: vMouse.pressedButtons !== Qt.NoButton ? 0.90 : 1
      Behavior on scale {
        NumberAnimation {
          duration: Style.duration(160)
          easing.type: Easing.Bezier
          easing.bezierCurve: Style.easeOut
        }
      }

      OpticalGlyph {
        anchors.centerIn: parent
        width: Style.bar.iconCanvas
        height: Style.bar.iconCanvas
        text: root.barGlyph
        fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
        fontSize: Style.bar.iconFont
        paintedSize: Style.bar.iconSize
        color: root.glyphColor
      }

      Rectangle {
        visible: root.driftBadgeText !== ""
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.rightMargin: Style.space(2)
        anchors.topMargin: Style.space(2)
        radius: height / 2
        color: root.badgeColor
        border.color: root.cutoutColor
        border.width: Math.max(1, Style.space(1))
        implicitWidth: Math.max(Style.space(12), vBadgeText.implicitWidth + Style.space(7))
        implicitHeight: Style.space(12)

        Text {
          id: vBadgeText
          anchors.centerIn: parent
          text: root.driftBadgeText
          textFormat: Text.PlainText
          renderType: root.crispRenderType
          color: root.cutoutColor
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Math.max(7, Style.space(8))
          font.bold: true
        }
      }

      MouseArea {
        id: vMouse
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onEntered: if (root.bar) root.bar.showTooltip(root, root.tooltipSummary)
        onExited: if (root.bar) root.bar.hideTooltip(root)
        onClicked: function(mouse) { root.activate(mouse.button) }
      }
    }

    // Clickable vertical semantic indicator dot with tooltip
    Item {
      id: vDotHit
      visible: root.showCornerDot
      anchors.horizontalCenter: parent.horizontalCenter
      width: Style.space(16)
      height: Style.space(12)

      Rectangle {
        anchors.centerIn: parent
        width: Style.space(7)
        height: width
        radius: width / 2
        color: root.dotColor
        border.color: root.cutoutColor
        border.width: Math.max(1, Style.space(1))
      }

      MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onEntered: if (root.bar) root.bar.showTooltip(vDotHit, root.tooltipSummary)
        onExited: if (root.bar) root.bar.hideTooltip(vDotHit)
        onClicked: root.toggle()
      }
    }
  }

  Loader {
    id: popupLoader
  }
}
