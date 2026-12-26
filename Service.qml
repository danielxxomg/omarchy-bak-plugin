import QtQuick
import Quickshell.Io
import qs.Commons
import "BakParsers.js" as BakParsers
import "BakPresenters.js" as BakPresenters

Item {
  id: root

  property var shell: null
  property var manifest: null

  // Host-configurable bounds (clamped before use; never accepts executables).
  property int pollIntervalSeconds: 60
  property int recentLimit: 10
  property int backoffIntervalSeconds: 60
  property int commandTimeoutMs: 15000

  // Shared read-only state exposed to BarWidget, BakPopup, and views.
  property string repoState: "loading"
  property bool bakMissing: false
  property bool loading: true
  property bool busy: false
  property string activeOperation: ""
  property int driftedCount: 0
  property var trackedAgents: []
  property var lastSnapshot: null
  property bool schedulerInstalled: false
  property var schedulerEnabled: null
  property string schedulerBackend: ""
  property int schedulerIntervalSeconds: 0
  property string schedulerLastRunAt: ""
  property bool schedulerStale: false
  readonly property bool schedulerQuietNote: root.schedulerInstalled && root.schedulerStale && root.repoState === "clean"
  property bool includeCredentials: false
  property string includeCredentialsEnabledAt: ""
  property string storeMode: ""
  property var statusWarnings: []

  property var configData: ({
    loaded: false,
    action: "",
    includeCredentials: false,
    includeCredentialsEnabledAt: "",
    debounceSeconds: 60,
    volatileDebounceSeconds: 900,
    symlinkPolicy: "platform-default"
  })
  property var scheduleData: ({
    loaded: false,
    action: "",
    profile: "default",
    backend: "",
    installed: false,
    enabled: false,
    intervalSeconds: 0
  })
  property var hookData: ({
    loaded: false,
    action: "",
    debounceSeconds: 60,
    volatileDebounceSeconds: 900,
    snippets: []
  })

  property var recentSnapshots: []
  property string listNextCursor: ""
  property string listAgentFilter: ""
  property bool listLoadingMore: false

  property var diffResult: null
  property string diffFrom: ""
  property string diffTo: ""
  property bool diffStatOnly: false
  property string diffPathFilter: ""

  property var doctorResult: null
  property var pendingAction: null
  property var lastPreviewContext: null
  property int configSaveSeq: 0
  property var lastConfigSave: null

  property string lastError: ""
  property string lastErrorCode: ""
  property string lastErrorHint: ""
  property bool lastErrorRetryable: false
  property string lastNotice: ""
  property string lastRefreshedAt: ""

  // Request generation & FIFO command queue (prevents silent drops and stale clobbering).
  property int _generation: 0
  property int _activeGeneration: 0
  property string _activeCommand: ""
  property var _activeMeta: null
  property string _errorSource: ""
  property var _queue: []
  property bool _inFinish: false
  property bool _alive: true
  property bool _destroyed: false
  property string _stderrText: ""
  property string _stdoutText: ""
  property bool _timedOut: false
  property bool _procStarted: false
  property bool _exitHandled: false

  readonly property int _maxQueueSize: 12

  function _isReadOnlyOp(commandName) {
    return commandName === "status"
      || commandName === "list"
      || commandName === "doctor"
      || commandName === "config-show"
      || commandName === "schedule-status"
      || commandName === "hook-status"
      || commandName === "diff"
  }

  function _setNotice(message) {
    const text = BakParsers.clipText(message, BakParsers.MAX_ERROR_CHARS)
    if (!text) return
    root.lastNotice = text
    noticeTimer.restart()
  }

  function _setError(message, code, hint, retryable, source) {
    root.lastError = BakParsers.clipText(message || "bak command failed", BakParsers.MAX_ERROR_CHARS)
    root.lastErrorCode = BakParsers.clipText(code || "", 48)
    root.lastErrorHint = BakParsers.clipText(hint || "", BakParsers.MAX_ERROR_CHARS)
    root.lastErrorRetryable = retryable === true
    root._errorSource = source !== undefined && source !== null ? String(source) : ""
  }

  function _clearErrorState() {
    root.lastError = ""
    root.lastErrorCode = ""
    root.lastErrorHint = ""
    root.lastErrorRetryable = false
    root._errorSource = ""
  }

  function _clearErrorFor(cmd) {
    const src = root._errorSource
    if (!src) {
      root._clearErrorState()
      return
    }
    if (src === cmd) {
      root._clearErrorState()
      return
    }
    if (cmd === "status" && (src === "missing" || src === "list")) {
      root._clearErrorState()
      return
    }
    if (cmd === "snap" && (src === "missing" || src === "status" || src === "list")) {
      root._clearErrorState()
      return
    }
    if ((cmd === "restore-preview" || cmd === "restore-apply" || cmd === "undo-preview" || cmd === "undo-apply")
        && (src === "restore-preview" || src === "restore-apply" || src === "undo-preview" || src === "undo-apply")) {
      root._clearErrorState()
      return
    }
    if ((cmd === "config-show" || cmd === "config-set" || cmd === "config-creds")
        && (src === "config-show" || src === "config-set" || src === "config-creds")) {
      root._clearErrorState()
      return
    }
    if ((cmd === "schedule-status" || cmd === "schedule-install" || cmd === "schedule-remove")
        && (src === "schedule-status" || src === "schedule-install" || src === "schedule-remove")) {
      root._clearErrorState()
    }
  }

  function _startCommand(commandName, argv, meta) {
    root._generation += 1
    root._activeGeneration = root._generation
    root._activeCommand = commandName
    root._activeMeta = meta || null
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

  function _enqueue(commandName, argv, meta) {
    if (root._destroyed || !root._alive) return false
    const readOnly = root._isReadOnlyOp(commandName)
    const argvKey = JSON.stringify(argv)

    if (!bakProc.running && !root._inFinish && root._queue.length === 0) {
      return root._startCommand(commandName, argv, meta)
    }

    if (readOnly) {
      for (let i = 0; i < root._queue.length; i++) {
        const entry = root._queue[i]
        if (entry.command === commandName && entry.argvKey === argvKey) {
          return true
        }
      }
      if (root._activeCommand === commandName && commandName !== "list" && commandName !== "diff") {
        return true
      }
    }

    const nextQueue = root._queue.slice()
    if (nextQueue.length >= root._maxQueueSize) {
      let evictIndex = -1
      for (let j = 0; j < nextQueue.length; j++) {
        if (root._isReadOnlyOp(nextQueue[j].command)) {
          evictIndex = j
          break
        }
      }
      if (evictIndex !== -1) {
        nextQueue.splice(evictIndex, 1)
      } else {
        if (!readOnly) {
          root._setError("Command queue is full; wait for pending operations to finish.", "QUEUE_BUSY", "", true, commandName)
        }
        return false
      }
    }

    nextQueue.push({
      command: commandName,
      argv: argv,
      argvKey: argvKey,
      meta: meta || null
    })
    root._queue = nextQueue

    if (!bakProc.running && !root._inFinish) {
      Qt.callLater(root._drainQueue)
    }
    return true
  }

  function _drainQueue() {
    if (root._destroyed || !root._alive || bakProc.running || root._inFinish) return
    if (root._queue.length === 0) return
    const nextQueue = root._queue.slice()
    const item = nextQueue.shift()
    root._queue = nextQueue
    root._startCommand(item.command, item.argv, item.meta)
  }

  function _recordConfigSaveFailure(meta) {
    const seq = meta && Number(meta.requestSeq || 0) > 0 ? Number(meta.requestSeq) : root.configSaveSeq
    const key = meta && meta.key ? String(meta.key) : ""
    root.lastConfigSave = { seq: seq, ok: false, key: key, value: "" }
  }

  function _settleMissing(cmd) {
    root.bakMissing = true
    root.repoState = "unavailable"
    root.loading = false
    root.listLoadingMore = false
    root._setError("bak binary not found on PATH", "ENV_MISSING", "Install bak-cli and refresh.", false, "missing")
    if (cmd === "list") root.listLoadingMore = false
  }

  function _handleCliError(cmd, envError, exitCode, stderrText, defaultHint) {
    const code = envError ? envError.code : ""
    let hint = envError && envError.hint ? envError.hint : (defaultHint || "")
    const retryable = envError ? envError.retryable === true : false
    let message = envError && envError.message ? envError.message : ""

    if (!message && stderrText) {
      message = BakParsers.clipText(stderrText, BakParsers.MAX_ERROR_CHARS)
    }
    if (!message) {
      message = "bak " + cmd + " failed (exit " + exitCode + ")"
    }

    if (exitCode === 3 || code === "DRIFT_CONFLICT" || code === "TOKEN_EXPIRED") {
      if (!hint) hint = "Re-run preview to obtain a fresh confirm token."
      if (cmd === "restore-apply" || cmd === "undo-apply") {
        root.pendingAction = null
      }
      root._setError(message, code || "DRIFT_CONFLICT", hint, true, cmd)
      return
    }

    root._setError(message, code || ("EXIT_" + exitCode), hint, retryable, cmd)
  }

  function _finishCommand(exitCode, exitStatus, stdoutText, stderrText, timedOut) {
    watchdogTimer.stop()
    const cmd = root._activeCommand
    const gen = root._activeGeneration
    const meta = root._activeMeta
    const started = root._procStarted
    root._activeCommand = ""
    root._activeMeta = null
    root._procStarted = false

    if (root._destroyed || !root._alive || gen !== root._generation) {
      root.activeOperation = ""
      root.busy = false
      return
    }

    root._inFinish = true
    try {
      if (timedOut) {
        if (cmd === "status") {
          root.loading = false
          root.repoState = "error"
        }
        if (cmd === "list") root.listLoadingMore = false
        if (cmd === "config-set") root._recordConfigSaveFailure(meta)
        root._setError("bak " + cmd + " timed out", "TIMEOUT", "Retry after checking disk or lock state.", true, cmd)
        return
      }

      if (exitCode === 127 || (!started && exitCode !== 0 && !String(stdoutText || "").trim())) {
        if (cmd === "config-set") root._recordConfigSaveFailure(meta)
        root._settleMissing(cmd)
        return
      }

      if (exitStatus !== undefined && exitStatus !== 0) {
        root.bakMissing = false
        if (cmd === "status") {
          root.loading = false
          root.repoState = "error"
        }
        if (cmd === "list") root.listLoadingMore = false
        if (cmd === "config-set") root._recordConfigSaveFailure(meta)
        root._setError("bak " + cmd + " terminated abnormally", "ABNORMAL_EXIT", "", true, cmd)
        return
      }

      if (cmd === "status") {
        root.loading = false
        const st = BakParsers.parseStatus(stdoutText)
        if (!st.ok) {
          root.repoState = "error"
          root._handleCliError(cmd, st.error, exitCode, stderrText, "")
          return
        }
        root.bakMissing = false
        root._clearErrorFor("status")
        root.repoState = st.data.state
        root.driftedCount = st.data.driftedCount
        root.trackedAgents = st.data.trackedAgents
        root.lastSnapshot = st.data.lastSnapshot
        root.schedulerInstalled = st.data.schedulerInstalled
        if (st.data.schedulerEnabled !== null) {
          root.schedulerEnabled = st.data.schedulerEnabled
        } else if (!st.data.schedulerInstalled) {
          root.schedulerEnabled = false
        } else if (!root.scheduleData || !root.scheduleData.loaded) {
          root.schedulerEnabled = null
        }
        root.schedulerBackend = st.data.schedulerBackend
        root.schedulerIntervalSeconds = st.data.schedulerIntervalSeconds
        root.schedulerLastRunAt = st.data.schedulerLastRunAt
        root.schedulerStale = st.data.schedulerStale
        root.includeCredentials = st.data.includeCredentials
        root.includeCredentialsEnabledAt = st.data.includeCredentialsEnabledAt
        root.storeMode = st.data.storeMode
        root.statusWarnings = st.warnings
        root.lastRefreshedAt = new Date().toISOString()

        if (st.data.state === "uninitialized") {
          root.recentSnapshots = []
          root.listNextCursor = ""
          root.listLoadingMore = false
        } else {
          root.refreshHistory(root.listAgentFilter, false)
        }
        return
      }

      if (cmd === "list") {
        const isAppend = Boolean(meta && meta.append)
        root.listLoadingMore = false
        const limit = Math.max(1, Math.min(50, Math.round(Number(root.recentLimit) || 10)))
        const listRes = BakParsers.parseList(stdoutText, limit)
        if (!listRes.ok) {
          root._handleCliError(cmd, listRes.error, exitCode, stderrText, "")
          return
        }
        root._clearErrorFor("list")
        if (isAppend) {
          const merged = root.recentSnapshots.slice()
          const seen = {}
          for (let i = 0; i < merged.length; i++) seen[merged[i].id] = true
          for (let j = 0; j < listRes.data.snapshots.length; j++) {
            const snap = listRes.data.snapshots[j]
            if (!seen[snap.id]) merged.push(snap)
          }
          root.recentSnapshots = merged
        } else {
          root.recentSnapshots = listRes.data.snapshots
        }
        root.listNextCursor = listRes.data.nextCursor
        return
      }

      if (cmd === "snap") {
        const snapRes = BakParsers.parseSnap(stdoutText)
        if (!snapRes.ok) {
          root._handleCliError(cmd, snapRes.error, exitCode, stderrText, "")
          return
        }
        root._clearErrorFor(cmd)
        root.pendingAction = null
        root.lastPreviewContext = null
        root._setNotice(
          snapRes.data.created
            ? ("Snapshot created: " + snapRes.data.snapshotId)
            : "No changes since last snapshot"
        )
        root.refresh()
        return
      }

      if (cmd === "diff") {
        const diffRes = BakParsers.parseDiff(stdoutText)
        if (!diffRes.ok) {
          root._handleCliError(cmd, diffRes.error, exitCode, stderrText, "")
          return
        }
        root._clearErrorFor(cmd)
        root.diffResult = diffRes.data
        return
      }

      if (cmd === "restore-preview" || cmd === "undo-preview") {
        const expected = cmd === "restore-preview" ? "restore" : "undo"
        const previewRes = BakParsers.parseRestore(stdoutText, expected)
        if (!previewRes.ok) {
          root.pendingAction = null
          root._handleCliError(cmd, previewRes.error, exitCode, stderrText, "")
          return
        }
        root._clearErrorFor(cmd)
        const actionObj = Object.assign({}, previewRes.data, {
          command: expected,
          requestedPaths: meta && Array.isArray(meta.paths) ? meta.paths.slice() : []
        })
        root.pendingAction = actionObj
        return
      }

      if (cmd === "restore-apply" || cmd === "undo-apply") {
        const expectedApply = cmd === "restore-apply" ? "restore" : "undo"
        const applyRes = BakParsers.parseRestore(stdoutText, expectedApply)
        if (!applyRes.ok) {
          root._handleCliError(cmd, applyRes.error, exitCode, stderrText, "Re-run preview before applying.")
          return
        }
        root._clearErrorFor(cmd)
        root.pendingAction = null
        root.lastPreviewContext = null
        const safety = applyRes.data.safetySnapshotId ? (" · safety: " + applyRes.data.safetySnapshotId) : ""
        root._setNotice("Restored " + applyRes.data.restoredCount + " file(s)" + safety)
        root.refresh()
        return
      }

      if (cmd === "doctor") {
        const docRes = BakParsers.parseDoctor(stdoutText)
        if (!docRes.ok) {
          root._handleCliError(cmd, docRes.error, exitCode, stderrText, "")
          return
        }
        root._clearErrorFor(cmd)
        root.doctorResult = docRes.data
        return
      }

      if (cmd === "config-show") {
        const cfgRes = BakParsers.parseConfig(stdoutText)
        if (!cfgRes.ok) {
          root._handleCliError(cmd, cfgRes.error, exitCode, stderrText, "")
          return
        }
        root._clearErrorFor(cmd)
        root.configData = Object.assign({ loaded: true }, cfgRes.data)
        root.includeCredentials = cfgRes.data.includeCredentials
        root.includeCredentialsEnabledAt = cfgRes.data.includeCredentialsEnabledAt
        return
      }

      if (cmd === "config-set") {
        const setRes = BakParsers.parseConfig(stdoutText)
        if (!setRes.ok) {
          root._recordConfigSaveFailure(meta)
          root._handleCliError(cmd, setRes.error, exitCode, stderrText, "")
          return
        }
        root._clearErrorFor(cmd)
        const savedKey = setRes.data.key || (meta && meta.key ? String(meta.key) : "")
        const savedVal = setRes.data.value !== "" ? String(setRes.data.value)
          : (savedKey === "debounce_seconds" ? String(setRes.data.debounceSeconds)
            : (savedKey === "volatile_debounce_seconds" ? String(setRes.data.volatileDebounceSeconds)
              : (savedKey === "symlink_policy" ? String(setRes.data.symlinkPolicy) : "")))
        root.configData = Object.assign({ loaded: true }, setRes.data)
        root.lastConfigSave = {
          seq: meta && Number(meta.requestSeq || 0) > 0 ? Number(meta.requestSeq) : root.configSaveSeq,
          ok: true,
          key: savedKey,
          value: savedVal
        }
        root._setNotice("Updated " + (savedKey || "setting") + (savedVal ? (" = " + savedVal) : ""))
        return
      }

      if (cmd === "config-creds") {
        const credsRes = BakParsers.parseConfig(stdoutText)
        if (!credsRes.ok) {
          root._handleCliError(cmd, credsRes.error, exitCode, stderrText, "")
          return
        }
        root._clearErrorFor(cmd)
        root.configData = Object.assign({ loaded: true }, credsRes.data)
        root.includeCredentials = credsRes.data.includeCredentials
        root.includeCredentialsEnabledAt = credsRes.data.includeCredentialsEnabledAt
        root._setNotice(
          credsRes.data.includeCredentials
            ? "Credential inclusion enabled for local snapshots"
            : "Credential inclusion disabled (default)"
        )
        root.refresh()
        return
      }

      if (cmd === "schedule-status" || cmd === "schedule-install" || cmd === "schedule-remove") {
        const schRes = BakParsers.parseSchedule(stdoutText)
        if (!schRes.ok) {
          root._handleCliError(cmd, schRes.error, exitCode, stderrText, "")
          return
        }
        root._clearErrorFor(cmd)
        root.scheduleData = Object.assign({ loaded: true }, schRes.data)
        root.schedulerInstalled = schRes.data.installed
        if (schRes.data.enabled !== null) {
          root.schedulerEnabled = schRes.data.enabled
        } else if (!schRes.data.installed) {
          root.schedulerEnabled = false
        } else {
          root.schedulerEnabled = null
        }
        root.schedulerBackend = schRes.data.backend
        root.schedulerIntervalSeconds = schRes.data.intervalSeconds
        if (cmd === "schedule-install") {
          root._setNotice("Scheduled backup timer installed")
          root.refresh()
        } else if (cmd === "schedule-remove") {
          root._setNotice("Scheduled backup timer removed")
          root.refresh()
        }
        return
      }

      if (cmd === "hook-status") {
        const hookRes = BakParsers.parseHookStatus(stdoutText)
        if (!hookRes.ok) {
          root._handleCliError(cmd, hookRes.error, exitCode, stderrText, "")
          return
        }
        root._clearErrorFor(cmd)
        root.hookData = Object.assign({ loaded: true }, hookRes.data)
        return
      }

      if (exitCode !== 0) {
        root._handleCliError(cmd, null, exitCode, stderrText, "")
      }
    } finally {
      root._inFinish = false
      root.activeOperation = ""
      root.busy = false
    }
  }

  function refresh() {
    return root._enqueue("status", ["bak", "status", "--json"], null)
  }

  function refreshHistory(agentFilter, append) {
    const rawFilter = agentFilter === undefined || agentFilter === null ? "" : String(agentFilter).trim()
    if (rawFilter && !BakParsers.validAgentId(rawFilter)) {
      root._setError("Invalid agent filter", "VALIDATION_ERROR", "", false, "list")
      return false
    }
    const isAppend = append === true
    let cursor = ""
    if (isAppend) {
      cursor = String(root.listNextCursor || "")
      if (!cursor || !BakParsers.validRefId(cursor)) return false
      root.listLoadingMore = true
    } else {
      root.listLoadingMore = false
      root.listAgentFilter = rawFilter
    }
    const limit = Math.max(1, Math.min(50, Math.round(Number(root.recentLimit) || 10)))
    const argv = ["bak", "list", "--limit", String(limit)]
    if (rawFilter) {
      argv.push("--agent")
      argv.push(rawFilter)
    }
    if (isAppend) {
      argv.push("--cursor")
      argv.push(cursor)
    }
    argv.push("--json")
    return root._enqueue("list", argv, { append: isAppend, agentFilter: rawFilter })
  }

  function snapNow(label) {
    return root._enqueue("snap", BakParsers.snapArgv(label), null)
  }

  function loadDiff(fromRef, toRef, statOnly, pathFilter) {
    const cleanFrom = fromRef === undefined || fromRef === null ? "" : String(fromRef).trim()
    const cleanTo = toRef === undefined || toRef === null ? "" : String(toRef).trim()
    const cleanPath = pathFilter === undefined || pathFilter === null ? "" : String(pathFilter).trim()
    if (cleanFrom && !BakParsers.validRefId(cleanFrom)) {
      root._setError("Invalid diff source ref", "VALIDATION_ERROR", "", false, "diff")
      return false
    }
    if (cleanTo && !BakParsers.validRefId(cleanTo)) {
      root._setError("Invalid diff target ref", "VALIDATION_ERROR", "", false, "diff")
      return false
    }
    if (cleanPath && !BakParsers.validRelPath(cleanPath)) {
      root._setError("Invalid diff path filter", "VALIDATION_ERROR", "", false, "diff")
      return false
    }
    root.diffFrom = cleanFrom
    root.diffTo = cleanTo
    root.diffStatOnly = statOnly === true
    root.diffPathFilter = cleanPath

    return root._enqueue("diff", BakParsers.diffArgv(cleanFrom, cleanTo, statOnly === true, cleanPath), null)
  }

  function previewRestore(snapId, pathsArray) {
    const cleanSnap = snapId === undefined || snapId === null ? "" : String(snapId).trim()
    if (!cleanSnap || !BakParsers.validRefId(cleanSnap)) {
      root._setError("Invalid snapshot ID for restore preview", "VALIDATION_ERROR", "", false, "restore-preview")
      return false
    }
    const cleanPaths = []
    if (Array.isArray(pathsArray)) {
      for (let i = 0; i < Math.min(pathsArray.length, 20); i++) {
        const p = String(pathsArray[i] || "").trim()
        if (!p) continue
        if (!BakParsers.validRelPath(p)) {
          root._setError("Invalid restore path filter", "VALIDATION_ERROR", "", false, "restore-preview")
          return false
        }
        cleanPaths.push(p)
      }
    }
    const previewCtx = { command: "restore", snapId: cleanSnap, paths: cleanPaths.slice() }
    root.lastPreviewContext = previewCtx
    return root._enqueue("restore-preview", BakParsers.restorePreviewArgv(cleanSnap, cleanPaths), previewCtx)
  }

  function confirmRestore() {
    if (!root.pendingAction || root.pendingAction.command !== "restore" || root.pendingAction.phase !== "preview") {
      root._setError("No restore preview token available; preview first.", "MISSING_PREVIEW", "", true, "restore-apply")
      return false
    }
    const token = String(root.pendingAction.confirmToken || "")
    const targetSnap = String(root.pendingAction.targetSnapshotId || "")
    const reqPaths = Array.isArray(root.pendingAction.requestedPaths) ? root.pendingAction.requestedPaths : []
    const cleanReqPaths = []
    for (let i = 0; i < reqPaths.length; i++) {
      if (BakParsers.validRelPath(reqPaths[i])) cleanReqPaths.push(reqPaths[i])
    }
    if (targetSnap && BakParsers.validRefId(targetSnap)) {
      root.lastPreviewContext = { command: "restore", snapId: targetSnap, paths: cleanReqPaths.slice() }
    }
    if (!BakParsers.validConfirmToken(token) || !BakParsers.validRefId(targetSnap)) {
      root.pendingAction = null
      root._setError("Invalid restore confirm token", "INVALID_CONFIRM_TOKEN", "Re-run preview.", true, "restore-apply")
      return false
    }
    return root._enqueue("restore-apply", BakParsers.restoreApplyArgv(targetSnap, cleanReqPaths, token), root.lastPreviewContext)
  }

  function previewUndo() {
    const previewCtx = { command: "undo", snapId: "", paths: [] }
    root.lastPreviewContext = previewCtx
    return root._enqueue("undo-preview", ["bak", "undo", "--dry-run", "--json"], previewCtx)
  }

  function confirmUndo() {
    if (!root.pendingAction || root.pendingAction.command !== "undo" || root.pendingAction.phase !== "preview") {
      root._setError("No undo preview token available; preview first.", "MISSING_PREVIEW", "", true, "undo-apply")
      return false
    }
    const token = String(root.pendingAction.confirmToken || "")
    root.lastPreviewContext = { command: "undo", snapId: "", paths: [] }
    if (!BakParsers.validConfirmToken(token)) {
      root.pendingAction = null
      root._setError("Invalid undo confirm token", "INVALID_CONFIRM_TOKEN", "Re-run preview.", true, "undo-apply")
      return false
    }
    return root._enqueue("undo-apply", ["bak", "undo", "--confirm-token", token, "--json"], root.lastPreviewContext)
  }

  function rerunPreview() {
    const ctx = root.lastPreviewContext
    if (!ctx || !ctx.command) return false
    root._clearErrorState()
    if (ctx.command === "restore") {
      if (!ctx.snapId) return false
      return root.previewRestore(String(ctx.snapId), Array.isArray(ctx.paths) ? ctx.paths : [])
    }
    if (ctx.command === "undo") {
      return root.previewUndo()
    }
    return false
  }

  function clearPendingAction() {
    root.pendingAction = null
    root.lastPreviewContext = null
  }

  function loadDoctor() {
    return root._enqueue("doctor", ["bak", "doctor", "--json"], null)
  }

  function loadConfig() {
    return root._enqueue("config-show", ["bak", "config", "show", "--json"], null)
  }

  // Only non-credential allowlisted keys are accepted here.
  // Credential opt-in must go through setIncludeCredentials(enabled, confirmed).
  function setConfigValue(key, value) {
    const k = String(key || "").trim()
    if (k === "include_credentials") {
      root._setError("Use setIncludeCredentials() with explicit confirmation.", "CREDENTIAL_POLICY_BLOCKED", "", false, "config-creds")
      return false
    }
    if (k === "debounce_seconds" || k === "volatile_debounce_seconds") {
      const secs = Math.round(Number(value))
      if (!Number.isFinite(secs) || secs < 1 || secs > BakParsers.MAX_DEBOUNCE_SECONDS) {
        root._setError("Debounce interval must be between 1 and 86400 seconds.", "VALIDATION_ERROR", "", false, "config-set")
        return false
      }
      root.configSaveSeq += 1
      return root._enqueue("config-set", ["bak", "config", "set", k, String(secs), "--json"], { requestSeq: root.configSaveSeq, key: k })
    }
    if (k === "symlink_policy") {
      const policy = String(value || "").trim()
      if (BakParsers.VALID_SYMLINK_POLICIES.indexOf(policy) === -1) {
        root._setError(
          "Invalid symlink policy. Expected platform-default, preserve-relative, copy-content, or skip.",
          "VALIDATION_ERROR",
          "",
          false,
          "config-set"
        )
        return false
      }
      root.configSaveSeq += 1
      return root._enqueue("config-set", ["bak", "config", "set", k, policy, "--json"], { requestSeq: root.configSaveSeq, key: k })
    }
    root._setError("Disallowed config key", "VALIDATION_ERROR", "", false, "config-set")
    return false
  }

  // Enabling include_credentials is blocked unless confirmed === true from the
  // explicit in-panel confirmation overlay. Never exposed over IPC.
  function setIncludeCredentials(enabled, confirmed) {
    const enableFlag = enabled === true
    if (enableFlag && confirmed !== true) {
      root._setError("Enabling include_credentials requires explicit confirmation.", "CREDENTIAL_POLICY_BLOCKED", "", false, "config-creds")
      return false
    }
    return root._enqueue(
      "config-creds",
      ["bak", "config", "set", "include_credentials", enableFlag ? "true" : "false", "--json"],
      null
    )
  }

  function loadSchedule() {
    return root._enqueue("schedule-status", ["bak", "schedule", "status", "--json"], null)
  }

  function installSchedule(interval) {
    const val = String(interval || "").trim()
    if (BakParsers.VALID_SCHEDULE_INTERVALS.indexOf(val) === -1) {
      root._setError("Invalid schedule interval. Expected 5m, 15m, 30m, or 1h.", "VALIDATION_ERROR", "", false, "schedule-install")
      return false
    }
    return root._enqueue("schedule-install", ["bak", "schedule", "install", "--interval", val, "--json"], null)
  }

  function removeSchedule() {
    return root._enqueue("schedule-remove", ["bak", "schedule", "remove", "--json"], null)
  }

  // `bak hook install --json` is strictly read-only in bak 2.0.0: it prints JSON
  // snippets without modifying agent config files.
  function loadHooks() {
    return root._enqueue("hook-status", ["bak", "hook", "install", "--json"], null)
  }

  function clearNotice() {
    noticeTimer.stop()
    root.lastNotice = ""
  }

  function clearError() {
    root._clearErrorState()
  }

  ShellIpc {
    target: "io.github.danielxxomg.bak"

    function refresh(): void {
      root.refresh()
    }

    function snapNow(): void {
      root.snapNow("")
    }

    function status(): string {
      return BakPresenters.ipcStatusPayload(root)
    }
  }

  Process {
    id: bakProc
    running: false

    stdout: StdioCollector {
      waitForEnd: true
      // Safe UTF-16 memory cap: every UTF-16 code unit encodes to >= 1 UTF-8 byte,
      // so slicing at MAX_JSON_BYTES + 1 never truncates a valid <= MAX_JSON_BYTES
      // response while ensuring BakParsers.parseEnvelope rejects oversized outputs.
      onStreamFinished: root._stdoutText = String(text || "").slice(0, BakParsers.MAX_JSON_BYTES + 1)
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
        const gen = root._activeGeneration
        Qt.callLater(function() {
          if (root._destroyed || !root._alive || root._exitHandled || gen !== root._activeGeneration) return
          if (root._activeCommand === "") return
          watchdogTimer.stop()
          root._exitHandled = true
          const cmd = root._activeCommand
          const meta = root._activeMeta
          const started = root._procStarted
          const timedOut = root._timedOut
          root._activeCommand = ""
          root._activeMeta = null
          root._stdoutText = ""
          root._stderrText = ""
          root._timedOut = false
          root._procStarted = false
          try {
            if (cmd === "config-set") root._recordConfigSaveFailure(meta)
            if (timedOut) {
              if (cmd === "status") {
                root.loading = false
                root.repoState = "error"
              }
              if (cmd === "list") root.listLoadingMore = false
              root._setError("bak " + cmd + " timed out", "TIMEOUT", "", true, cmd)
            } else if (!started) {
              root._settleMissing(cmd)
            } else {
              root.bakMissing = false
              if (cmd === "status") {
                root.loading = false
                root.repoState = "error"
              }
              if (cmd === "list") root.listLoadingMore = false
              root._setError("bak " + cmd + " exited unexpectedly", "ABNORMAL_EXIT", "", true, cmd)
            }
          } finally {
            root.activeOperation = ""
            root.busy = false
          }
          Qt.callLater(root._drainQueue)
        })
      }
    }

    onExited: function(exitCode, exitStatus) {
      root._exitHandled = true
      const out = root._stdoutText
      const err = root._stderrText
      const timedOut = root._timedOut
      root._stdoutText = ""
      root._stderrText = ""
      root._timedOut = false
      root._finishCommand(exitCode, exitStatus, out, err, timedOut)
      if (!root._destroyed && root._alive) {
        Qt.callLater(root._drainQueue)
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
    id: noticeTimer
    interval: 8000
    repeat: false
    onTriggered: root.lastNotice = ""
  }

  Timer {
    id: pollTimer
    interval: root.bakMissing
      ? Math.max(30000, Math.min(3600000, Math.round(Number(root.backoffIntervalSeconds) || 60) * 1000))
      : Math.max(15000, Math.min(3600000, Math.round(Number(root.pollIntervalSeconds) || 60) * 1000))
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
    root._queue = []
    pollTimer.stop()
    watchdogTimer.stop()
    noticeTimer.stop()
    if (bakProc.running) bakProc.running = false
  }
}
