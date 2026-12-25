import QtQuick
import Quickshell.Io
import qs.Commons
import "BakModel.js" as BakModel

Item {
  id: root

  property var shell: null
  property var manifest: null

  // Bounded read-only state exposed to BarWidget and popup views.
  property string repoState: "loading"
  property int driftedCount: 0
  property var trackedAgents: []
  property var lastSnapshot: null
  property bool schedulerInstalled: false
  property string schedulerBackend: ""
  property int schedulerIntervalSeconds: 0
  property string schedulerLastRunAt: ""
  property bool schedulerStale: false
  property bool includeCredentials: false
  property string includeCredentialsEnabledAt: ""
  property string storeMode: ""
  property bool bakMissing: false
  property string lastError: ""
  property string lastNotice: ""
  property bool busy: false
  property var recentSnapshots: []
  property var statusWarnings: []

  // Transient panel-scoped read results (zero secret bytes).
  property var undoPreview: null
  property var diffResult: null
  property var doctorResult: null
  property string activeOperation: ""

  // Config bounds injected by caller if needed; never accepts arbitrary executables.
  property int pollIntervalMs: 60000
  property int backoffIntervalMs: 60000
  property int recentLimit: 10
  property int commandTimeoutMs: 15000

  // Request generation prevents stale async completions from clobbering newer state.
  property int _generation: 0
  property int _activeGeneration: 0
  property string _activeCommand: ""
  property bool _alive: true
  property bool _pendingRefresh: false
  property bool _destroyed: false
  property string _stderrText: ""
  property string _stdoutText: ""
  property bool _timedOut: false
  property bool _procStarted: false
  property bool _exitHandled: false

  function _beginCommand(commandName, argv) {
    if (root._destroyed || !root._alive) return false
    if (bakProc.running) {
      if (commandName === "status") root._pendingRefresh = true
      return false
    }
    root._generation += 1
    root._activeGeneration = root._generation
    root._activeCommand = commandName
    root._stdoutText = ""
    root._stderrText = ""
    root._timedOut = false
    root._procStarted = false
    root._exitHandled = false
    root.busy = true
    root.activeOperation = commandName
    bakProc.command = argv
    bakProc.running = true
    watchdogTimer.restart()
    return true
  }

  function _finishCommand(exitCode, exitStatus, stdoutText, stderrText, timedOut) {
    watchdogTimer.stop()
    var cmd = root._activeCommand
    var gen = root._activeGeneration
    var started = root._procStarted
    root._activeCommand = ""
    root.activeOperation = ""
    root.busy = false
    root._procStarted = false

    if (root._destroyed || !root._alive || gen !== root._generation) return

    if (timedOut) {
      root.lastError = "bak " + cmd + " timed out"
      if (cmd === "status") root.repoState = "error"
      return
    }

    if (exitCode === 127 || (!started && exitCode !== 0 && !String(stdoutText || "").trim())) {
      root.bakMissing = true
      root.repoState = "unavailable"
      root.lastError = "bak binary not found on PATH"
      return
    }

    if (exitStatus !== undefined && exitStatus !== 0) {
      root.bakMissing = false
      root.lastError = "bak " + cmd + " terminated abnormally"
      if (cmd === "status") root.repoState = "error"
      return
    }

    if (cmd === "status") {
      var st = BakModel.parseStatus(stdoutText)
      if (!st.ok) {
        root.lastError = st.error.message
        root.repoState = "error"
        return
      }
      root.bakMissing = false
      root.lastError = ""
      root.repoState = st.data.state
      root.driftedCount = st.data.driftedCount
      root.trackedAgents = st.data.trackedAgents
      root.lastSnapshot = st.data.lastSnapshot
      root.schedulerInstalled = st.data.schedulerInstalled
      root.schedulerBackend = st.data.schedulerBackend
      root.schedulerIntervalSeconds = st.data.schedulerIntervalSeconds
      root.schedulerLastRunAt = st.data.schedulerLastRunAt
      root.schedulerStale = st.data.schedulerStale
      root.includeCredentials = st.data.includeCredentials
      root.includeCredentialsEnabledAt = st.data.includeCredentialsEnabledAt
      root.storeMode = st.data.storeMode
      root.statusWarnings = st.warnings
      root._fetchList()
      return
    }

    if (cmd === "list") {
      var listRes = BakModel.parseList(stdoutText, root.recentLimit)
      if (!listRes.ok) {
        root.lastError = listRes.error.message
        return
      }
      root.recentSnapshots = listRes.data.snapshots
      return
    }

    if (cmd === "snap") {
      var snapRes = BakModel.parseSnap(stdoutText)
      if (!snapRes.ok) {
        root.lastError = snapRes.error.message
        return
      }
      root.lastError = ""
      root.lastNotice = snapRes.data.created
        ? ("snapshot created: " + snapRes.data.snapshotId)
        : "no changes since last snapshot"
      root.undoPreview = null
      root.refresh()
      return
    }

    if (cmd === "undo-preview") {
      var previewRes = BakModel.parseRestoreOrUndo(stdoutText, "undo")
      if (!previewRes.ok) {
        root.undoPreview = null
        root.lastError = previewRes.error.message
        return
      }
      root.lastError = ""
      root.undoPreview = previewRes.data
      return
    }

    if (cmd === "undo-apply") {
      var undoRes = BakModel.parseRestoreOrUndo(stdoutText, "undo")
      if (!undoRes.ok) {
        root.undoPreview = null
        root.lastError = undoRes.error.message
        return
      }
      root.lastError = ""
      root.undoPreview = null
      root.lastNotice = "restored " + undoRes.data.restoredCount + " file(s)"
        + (undoRes.data.safetySnapshotId ? (" · safety: " + undoRes.data.safetySnapshotId) : "")
      root.refresh()
      return
    }

    if (cmd === "diff") {
      var diffRes = BakModel.parseDiff(stdoutText)
      if (!diffRes.ok) {
        root.lastError = diffRes.error.message
        return
      }
      root.lastError = ""
      root.diffResult = diffRes.data
      return
    }

    if (cmd === "doctor") {
      var docRes = BakModel.parseDoctor(stdoutText)
      if (!docRes.ok) {
        root.lastError = docRes.error.message
        return
      }
      root.lastError = ""
      root.doctorResult = docRes.data
      return
    }

    if (cmd === "config-creds") {
      var cfgRes = BakModel.parseEnvelope(stdoutText, "config")
      if (!cfgRes.ok) {
        root.lastError = cfgRes.error.message
        return
      }
      root.lastError = ""
      var enabledNow = cfgRes.data.value === true || String(cfgRes.data.value) === "true"
      root.includeCredentials = enabledNow
      root.lastNotice = enabledNow
        ? "credential inclusion enabled for local snapshots"
        : "credential inclusion disabled (default)"
      root.refresh()
      return
    }

    if (exitCode !== 0 && stderrText) {
      root.lastError = BakModel.clipText(stderrText, BakModel.MAX_ERROR_CHARS)
    }
  }

  function _fetchList() {
    var limit = Math.max(1, Math.min(50, Math.round(Number(root.recentLimit) || 10)))
    root._beginCommand("list", ["bak", "list", "--limit", String(limit), "--json"])
  }

  function refresh() {
    root.lastNotice = ""
    return root._beginCommand("status", ["bak", "status", "--json"])
  }

  function snapNow() {
    root.lastNotice = ""
    return root._beginCommand("snap", ["bak", "snap", "--reason", "manual", "--if-changed", "--json"])
  }

  function requestUndoPreview() {
    root.lastNotice = ""
    root.undoPreview = null
    return root._beginCommand("undo-preview", ["bak", "undo", "--dry-run", "--json"])
  }

  function confirmUndo() {
    if (!root.undoPreview || !root.undoPreview.confirmToken) {
      root.lastError = "no undo preview token available; preview first"
      return false
    }
    var token = String(root.undoPreview.confirmToken)
    if (!/^ctok_[A-Za-z0-9_-]{8,64}$/.test(token)) {
      root.undoPreview = null
      root.lastError = "invalid undo confirm token"
      return false
    }
    root.lastNotice = ""
    return root._beginCommand("undo-apply", ["bak", "undo", "--confirm-token", token, "--json"])
  }

  function cancelUndoPreview() {
    root.undoPreview = null
  }

  function openDiff() {
    root.lastNotice = ""
    return root._beginCommand("diff", ["bak", "diff", "--max-lines", "80", "--json"])
  }

  function runDoctor() {
    root.lastNotice = ""
    return root._beginCommand("doctor", ["bak", "doctor", "--json"])
  }

  // Enabling include_credentials is blocked unless confirmed === true from the
  // explicit in-panel confirmation screen. Never exposed over IPC.
  function setIncludeCredentials(enabled, confirmed) {
    var enableFlag = enabled === true
    if (enableFlag && confirmed !== true) {
      root.lastError = "enabling include_credentials requires explicit confirmation"
      return false
    }
    root.lastNotice = ""
    return root._beginCommand(
      "config-creds",
      ["bak", "config", "set", "include_credentials", enableFlag ? "true" : "false", "--json"]
    )
  }

  function clearNotice() {
    root.lastNotice = ""
  }

  function clearError() {
    root.lastError = ""
  }

  ShellIpc {
    target: "io.github.danielxxomg.bak"

    function refresh(): void {
      root.refresh()
    }

    function snapNow(): void {
      root.snapNow()
    }

    function status(): string {
      return BakModel.ipcStatusPayload(root)
    }
  }

  Process {
    id: bakProc
    running: false

    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root._stdoutText = String(text || "").slice(0, BakModel.MAX_JSON_BYTES + 1)
    }

    stderr: StdioCollector {
      waitForEnd: true
      onStreamFinished: root._stderrText = String(text || "").slice(0, 1024)
    }

    onStarted: {
      root._procStarted = true
    }

    onRunningChanged: {
      if (!running && !root._exitHandled && root._activeCommand !== "") {
        var gen = root._activeGeneration
        Qt.callLater(function() {
          if (root._destroyed || !root._alive || root._exitHandled || gen !== root._activeGeneration) return
          if (root._activeCommand === "") return
          watchdogTimer.stop()
          root._exitHandled = true
          var cmd = root._activeCommand
          var started = root._procStarted
          var timedOut = root._timedOut
          root._activeCommand = ""
          root.activeOperation = ""
          root.busy = false
          root._pendingRefresh = false
          root._stdoutText = ""
          root._stderrText = ""
          root._timedOut = false
          root._procStarted = false
          if (timedOut) {
            root.lastError = "bak " + cmd + " timed out"
            if (cmd === "status") root.repoState = "error"
          } else if (!started) {
            root.bakMissing = true
            root.repoState = "unavailable"
            root.lastError = "bak binary not found on PATH"
          } else {
            root.bakMissing = false
            root.lastError = "bak " + cmd + " exited unexpectedly"
            if (cmd === "status") root.repoState = "error"
          }
        })
      }
    }

    onExited: function(exitCode, exitStatus) {
      root._exitHandled = true
      var pending = root._pendingRefresh
      root._pendingRefresh = false
      var out = root._stdoutText
      var err = root._stderrText
      var timedOut = root._timedOut
      root._stdoutText = ""
      root._stderrText = ""
      root._timedOut = false
      root._finishCommand(exitCode, exitStatus, out, err, timedOut)
      if (pending && !root._destroyed && !root.bakMissing) {
        Qt.callLater(root.refresh)
      }
    }
  }

  Timer {
    id: watchdogTimer
    interval: Math.max(2000, root.commandTimeoutMs)
    repeat: false
    onTriggered: {
      if (!bakProc.running) return
      root._timedOut = true
      bakProc.running = false
    }
  }

  Timer {
    id: pollTimer
    interval: root.bakMissing
      ? Math.max(30000, root.backoffIntervalMs)
      : Math.max(15000, root.pollIntervalMs)
    running: root._alive && !root._destroyed
    repeat: true
    triggeredOnStart: false
    onTriggered: root.refresh()
  }

  Component.onCompleted: {
    root._alive = true
    root.refresh()
  }

  Component.onDestruction: {
    root._destroyed = true
    root._alive = false
    pollTimer.stop()
    watchdogTimer.stop()
    if (bakProc.running) bakProc.running = false
  }
}
