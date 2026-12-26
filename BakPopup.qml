import QtQuick
import QtQuick.Window
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "components"

PopupCard {
  id: root

  property var service: null
  property bool popoutSwitchClosing: false

  property string activeTab: "overview"
  property string activeView: "overview"
  property string previousView: "overview"
  property string confirmMode: ""
  property string pendingScheduleInterval: "30m"
  property string _lastPreviewKind: "restore"
  property bool _confirmSubmitting: false
  property string _confirmSubmitOp: ""
  property bool _confirmSawActiveOp: false
  property int cursorIndex: -1
  property string _lastRetryKind: "refresh"

  property bool _visitedHistory: false
  property bool _visitedDiff: false
  property bool _visitedDoctor: false
  property bool _visitedConfig: false

  readonly property bool svcOk: root.service !== null
  readonly property bool showTabs: root.activeView !== "diff" && root.activeView !== "confirm"
  readonly property int driftedCount: root.svcOk ? Math.max(0, Number(root.service.driftedCount || 0)) : 0
  readonly property bool doctorUnhealthy: root.svcOk && root.service.doctorResult && root.service.doctorResult.healthy === false
  readonly property bool schedulerAlert: root.svcOk && root.service.schedulerStale === true && root.service.schedulerQuietNote !== true
  readonly property bool textInputFocused: {
    const win = keyCatcher.Window.window
    const item = win ? win.activeFocusItem : null
    return !!(item && ("cursorPosition" in item || "selectedText" in item))
  }
  readonly property bool diffDropdownOpen: root.activeView === "diff"
    && Boolean(diffLoader.item && diffLoader.item.dropdownOpen === true)
  readonly property bool suppressToastError: root.activeView === "confirm"
    || (root.svcOk && root.service.bakMissing === true && root.activeView === "overview")

  readonly property var tabItems: [
    {
      id: "overview",
      label: "Overview",
      badge: root.driftedCount > 0 ? String(root.driftedCount > 9 ? "9+" : root.driftedCount) : "",
      tone: root.driftedCount > 0 ? "warning" : "muted"
    },
    {
      id: "history",
      label: "History",
      badge: "",
      tone: "muted"
    },
    {
      id: "doctor",
      label: "Doctor",
      badge: (root.doctorUnhealthy || root.schedulerAlert) ? "!" : "",
      tone: root.doctorUnhealthy ? "urgent" : "warning"
    },
    {
      id: "config",
      label: "Config",
      badge: root.svcOk && root.service.includeCredentials === true ? "!" : "",
      tone: "warning"
    }
  ]

  readonly property string busyBannerText: {
    if (!root.svcOk || root.service.busy !== true) return ""
    var op = String(root.service.activeOperation || "")
    if (op === "snap") return "Creating snapshot..."
    if (op === "diff") return "Loading diff..."
    if (op === "doctor") return "Running doctor checks..."
    if (op === "restore-preview" || op === "undo-preview") return "Preparing preview..."
    if (op === "restore-apply" || op === "undo-apply") return "Applying restore..."
    if (op === "config-set" || op === "config-creds") return "Saving setting..."
    if (op === "schedule-install") return "Installing backup timer..."
    if (op === "schedule-remove") return "Removing backup timer..."
    if (op === "list" && root.service.listLoadingMore === true) return "Loading more snapshots..."
    return ""
  }

  readonly property real _clipInset: Math.max(1, Style.space(2))
  readonly property real _popupHeightCap: root.availableCardHeight > 0
    ? Math.min(Style.space(580), root.availableCardHeight)
    : Style.space(580)
  readonly property real _chromeHeight: heroHeader.implicitHeight
    + (tabStrip.visible ? tabStrip.implicitHeight + mainLayout.spacing : 0)
    + topSep.implicitHeight
    + (toastBanner.visible ? toastBanner.implicitHeight + mainLayout.spacing : 0)
    + footerHint.implicitHeight
    + mainLayout.spacing * 3
  readonly property real _maxBodyHeight: Math.max(
    Style.space(140),
    root._popupHeightCap - root.verticalContentInset - root._chromeHeight
  )

  contentWidth: fittedContentWidth(Style.space(440), Style.space(468))
  contentHeight: fittedContentHeight(bodyCol.implicitHeight, root._popupHeightCap)

  function closeForPopoutSwitch() {
    root.popoutSwitchClosing = true
    root.close()
    Qt.callLater(function() { root.popoutSwitchClosing = false })
  }

  function _ensureTabData(tabId) {
    if (!root.svcOk || root.service.bakMissing === true) return
    if (tabId === "history") {
      root._visitedHistory = true
      const list = root.service.recentSnapshots
      if (!Array.isArray(list) || list.length === 0) {
        root._lastRetryKind = "history"
        root.service.refreshHistory(String(root.service.listAgentFilter || ""), false)
      }
    } else if (tabId === "doctor") {
      root._visitedDoctor = true
      if (!root.service.doctorResult) {
        root._lastRetryKind = "doctor"
        root.service.loadDoctor()
      }
    } else if (tabId === "config") {
      root._visitedConfig = true
      const cfg = root.service.configData
      const sch = root.service.scheduleData
      const hk = root.service.hookData
      if (!cfg || cfg.loaded !== true) root.service.loadConfig()
      if (!sch || sch.loaded !== true) root.service.loadSchedule()
      if (!hk || hk.loaded !== true) root.service.loadHooks()
    }
  }

  function selectTab(tabId) {
    if (tabId !== "overview" && tabId !== "history" && tabId !== "doctor" && tabId !== "config") return
    root.confirmMode = ""
    root.activeTab = tabId
    root.activeView = tabId
    root.cursorIndex = -1
    root._ensureTabData(tabId)
    bodyFlick.contentY = 0
  }

  function openDiffView(fromRef, toRef, pathFilter) {
    if (!root.svcOk) return
    if (root.activeView !== "diff" && root.activeView !== "confirm") {
      root.previousView = root.activeView
    }
    root._visitedDiff = true
    root._lastRetryKind = "diff"
    root.activeView = "diff"
    root.cursorIndex = -1
    bodyFlick.contentY = 0
    root.service.loadDiff(
      fromRef ? String(fromRef) : "",
      toRef ? String(toRef) : "",
      false,
      pathFilter ? String(pathFilter) : ""
    )
  }

  function openConfirmView(mode, payload) {
    if (mode === "undo") {
      root._lastPreviewKind = "undo"
      root._lastRetryKind = "undo-preview"
      if (root.svcOk) root.service.previewUndo()
      return
    }
    if (mode === "restore") {
      root._lastPreviewKind = "restore"
      root._lastRetryKind = "restore-preview"
      if (root.svcOk) root.service.previewRestore(String(payload || ""), [])
      return
    }
    if (root.activeView !== "confirm") {
      root.previousView = root.activeView
    }
    if (mode === "schedule-install") {
      root.pendingScheduleInterval = payload ? String(payload) : "30m"
    }
    root.confirmMode = mode
    root.activeView = "confirm"
    bodyFlick.contentY = 0
  }

  function exitConfirm() {
    const clearPending = root.confirmMode === "restore" || root.confirmMode === "undo"
    root.confirmMode = ""
    root._confirmSubmitting = false
    root._confirmSubmitOp = ""
    root._confirmSawActiveOp = false
    if (clearPending && root.svcOk) root.service.clearPendingAction()
    root.activeView = (root.previousView && root.previousView !== "confirm") ? root.previousView : root.activeTab
    bodyFlick.contentY = 0
  }

  function handleBackOrClose() {
    if (root.activeView === "confirm") {
      root.exitConfirm()
      return
    }
    if (root.activeView === "diff") {
      root.activeView = (root.previousView && root.previousView !== "diff" && root.previousView !== "confirm")
        ? root.previousView
        : root.activeTab
      bodyFlick.contentY = 0
      return
    }
    root.close()
  }

  function refreshCurrentView() {
    if (!root.svcOk || root.service.busy === true) return
    if (root.activeView === "doctor") {
      root._lastRetryKind = "doctor"
      root.service.loadDoctor()
    } else if (root.activeView === "config") {
      root._lastRetryKind = "config"
      root.service.loadConfig()
      root.service.loadSchedule()
      root.service.loadHooks()
    } else if (root.activeView === "history") {
      root._lastRetryKind = "history"
      root.service.refreshHistory(String(root.service.listAgentFilter || ""), false)
    } else if (root.activeView === "diff") {
      root._lastRetryKind = "diff"
      root.service.loadDiff(
        String(root.service.diffFrom || ""),
        String(root.service.diffTo || ""),
        root.service.diffStatOnly === true,
        String(root.service.diffPathFilter || "")
      )
    } else {
      root._lastRetryKind = "refresh"
      root.service.refresh()
    }
  }

  function handleConfirmedAction(mode) {
    if (!root.svcOk) return
    root.service.clearError()
    root._confirmSubmitting = true
    root._confirmSawActiveOp = false
    let started = false
    if (mode === "restore") {
      root._confirmSubmitOp = "restore-apply"
      root._lastRetryKind = "refresh"
      started = root.service.confirmRestore() === true
    } else if (mode === "undo") {
      root._confirmSubmitOp = "undo-apply"
      root._lastRetryKind = "refresh"
      started = root.service.confirmUndo() === true
    } else if (mode === "creds") {
      root._confirmSubmitOp = "config-creds"
      root._lastRetryKind = "config"
      started = root.service.setIncludeCredentials(true, true) === true
    } else if (mode === "schedule-install") {
      root._confirmSubmitOp = "schedule-install"
      root._lastRetryKind = "config"
      started = root.service.installSchedule(root.pendingScheduleInterval) === true
    } else if (mode === "schedule-remove") {
      root._confirmSubmitOp = "schedule-remove"
      root._lastRetryKind = "config"
      started = root.service.removeSchedule() === true
    }
    if (!started) {
      root._confirmSubmitting = false
      root._confirmSubmitOp = ""
      root._confirmSawActiveOp = false
    } else if (String(root.service.activeOperation || "") === root._confirmSubmitOp) {
      root._confirmSawActiveOp = true
    }
  }

  function activateCurrentCursor() {
    if (root.cursorIndex < 0) return
    if (root.activeView === "overview" && overviewLoader.item && typeof overviewLoader.item.activateCursor === "function") {
      overviewLoader.item.activateCursor()
    } else if (root.activeView === "history" && historyLoader.item && typeof historyLoader.item.activateCursor === "function") {
      historyLoader.item.activateCursor()
    }
  }

  function moveCursor(dy) {
    if (root.activeView !== "overview" && root.activeView !== "history") return
    var count = 0
    if (root.activeView === "overview") {
      const snapLen = root.svcOk && Array.isArray(root.service.recentSnapshots)
        ? Math.min(root.service.recentSnapshots.length, 3)
        : 0
      count = 3 + snapLen
    } else {
      count = root.svcOk && Array.isArray(root.service.recentSnapshots)
        ? root.service.recentSnapshots.length
        : 0
    }
    if (count <= 0) {
      root.cursorIndex = -1
      return
    }
    var next = root.cursorIndex < 0 ? (dy > 0 ? 0 : count - 1) : root.cursorIndex + dy
    root.cursorIndex = Math.max(0, Math.min(count - 1, next))
  }

  function retryLastAction() {
    if (!root.svcOk) return
    root.service.clearError()
    if (root._lastRetryKind === "diff") {
      root.service.loadDiff(
        String(root.service.diffFrom || ""),
        String(root.service.diffTo || ""),
        root.service.diffStatOnly === true,
        String(root.service.diffPathFilter || "")
      )
    } else if (root._lastRetryKind === "doctor") {
      root.service.loadDoctor()
    } else if (root._lastRetryKind === "history") {
      root.service.refreshHistory(String(root.service.listAgentFilter || ""), false)
    } else if (root._lastRetryKind === "config") {
      root.service.loadConfig()
      root.service.loadSchedule()
      root.service.loadHooks()
    } else {
      root.service.refresh()
    }
  }

  onOpenChanged: {
    if (root.open) {
      Qt.callLater(function() { keyCatcher.forceActiveFocus() })
      if (root.svcOk) root.service.refresh()
    } else {
      root.confirmMode = ""
      root._confirmSubmitting = false
      root._confirmSubmitOp = ""
      root._confirmSawActiveOp = false
      root.activeView = root.activeTab
      root.cursorIndex = -1
      if (root.svcOk) root.service.clearPendingAction()
    }
  }

  Column {
    id: bodyCol
    width: parent ? parent.width : Style.space(412)
    spacing: 0

    // Keep Connections inside bodyCol for Qt 6.12 PopupCard compatibility.
    Connections {
      target: root.service
      function onActiveOperationChanged() {
        if (!root.open || !root.service || !root._confirmSubmitting || root._confirmSubmitOp === "") return
        const op = String(root.service.activeOperation || "")
        if (op === root._confirmSubmitOp) {
          root._confirmSawActiveOp = true
        } else if (root._confirmSawActiveOp) {
          const submittedOp = root._confirmSubmitOp
          Qt.callLater(function() {
            if (!root.open || !root.service || !root._confirmSubmitting || root._confirmSubmitOp !== submittedOp) return
            const isRestoreUndo = submittedOp === "restore-apply" || submittedOp === "undo-apply"
            root._confirmSubmitting = false
            root._confirmSubmitOp = ""
            root._confirmSawActiveOp = false
            if (String(root.service.lastError || "") === "") {
              root.confirmMode = ""
              if (isRestoreUndo) root.service.clearPendingAction()
              root.activeView = (root.previousView && root.previousView !== "confirm") ? root.previousView : root.activeTab
              bodyFlick.contentY = 0
            }
          })
        }
      }
      function onPendingActionChanged() {
        if (!root.open || !root.service) return
        const pa = root.service.pendingAction
        if (pa) {
          if (root.activeView !== "confirm") {
            root.previousView = root.activeView
          }
          const kind = (pa.command === "undo" || pa.kind === "undo" || root._lastPreviewKind === "undo")
            ? "undo"
            : "restore"
          root.confirmMode = kind
          root.activeView = "confirm"
          bodyFlick.contentY = 0
        } else if (root._confirmSubmitting && (root._confirmSubmitOp === "restore-apply" || root._confirmSubmitOp === "undo-apply")) {
          root._confirmSubmitting = false
          root._confirmSubmitOp = ""
          root._confirmSawActiveOp = false
          if (String(root.service.lastError || "") === "") {
            root.confirmMode = ""
            root.activeView = (root.previousView && root.previousView !== "confirm") ? root.previousView : root.activeTab
            bodyFlick.contentY = 0
          }
        }
      }
    }

    PanelKeyCatcher {
      id: keyCatcher
      width: bodyCol.width
      height: mainLayout.implicitHeight
      blocked: root.textInputFocused || root.diffDropdownOpen

      onCloseRequested: root.handleBackOrClose()
      onMoveRequested: function(dx, dy) {
        if (dy !== 0) root.moveCursor(dy)
      }
      onActivateRequested: root.activateCurrentCursor()
      onTextKey: function(text, modifiers) {
        if ((modifiers & Qt.ControlModifier) || (modifiers & Qt.AltModifier)) return
        if (root.activeView === "confirm") return
        if (text === "1") root.selectTab("overview")
        else if (text === "2") root.selectTab("history")
        else if (text === "3") root.selectTab("doctor")
        else if (text === "4") root.selectTab("config")
        else if (text === "r") root.refreshCurrentView()
        else if (text === "s" && root.svcOk && root.service.bakMissing !== true && root.service.busy !== true) {
          root.service.snapNow("")
        }
      }

      Column {
        id: mainLayout
        width: keyCatcher.width
        spacing: Style.spacing.md

        HeroHeader {
          id: heroHeader
          width: mainLayout.width
          service: root.service
          compact: false
          onSnapRequested: {
            if (root.svcOk && root.service.bakMissing !== true && root.service.busy !== true) {
              root._lastRetryKind = "refresh"
              root.service.snapNow("")
            }
          }
          onRefreshRequested: root.refreshCurrentView()
          onCredsBadgeClicked: root.selectTab("config")
        }

        TabStrip {
          id: tabStrip
          visible: root.showTabs
          width: mainLayout.width
          currentTab: root.activeTab
          tabs: root.tabItems
          onTabSelected: function(tabId) { root.selectTab(tabId) }
        }

        PanelSeparator {
          id: topSep
          width: mainLayout.width
        }

        // Scrollable view stack with clipInset so borders never clip at fractional scale
        Item {
          id: bodyViewport
          width: mainLayout.width
          height: Math.min(
            Math.max(Style.space(120), viewStack.implicitHeight + root._clipInset * 2),
            root._maxBodyHeight
          )

          Flickable {
            id: bodyFlick
            anchors.fill: parent
            clip: true
            contentWidth: width
            contentHeight: viewStack.implicitHeight + root._clipInset * 2
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.VerticalFlick

          Item {
            id: viewStack
            x: root._clipInset
            y: root._clipInset
            width: Math.max(0, bodyFlick.width - root._clipInset * 2)
            implicitHeight: {
              if (root.activeView === "confirm") return confirmOverlay.implicitHeight
              if (root.activeView === "history" && historyLoader.item) return historyLoader.item.implicitHeight
              if (root.activeView === "diff" && diffLoader.item) return diffLoader.item.implicitHeight
              if (root.activeView === "doctor" && doctorLoader.item) return doctorLoader.item.implicitHeight
              if (root.activeView === "config" && configLoader.item) return configLoader.item.implicitHeight
              if (overviewLoader.item) return overviewLoader.item.implicitHeight
              return fallbackText.implicitHeight
            }

            Text {
              id: fallbackText
              visible: !root.svcOk
              width: viewStack.width
              wrapMode: Text.Wrap
              textFormat: Text.PlainText
              color: Commons.Color.muted
              font.family: Style.font.family
              font.pixelSize: Style.font.bodySmall
              text: "Service unavailable under this bar host. Open under the built-in Omarchy bar to use shared bak polling."
            }

            Loader {
              id: overviewLoader
              width: viewStack.width
              active: root.svcOk
              visible: root.svcOk && root.activeView === "overview"
              source: Qt.resolvedUrl("views/OverviewView.qml")
              onLoaded: {
                item.service = Qt.binding(function() { return root.service })
                item.cursorIndex = Qt.binding(function() { return root.cursorIndex })
              }
            }

            Loader {
              id: historyLoader
              width: viewStack.width
              active: root.svcOk && root._visitedHistory
              visible: root.svcOk && root.activeView === "history"
              source: Qt.resolvedUrl("views/HistoryView.qml")
              onLoaded: {
                item.service = Qt.binding(function() { return root.service })
                item.cursorIndex = Qt.binding(function() { return root.cursorIndex })
              }
            }

            Loader {
              id: diffLoader
              width: viewStack.width
              active: root.svcOk && root._visitedDiff
              visible: root.svcOk && root.activeView === "diff"
              source: Qt.resolvedUrl("views/DiffView.qml")
              onLoaded: {
                item.service = Qt.binding(function() { return root.service })
              }
            }

            Loader {
              id: doctorLoader
              width: viewStack.width
              active: root.svcOk && root._visitedDoctor
              visible: root.svcOk && root.activeView === "doctor"
              source: Qt.resolvedUrl("views/DoctorView.qml")
              onLoaded: {
                item.service = Qt.binding(function() { return root.service })
              }
            }

            Loader {
              id: configLoader
              width: viewStack.width
              active: root.svcOk && root._visitedConfig
              visible: root.svcOk && root.activeView === "config"
              source: Qt.resolvedUrl("views/ConfigView.qml")
              onLoaded: {
                item.service = Qt.binding(function() { return root.service })
              }
            }

            ConfirmOverlay {
              id: confirmOverlay
              width: viewStack.width
              visible: root.activeView === "confirm"
              mode: root.confirmMode
              service: root.service
              scheduleInterval: root.pendingScheduleInterval
              onCancelRequested: root.exitConfirm()
              onConfirmed: function(mode) { root.handleConfirmedAction(mode) }
              onRerunPreviewRequested: {
                if (root.svcOk && root.service.lastPreviewContext && root.service.lastPreviewContext.command) {
                  const cmd = String(root.service.lastPreviewContext.command)
                  root._lastPreviewKind = cmd
                  root._lastRetryKind = cmd + "-preview"
                  root.service.rerunPreview()
                }
              }
            }

            Connections {
              target: overviewLoader.item
              ignoreUnknownSignals: true
              function onOpenTab(tabId) { root.selectTab(tabId) }
              function onOpenDiff(fromRef, toRef, pathFilter) { root.openDiffView(fromRef, toRef, pathFilter) }
              function onOpenConfirm(mode, payload) { root.openConfirmView(mode, payload) }
              function onSnapWithLabel(label) {
                if (root.svcOk && root.service.bakMissing !== true && root.service.busy !== true) {
                  root.service.snapNow(String(label || ""))
                }
              }
            }

            Connections {
              target: historyLoader.item
              ignoreUnknownSignals: true
              function onOpenDiff(fromRef, toRef, pathFilter) { root.openDiffView(fromRef, toRef, pathFilter) }
              function onRequestRestore(snapId, paths) {
                if (root.svcOk) {
                  root._lastPreviewKind = "restore"
                  root.service.previewRestore(String(snapId || ""), Array.isArray(paths) ? paths : [])
                }
              }
              function onSnapWithLabel(label) {
                if (root.svcOk && root.service.bakMissing !== true && root.service.busy !== true) {
                  root.service.snapNow(String(label || ""))
                }
              }
            }

            Connections {
              target: diffLoader.item
              ignoreUnknownSignals: true
              function onBackRequested() { root.handleBackOrClose() }
              function onRequestRestorePath(snapId, path) {
                if (root.svcOk) {
                  root._lastPreviewKind = "restore"
                  const p = path ? [String(path)] : []
                  root.service.previewRestore(String(snapId || ""), p)
                }
              }
            }

            Connections {
              target: doctorLoader.item
              ignoreUnknownSignals: true
              function onOpenConfig() { root.selectTab("config") }
            }

            Connections {
              target: configLoader.item
              ignoreUnknownSignals: true
              function onRequestCredsEnable() { root.openConfirmView("creds", "") }
              function onRequestScheduleInstall(interval) { root.openConfirmView("schedule-install", interval) }
              function onRequestScheduleRemove() { root.openConfirmView("schedule-remove", "") }
            }
          }
          }

          // Subtle bottom fade cue when more content scrolls below
          Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: Style.space(22)
            visible: bodyFlick.contentHeight > bodyFlick.height + 1
            opacity: bodyFlick.atYEnd ? 0 : 1
            gradient: Gradient {
              GradientStop { position: 0.0; color: Util.alpha(Commons.Color.popups.background, 0.0) }
              GradientStop { position: 1.0; color: Util.alpha(Commons.Color.popups.background, 0.92) }
            }
            Behavior on opacity { NumberAnimation { duration: Style.duration(120) } }
          }

          // Subtle right-edge scroll thumb when content exceeds viewport
          Rectangle {
            visible: bodyFlick.contentHeight > bodyFlick.height + 1
            anchors.right: parent.right
            anchors.rightMargin: 1
            width: Math.max(2, Style.space(3))
            radius: width / 2
            y: Math.max(0, Math.round(bodyFlick.visibleArea.yPosition * bodyFlick.height))
            height: Math.max(Style.space(20), Math.round(bodyFlick.visibleArea.heightRatio * bodyFlick.height))
            color: Util.alpha(Commons.Color.popups.text, bodyFlick.moving ? 0.36 : 0.22)
            Behavior on color { ColorAnimation { duration: Style.duration(120) } }
          }
        }

        ToastBanner {
          id: toastBanner
          width: mainLayout.width
          errorText: root.svcOk && !root.suppressToastError ? String(root.service.lastError || "") : ""
          errorHint: root.svcOk && !root.suppressToastError ? String(root.service.lastErrorHint || "") : ""
          errorRetryable: root.svcOk && !root.suppressToastError && root.service.lastErrorRetryable === true
          noticeText: root.svcOk ? String(root.service.lastNotice || "") : ""
          busyText: root.busyBannerText
          onRetryRequested: root.retryLastAction()
          onDismissErrorRequested: if (root.svcOk) root.service.clearError()
          onDismissNoticeRequested: if (root.svcOk) root.service.clearNotice()
        }

        Text {
          id: footerHint
          width: mainLayout.width
          text: root.activeView === "confirm"
            ? "Esc cancel"
            : (root.activeView === "diff"
              ? "r refresh  Esc back"
              : "1-4 tabs  j/k move  Enter open  s snap  r refresh  Esc close")
          textFormat: Text.PlainText
          elide: Text.ElideRight
          horizontalAlignment: Text.AlignHCenter
          color: Util.alpha(Commons.Color.popups.text, 0.72)
          font.family: Style.font.family
          font.pixelSize: Math.max(9, Style.font.caption - 1)
        }
      }
    }
  }
}
