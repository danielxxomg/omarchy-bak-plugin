import QtQuick

QtObject {
  id: proc
  property var command: []
  property bool running: false
  property var stdout: null
  property var stderr: null

  signal started()
  signal exited(int exitCode, int exitStatus)

  onRunningChanged: {
    if (running) {
      ProcessRegistry.record(proc, proc.command)
    }
  }

  function finish(exitCode, exitStatus, outText, errText) {
    if (proc.stdout) {
      proc.stdout.text = outText !== undefined && outText !== null ? String(outText) : ""
      if (typeof proc.stdout.streamFinished === "function") proc.stdout.streamFinished()
    }
    if (proc.stderr) {
      proc.stderr.text = errText !== undefined && errText !== null ? String(errText) : ""
      if (typeof proc.stderr.streamFinished === "function") proc.stderr.streamFinished()
    }
    proc.running = false
    proc.exited(exitCode, exitStatus)
  }

  function startAndFinish(exitCode, exitStatus, outText, errText) {
    proc.started()
    proc.finish(exitCode, exitStatus, outText, errText)
  }

  function dropExit(didStart) {
    if (didStart) proc.started()
    proc.running = false
  }
}
