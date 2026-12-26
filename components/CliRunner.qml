import QtQuick
import Quickshell.Io

Item {
  id: root

  property int maxStdoutBytes: 1048577
  property int maxStderrBytes: 1024
  property int defaultTimeoutMs: 15000

  readonly property bool running: proc.running

  signal finished(
    int exitCode,
    int exitStatus,
    string stdoutText,
    string stderrText,
    bool timedOut,
    bool procStarted,
    bool droppedExit
  )

  property int _runGen: 0
  property bool _active: false
  property bool _destroyed: false
  property string _stdoutText: ""
  property string _stderrText: ""
  property bool _timedOut: false
  property bool _procStarted: false
  property bool _exitHandled: false

  function start(argv, timeoutMs) {
    if (root._destroyed || proc.running) return false
    root._runGen += 1
    root._active = true
    root._stdoutText = ""
    root._stderrText = ""
    root._timedOut = false
    root._procStarted = false
    root._exitHandled = false
    const effectiveTimeout = Math.max(2000, Number(timeoutMs) || root.defaultTimeoutMs)
    watchdogTimer.interval = effectiveTimeout
    proc.command = argv
    proc.running = true
    watchdogTimer.restart()
    return true
  }

  function stop() {
    watchdogTimer.stop()
    root._active = false
    root._timedOut = false
    if (proc.running) proc.running = false
  }

  Process {
    id: proc
    running: false

    stdout: StdioCollector {
      waitForEnd: true
      // Safe UTF-16 memory cap: every UTF-16 code unit encodes to >= 1 UTF-8 byte,
      // so slicing at MAX_JSON_BYTES + 1 never truncates a valid <= MAX_JSON_BYTES
      // response while ensuring BakParsers.parseEnvelope rejects oversized outputs.
      onStreamFinished: root._stdoutText = String(text || "").slice(0, root.maxStdoutBytes)
    }

    stderr: StdioCollector {
      waitForEnd: true
      onStreamFinished: root._stderrText = String(text || "").slice(0, root.maxStderrBytes)
    }

    onStarted: {
      root._procStarted = true
    }

    onRunningChanged: {
      if (!running && !root._exitHandled && root._active) {
        const gen = root._runGen
        Qt.callLater(function() {
          if (root._destroyed || !root._active || root._exitHandled || gen !== root._runGen) return
          watchdogTimer.stop()
          root._exitHandled = true
          root._active = false
          const started = root._procStarted
          const timedOut = root._timedOut
          root._stdoutText = ""
          root._stderrText = ""
          root._timedOut = false
          root._procStarted = false
          root.finished(started ? -1 : 127, 1, "", "", timedOut, started, true)
        })
      }
    }

    onExited: function(exitCode, exitStatus) {
      watchdogTimer.stop()
      root._exitHandled = true
      root._active = false
      const out = root._stdoutText
      const err = root._stderrText
      const timedOut = root._timedOut
      const started = root._procStarted
      root._stdoutText = ""
      root._stderrText = ""
      root._timedOut = false
      root._procStarted = false
      root.finished(exitCode, exitStatus, out, err, timedOut, started, false)
    }
  }

  Timer {
    id: watchdogTimer
    interval: Math.max(2000, root.defaultTimeoutMs)
    repeat: false
    onTriggered: {
      if (!proc.running) return
      root._timedOut = true
      proc.running = false
    }
  }

  Component.onDestruction: {
    root._destroyed = true
    root.stop()
  }
}
