import QtQuick
import QtTest
import Quickshell.Io
import "../../components"

TestCase {
  id: tc
  name: "CliRunnerTests"

  property var finishedEvents: []
  property int finishedCount: 0

  CliRunner {
    id: runner
    maxStdoutBytes: 32
    maxStderrBytes: 16
    defaultTimeoutMs: 2000
    onFinished: function(exitCode, exitStatus, stdoutText, stderrText, timedOut, procStarted, droppedExit) {
      tc.finishedEvents = tc.finishedEvents.concat([{
        exitCode: exitCode,
        exitStatus: exitStatus,
        stdoutText: stdoutText,
        stderrText: stderrText,
        timedOut: timedOut,
        procStarted: procStarted,
        droppedExit: droppedExit
      }])
      tc.finishedCount += 1
    }
  }

  function init() {
    ProcessRegistry.reset()
    runner.stop()
    tc.finishedEvents = []
    tc.finishedCount = 0
  }

  function test_normalExit() {
    verify(runner.start(["bak", "status", "--json"], 2000))
    verify(runner.running)
    verify(ProcessRegistry.last !== null)
    compare(ProcessRegistry.commands.length, 1)
    ProcessRegistry.last.startAndFinish(0, 0, "{\"ok\":true}", "")
    compare(tc.finishedEvents.length, 1)
    compare(tc.finishedEvents[0].exitCode, 0)
    compare(tc.finishedEvents[0].exitStatus, 0)
    compare(tc.finishedEvents[0].stdoutText, "{\"ok\":true}")
    compare(tc.finishedEvents[0].stderrText, "")
    compare(tc.finishedEvents[0].timedOut, false)
    compare(tc.finishedEvents[0].procStarted, true)
    compare(tc.finishedEvents[0].droppedExit, false)
    verify(!runner.running)
  }

  function test_nonZeroExit() {
    verify(runner.start(["bak", "snap", "--json"], 2000))
    ProcessRegistry.last.startAndFinish(3, 0, "", "drift conflict")
    compare(tc.finishedEvents.length, 1)
    compare(tc.finishedEvents[0].exitCode, 3)
    compare(tc.finishedEvents[0].stderrText, "drift conflict")
    compare(tc.finishedEvents[0].procStarted, true)
    compare(tc.finishedEvents[0].droppedExit, false)
  }

  function test_oversizedStdoutAndStderrTruncated() {
    verify(runner.start(["bak", "diff", "--json"], 2000))
    ProcessRegistry.last.startAndFinish(
      0,
      0,
      "0123456789012345678901234567890123456789",
      "abcdefghijklmnopqrstuvwxyz"
    )
    compare(tc.finishedEvents.length, 1)
    compare(tc.finishedEvents[0].stdoutText.length, 32)
    compare(tc.finishedEvents[0].stderrText.length, 16)
  }

  function test_droppedExitBeforeStartReports127() {
    verify(runner.start(["bak", "status", "--json"], 2000))
    ProcessRegistry.last.dropExit(false)
    tryCompare(tc, "finishedCount", 1, 1000)
    compare(tc.finishedEvents[0].exitCode, 127)
    compare(tc.finishedEvents[0].procStarted, false)
    compare(tc.finishedEvents[0].droppedExit, true)
  }

  function test_droppedExitAfterStartReportsMinusOne() {
    verify(runner.start(["bak", "status", "--json"], 2000))
    ProcessRegistry.last.dropExit(true)
    tryCompare(tc, "finishedCount", 1, 1000)
    compare(tc.finishedEvents[0].exitCode, -1)
    compare(tc.finishedEvents[0].procStarted, true)
    compare(tc.finishedEvents[0].droppedExit, true)
  }

  function test_timeoutWatchdogAbortsHungProcess() {
    verify(runner.start(["bak", "status", "--json"], 2000))
    ProcessRegistry.last.started()
    tryCompare(tc, "finishedCount", 1, 3500)
    compare(tc.finishedEvents[0].timedOut, true)
    compare(tc.finishedEvents[0].droppedExit, true)
    verify(!runner.running)
  }
}
