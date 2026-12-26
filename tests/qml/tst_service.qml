import QtQuick
import QtTest
import Quickshell.Io
import "../.."

TestCase {
  id: tc
  name: "ServiceTests"

  property var svc: null

  Component {
    id: serviceComp
    Service {}
  }

  function statusJson(state) {
    return JSON.stringify({
      schema_version: 1,
      ok: true,
      command: "status",
      warnings: [],
      data: {
        state: state || "uninitialized",
        drifted_count: 0,
        tracked_agents: ["claude"],
        last_snapshot: null,
        scheduler: { installed: false, enabled: false, backend: "systemd-user", interval_seconds: 0, last_run_at: null, stale: false },
        security: { include_credentials: false, include_credentials_enabled_at: null, store_mode: "0700" }
      },
      error: null
    })
  }

  function configJson(action, debounce, key, value) {
    return JSON.stringify({
      schema_version: 1,
      ok: true,
      command: "config",
      warnings: [],
      data: {
        action: action,
        include_credentials: false,
        include_credentials_enabled_at: null,
        debounce_seconds: debounce,
        volatile_debounce_seconds: 900,
        symlink_policy: "platform-default",
        key: key || null,
        value: value === undefined ? null : value
      },
      error: null
    })
  }

  function previewJson(cmd, snapId, token) {
    return JSON.stringify({
      schema_version: 1,
      ok: true,
      command: cmd,
      warnings: [],
      data: {
        phase: "preview",
        target_snapshot_id: snapId,
        confirm_token: token,
        expires_at: "2099-01-01T00:00:00Z",
        safety_snapshot_id: null,
        restored_count: 0,
        skipped_credential_count: 0,
        files: [{ path: ".claude/settings.json", action: "restore", is_credential: false }],
        warnings: []
      },
      error: null
    })
  }

  function errJson(cmd, code, msg) {
    return JSON.stringify({
      schema_version: 1,
      ok: false,
      command: cmd,
      warnings: [],
      data: null,
      error: { code: code, message: msg, retryable: true, hint: "" }
    })
  }

  function waitForCommandCount(n) {
    tryCompare(ProcessRegistry, "commandCount", n, 1500)
  }

  function finishLast(exitCode, outText, errText) {
    ProcessRegistry.last.startAndFinish(exitCode, 0, outText, errText || "")
  }

  function init() {
    ProcessRegistry.reset()
    tc.svc = createTemporaryObject(serviceComp, tc)
    verify(tc.svc !== null)
    waitForCommandCount(1)
    finishLast(0, tc.statusJson("uninitialized"))
    tryCompare(tc.svc, "busy", false, 1500)
    ProcessRegistry.reset()
  }

  function test_fifoQueueAndReadOnlyDedup() {
    verify(tc.svc.loadDoctor())
    verify(tc.svc.loadDoctor())
    verify(tc.svc.loadConfig())
    verify(tc.svc.loadConfig())
    verify(tc.svc.snapNow("save-1"))
    compare(ProcessRegistry.commands.length, 1)
    compare(ProcessRegistry.commands[0][1], "doctor")

    finishLast(0, JSON.stringify({
      schema_version: 1, ok: true, command: "doctor", warnings: [], error: null,
      data: { healthy: true, checks: [], v1_detected_read_only: false, broken_symlinks: [], skipped_symlink_count: 0, omarchy_exclusions: { rules: [], account_store_excluded: true }, security: { include_credentials: false, include_credentials_enabled_at: null } }
    }))
    waitForCommandCount(2)
    compare(ProcessRegistry.commands[1][1], "config")

    finishLast(0, tc.configJson("show", 60, null, null))
    waitForCommandCount(3)
    compare(ProcessRegistry.commands[2][1], "snap")
    finishLast(0, JSON.stringify({
      schema_version: 1, ok: true, command: "snap", warnings: [], error: null,
      data: { created: false, reason: "manual", snapshot_id: "", contains_credentials: false, skipped_count: 0, dedup_bytes: 0 }
    }))
    waitForCommandCount(4)
    compare(ProcessRegistry.commands[3][1], "status")
  }

  function test_configSaveSeqRace() {
    verify(tc.svc.loadConfig())
    verify(tc.svc.setConfigValue("debounce_seconds", 120))
    const seq = tc.svc.configSaveSeq
    verify(seq > 0)

    // Stale config-show completes before config-set; lastConfigSave must stay null.
    finishLast(0, tc.configJson("show", 60, null, null))
    waitForCommandCount(2)
    verify(tc.svc.lastConfigSave === null)
    compare(tc.svc.configData.debounceSeconds, 60)

    finishLast(0, tc.configJson("set", 120, "debounce_seconds", "120"))
    tryCompare(tc.svc, "busy", false, 1500)
    verify(tc.svc.lastConfigSave !== null)
    compare(tc.svc.lastConfigSave.seq, seq)
    compare(tc.svc.lastConfigSave.ok, true)
    compare(tc.svc.lastConfigSave.key, "debounce_seconds")
    compare(tc.svc.lastConfigSave.value, "120")
  }

  function test_configSetFailureRecordsFailure() {
    verify(tc.svc.setConfigValue("debounce_seconds", 120))
    const seq = tc.svc.configSaveSeq
    finishLast(1, tc.errJson("config", "IO_ERROR", "disk full"))
    tryCompare(tc.svc, "busy", false, 1500)
    verify(tc.svc.lastConfigSave !== null)
    compare(tc.svc.lastConfigSave.seq, seq)
    compare(tc.svc.lastConfigSave.ok, false)
    compare(tc.svc.lastConfigSave.key, "debounce_seconds")
  }

  function test_tokenExpiredPreservesRetryContextForRestore() {
    verify(tc.svc.previewRestore("snap_20261225T041812Z_a1b2c3d4", [".claude/settings.json"]))
    finishLast(0, tc.previewJson("restore", "snap_20261225T041812Z_a1b2c3d4", "ctok_0123456789abcdef"))
    tryCompare(tc.svc, "busy", false, 1500)
    verify(tc.svc.pendingAction !== null)

    verify(tc.svc.confirmRestore())
    finishLast(3, tc.errJson("restore", "TOKEN_EXPIRED", "token expired"))
    tryCompare(tc.svc, "busy", false, 1500)
    verify(tc.svc.pendingAction === null)
    verify(tc.svc.lastPreviewContext !== null)
    compare(tc.svc.lastPreviewContext.command, "restore")
    compare(tc.svc.lastErrorCode, "TOKEN_EXPIRED")

    ProcessRegistry.reset()
    verify(tc.svc.rerunPreview())
    compare(ProcessRegistry.commands.length, 1)
    compare(ProcessRegistry.commands[0].join(" "), "bak restore snap_20261225T041812Z_a1b2c3d4 --path=.claude/settings.json --dry-run --json")
  }

  function test_driftConflictPreservesRetryContextForUndo() {
    verify(tc.svc.previewUndo())
    finishLast(0, tc.previewJson("undo", "snap_20261225T041812Z_a1b2c3d4", "ctok_0123456789abcdef"))
    tryCompare(tc.svc, "busy", false, 1500)

    verify(tc.svc.confirmUndo())
    finishLast(3, tc.errJson("undo", "DRIFT_CONFLICT", "files changed"))
    tryCompare(tc.svc, "busy", false, 1500)
    verify(tc.svc.pendingAction === null)
    compare(tc.svc.lastErrorCode, "DRIFT_CONFLICT")
    verify(tc.svc.lastPreviewContext !== null)
    compare(tc.svc.lastPreviewContext.command, "undo")

    ProcessRegistry.reset()
    verify(tc.svc.rerunPreview())
    compare(ProcessRegistry.commands.length, 1)
    compare(ProcessRegistry.commands[0].join(" "), "bak undo --dry-run --json")
  }

  function test_attachedLabelAndPathArgs() {
    verify(tc.svc.snapNow("-hotfix"))
    compare(ProcessRegistry.commands[0].join(" "), "bak snap --reason manual --if-changed --label=-hotfix --json")
    finishLast(0, JSON.stringify({
      schema_version: 1, ok: true, command: "snap", warnings: [], error: null,
      data: { created: false, reason: "manual", snapshot_id: "", contains_credentials: false, skipped_count: 0, dedup_bytes: 0 }
    }))
    waitForCommandCount(2)
    finishLast(0, tc.statusJson("uninitialized"))
    tryCompare(tc.svc, "busy", false, 1500)

    ProcessRegistry.reset()
    verify(tc.svc.loadDiff("snap_a", "", false, "-weird.json"))
    compare(ProcessRegistry.commands[0].join(" "), "bak diff snap_a --path=-weird.json --max-lines 80 --json")
    finishLast(0, JSON.stringify({
      schema_version: 1, ok: true, command: "diff", warnings: [], error: null,
      data: { from: "snap_a", to: "live", stat_only: false, max_lines: 80, truncated: false, files: [] }
    }))
    tryCompare(tc.svc, "busy", false, 1500)

    ProcessRegistry.reset()
    verify(tc.svc.previewRestore("snap_a", ["-weird.json"]))
    compare(ProcessRegistry.commands[0].join(" "), "bak restore snap_a --path=-weird.json --dry-run --json")
  }
}
