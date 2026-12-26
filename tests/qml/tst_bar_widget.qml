import QtQuick
import QtTest
import Quickshell
import "../.."

TestCase {
  id: tc
  name: "BarWidgetTests"
  width: 400
  height: 200

  Component {
    id: mockShellComp
    QtObject {
      property var svc: null
      function serviceFor(id) {
        return id === "io.github.danielxxomg.bak" ? svc : null
      }
    }
  }

  Component {
    id: mockBarComp
    QtObject {
      property var shell: null
      property string fontFamily: "sans-serif"
      property color barForeground: "#ffffff"
      property int registerCount: 0
      property int unregisterCount: 0
      property int hideTooltipCount: 0
      function registerClickTarget(t) { registerCount += 1 }
      function unregisterClickTarget(t) { unregisterCount += 1 }
      function showTooltip(t, text) {}
      function hideTooltip(t) { hideTooltipCount += 1 }
    }
  }

  Component {
    id: mockServiceComp
    QtObject {
      property bool includeCredentials: false
      property bool schedulerStale: false
      property bool schedulerQuietNote: false
      property bool bakMissing: false
      property string lastError: ""
      property string repoState: "clean"
      property int driftedCount: 0
      property bool busy: false
      property string activeOperation: ""
      property var lastSnapshot: null
      property var pendingAction: null
      property var doctorResult: null
      property int pollIntervalSeconds: 60
      property int recentLimit: 10
      property int snapCount: 0
      property int refreshCount: 0
      function snapNow(label) { snapCount += 1; return true }
      function refresh() { refreshCount += 1; return true }
      function clearPendingAction() { pendingAction = null }
      function loadDiff() { return true }
      function refreshHistory() { return true }
      function loadDoctor() { return true }
      function loadConfig() { return true }
      function loadSchedule() { return true }
      function loadHooks() { return true }
    }
  }

  Component {
    id: barWidgetComp
    BarWidget {}
  }

  function findLoader(item) {
    if (!item) return null
    if (item.hasOwnProperty("source") && item.hasOwnProperty("setSource") && item.hasOwnProperty("status")) {
      return item
    }
    const kids = item.resources || []
    for (let i = 0; i < kids.length; i++) {
      const f = findLoader(kids[i])
      if (f) return f
    }
    const ch = item.children || []
    for (let j = 0; j < ch.length; j++) {
      const g = findLoader(ch[j])
      if (g) return g
    }
    return null
  }

  function test_lazyPopupNotLoadedBeforeOpenAndActionsWork() {
    const svc = createTemporaryObject(mockServiceComp, tc)
    const shell = createTemporaryObject(mockShellComp, tc, { svc: svc })
    const bar = createTemporaryObject(mockBarComp, tc, { shell: shell })
    const widget = createTemporaryObject(barWidgetComp, tc, {
      bar: bar,
      settings: { pollIntervalSeconds: 120, recentLimit: 25, barDisplay: "label" }
    })
    verify(widget !== null)
    compare(QsWindow.window, null)
    compare(widget.windowScale, 1)
    QsWindow.window = { devicePixelRatio: 2 }
    compare(widget.windowScale, 2)
    QsWindow.window = null
    compare(widget.windowScale, 1)
    compare(widget.barDisplay, "label")
    compare(svc.pollIntervalSeconds, 120)
    compare(svc.recentLimit, 25)

    const loader = findLoader(widget)
    verify(loader !== null)
    compare(loader.status, Loader.Null)
    verify(loader.item === null)
    compare(widget.opened, false)

    // Right and middle clicks operate on Service directly without instantiating BakPopup.
    widget.activate(Qt.RightButton)
    widget.activate(Qt.MiddleButton)
    compare(svc.snapCount, 1)
    compare(svc.refreshCount, 1)
    compare(loader.status, Loader.Null)
    verify(loader.item === null)

    // First open() lazily loads BakPopup.qml.
    widget.open()
    tryCompare(loader, "status", Loader.Ready, 2000)
    verify(loader.item !== null)
    compare(widget.opened, true)

    widget.close()
    compare(widget.opened, false)
  }
}
