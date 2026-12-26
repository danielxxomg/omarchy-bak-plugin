import assert from "node:assert/strict"
import fs from "node:fs"
import os from "node:os"
import path from "node:path"
import vm from "node:vm"
import { execFileSync, spawnSync } from "node:child_process"
import { fileURLToPath } from "node:url"

const __dirname = path.dirname(fileURLToPath(import.meta.url))
const ROOT = path.resolve(__dirname, "..")
const STUB = path.join(__dirname, "bak-stub")

// Load QML `.pragma library` JS modules in isolated VM contexts (strip QML directives only).
function loadQmlJs(relFile, imports = {}) {
  const src = fs
    .readFileSync(path.join(ROOT, relFile), "utf8")
    .replace(/^\.pragma library\s*\n/, "")
    .replace(/^\.import\s+"[^"]+"\s+as\s+\w+\s*\n/gm, "")
  const ctx = vm.createContext({ ...imports })
  vm.runInContext(src, ctx, { filename: relFile })
  return ctx
}

const BakParsers = loadQmlJs("BakParsers.js")
const BakPresenters = loadQmlJs("BakPresenters.js", { BakParsers })
const BakModel = Object.assign({}, BakParsers, BakPresenters)

function readFixture(name) {
  return fs.readFileSync(path.join(__dirname, "fixtures", name), "utf8")
}

function runStub(args, envOverrides = {}) {
  return execFileSync(STUB, args, {
    encoding: "utf8",
    env: { ...process.env, ...envOverrides },
  })
}

function spawnStub(args, envOverrides = {}) {
  return spawnSync(STUB, args, {
    encoding: "utf8",
    env: { ...process.env, ...envOverrides },
  })
}

// 1. Constants
assert.equal(BakModel.SCHEMA_VERSION, 1)
assert.equal(BakModel.MAX_JSON_BYTES, 1048576)
assert.equal(BakModel.REDACTED_PLACEHOLDER, "[REDACTED: credential file]")
assert.equal(BakModel.BUILTIN_AGENTS.length, 15)
assert.ok(BakModel.BUILTIN_AGENTS.includes("omarchy"))
assert.ok(BakModel.BUILTIN_AGENTS.includes("claude"))
assert.deepEqual(Array.from(BakModel.VALID_SCHEDULE_INTERVALS), ["5m", "15m", "30m", "1h"])
assert.deepEqual(Array.from(BakModel.VALID_SYMLINK_POLICIES), [
  "platform-default",
  "preserve-relative",
  "copy-content",
  "skip",
])

// 2. parseStatus across all repo states
const st = BakModel.parseStatus(runStub(["status", "--json"]))
assert.equal(st.ok, true)
assert.equal(st.data.repoState, "drifted")
assert.equal(st.data.driftedCount, 3)
assert.ok(st.data.trackedAgents.includes("omarchy"))
assert.equal(st.data.schedulerInstalled, true)
assert.equal(st.data.schedulerEnabled, null)
assert.equal(st.data.schedulerBackend, "systemd-user")
assert.equal(st.data.schedulerIntervalSeconds, 900)
assert.equal(st.data.schedulerStale, false)
assert.equal(st.data.includeCredentials, false)
assert.equal(st.data.includeCredentialsEnabledAt, "")
assert.equal(st.data.storeMode, "0700")

const stClean = BakModel.parseStatus(runStub(["status", "--json"], { BAK_STUB_SCENARIO: "clean" }))
assert.equal(stClean.ok, true)
assert.equal(stClean.data.repoState, "clean")
assert.equal(stClean.data.driftedCount, 0)

const stCreds = BakModel.parseStatus(readFixture("status-creds-on.json"))
assert.equal(stCreds.ok, true)
assert.equal(stCreds.data.includeCredentials, true)
assert.equal(stCreds.data.includeCredentialsEnabledAt, "2026-12-25T04:10:00Z")

const stStale = BakModel.parseStatus(readFixture("status-stale.json"))
assert.equal(stStale.ok, true)
assert.equal(stStale.data.schedulerStale, true)
assert.equal(stStale.data.statusWarnings.length, 1)

const stUninit = BakModel.parseStatus(readFixture("status-uninitialized.json"))
assert.equal(stUninit.ok, true)
assert.equal(stUninit.data.repoState, "uninitialized")
assert.equal(stUninit.data.lastSnapshot, null)
assert.equal(stUninit.data.storeMode, "unknown")

const stDegraded = BakModel.parseStatus(readFixture("status-degraded.json"))
assert.equal(stDegraded.ok, true)
assert.equal(stDegraded.data.repoState, "degraded")
assert.equal(stDegraded.data.storeMode, "0755")
assert.equal(stDegraded.data.statusWarnings.length, 2)

// 3. parseList (cursor, page2, agent filter, empty, rotating_auth, creds)
const list = BakModel.parseList(runStub(["list", "--limit", "10", "--json"]), 10)
assert.equal(list.ok, true)
assert.equal(list.data.snapshots.length, 4)
assert.equal(list.data.snapshots[1].label, "before-mcp-update")
assert.equal(list.data.snapshots[2].reason, "pre-restore")
assert.equal(list.data.snapshots[2].containsCredentials, true)
assert.equal(list.data.snapshots[2].containsRotatingAuth, true)
assert.equal(list.data.nextCursor, "cur_20261225T010000Z_55667788")

const listPage2 = BakModel.parseList(
  runStub(["list", "--cursor", list.data.nextCursor, "--json"]),
  10
)
assert.equal(listPage2.ok, true)
assert.equal(listPage2.data.nextCursor, "")
assert.equal(listPage2.data.snapshots.length, 2)

const listFiltered = BakModel.parseList(
  runStub(["list", "--agent", "omarchy", "--json"]),
  10
)
assert.equal(listFiltered.ok, true)
assert.equal(listFiltered.data.snapshots.length, 1)
assert.ok(listFiltered.data.snapshots[0].agents.includes("omarchy"))

const listEmpty = BakModel.parseList(readFixture("list-empty.json"), 10)
assert.equal(listEmpty.ok, true)
assert.equal(listEmpty.data.snapshots.length, 0)
assert.equal(listEmpty.data.nextCursor, "")

// 4. parseSnap (created + noop)
const snap = BakModel.parseSnap(runStub(["snap", "--reason", "manual", "--if-changed", "--json"]))
assert.equal(snap.ok, true)
assert.equal(snap.data.created, true)
assert.equal(snap.data.snapshotId, "snap_20261225T041812Z_a1b2c3d4")
assert.equal(snap.data.containsCredentials, false)

const snapNoop = BakModel.parseSnap(readFixture("snap-noop.json"))
assert.equal(snapNoop.ok, true)
assert.equal(snapNoop.data.created, false)
assert.equal(snapNoop.data.dedupBytes, 0)
assert.equal(snapNoop.warnings.length, 1)

// 5. parseDiff + forced redaction + parseHunkLines
const diff = BakModel.parseDiff(runStub(["diff", "--max-lines", "80", "--json"]))
assert.equal(diff.ok, true)
assert.equal(diff.data.from, "snap_20261225T041812Z_a1b2c3d4")
assert.equal(diff.data.to, "live")
assert.equal(diff.data.statOnly, false)
assert.equal(diff.data.files.length, 7)
assert.equal(diff.data.totalFileCount, 7)
assert.equal(diff.data.filesTruncated, false)

// Over 50 diff files must cap files at 50 while surfacing truncation metadata
const manyDiff = JSON.parse(readFixture("diff.json"))
manyDiff.data.files = Array.from({ length: 54 }, (_, i) => ({
  path: `.claude/agents/diff-${i}.md`,
  agent: "claude",
  status: "modified",
  binary: false,
  redacted: false,
  size_bytes: 120,
  sha256_prefix: "abcdef01",
  hunk: "@@ -1 +1 @@\n-old\n+new",
  lines_added: 1,
  lines_removed: 1,
}))
const parsedManyDiff = BakModel.parseDiff(JSON.stringify(manyDiff))
assert.equal(parsedManyDiff.ok, true)
assert.equal(parsedManyDiff.data.files.length, 50)
assert.equal(parsedManyDiff.data.totalFileCount, 54)
assert.equal(parsedManyDiff.data.filesTruncated, true)
assert.equal(parsedManyDiff.data.truncated, true)

// Large 50-file diff exceeding legacy 128 KiB limit must succeed under 1 MiB cap
const largeDiff = JSON.parse(readFixture("diff.json"))
const largeHunkLine = "+" + "a".repeat(200)
const largeHunk = "@@ -1,20 +1,20 @@\n" + Array.from({ length: 18 }, () => largeHunkLine).join("\n")
largeDiff.data.files = Array.from({ length: 50 }, (_, i) => ({
  path: `.claude/prompts/large-${i}.md`,
  agent: "claude",
  status: "modified",
  binary: false,
  redacted: false,
  size_bytes: 4000,
  sha256_prefix: "abcdef01",
  hunk: largeHunk,
  lines_added: 18,
  lines_removed: 0,
}))
const largeDiffRaw = JSON.stringify(largeDiff)
assert.ok(largeDiffRaw.length > 131072 && largeDiffRaw.length < BakModel.MAX_JSON_BYTES)
const parsedLargeDiff = BakModel.parseDiff(largeDiffRaw)
assert.equal(parsedLargeDiff.ok, true)
assert.equal(parsedLargeDiff.data.files.length, 50)
assert.equal(parsedLargeDiff.data.filesTruncated, false)

const authEntry = diff.data.files.find((f) => f.path === ".codex/auth.json")
assert.ok(authEntry)
assert.equal(authEntry.redacted, true)
assert.equal(authEntry.hunk, BakModel.REDACTED_PLACEHOLDER)
assert.equal(authEntry.sizeBytes, null)
assert.equal(authEntry.sha256Prefix, null)

const binEntry = diff.data.files.find((f) => f.binary === true)
assert.ok(binEntry)
assert.equal(binEntry.hunk, "")
assert.equal(binEntry.sizeBytes, 4096)

// Force redaction even when server forges redacted=false on skipped_credential
const forgedDiff = JSON.parse(readFixture("diff.json"))
const forgedCredIdx = forgedDiff.data.files.findIndex((f) => f.path === ".codex/auth.json")
forgedDiff.data.files[forgedCredIdx].redacted = false
forgedDiff.data.files[forgedCredIdx].hunk = "FAKE_LEAK_SHOULD_BE_DROPPED"
forgedDiff.data.files[forgedCredIdx].lines_added = 5
forgedDiff.data.files[forgedCredIdx].size_bytes = 99
forgedDiff.data.files[forgedCredIdx].sha256_prefix = "deadbeef"
// Also force redaction via isCredentialPath even when status is "modified"
forgedDiff.data.files.push({
  path: ".claude/.credentials.json",
  agent: "claude",
  status: "modified",
  binary: false,
  redacted: false,
  size_bytes: 55,
  sha256_prefix: "12345678",
  hunk: "@@ -1 +1 @@\n+ANOTHER_FAKE_LEAK",
  lines_added: 1,
  lines_removed: 0,
})
const parsedForged = BakModel.parseDiff(JSON.stringify(forgedDiff))
assert.equal(parsedForged.data.files[forgedCredIdx].redacted, true)
assert.equal(parsedForged.data.files[forgedCredIdx].hunk, BakModel.REDACTED_PLACEHOLDER)
assert.equal(parsedForged.data.files[forgedCredIdx].linesAdded, 0)
assert.equal(parsedForged.data.files[forgedCredIdx].sizeBytes, null)
const forcedCredPath = parsedForged.data.files.find((f) => f.path === ".claude/.credentials.json")
assert.equal(forcedCredPath.redacted, true)
assert.equal(forcedCredPath.hunk, BakModel.REDACTED_PLACEHOLDER)
assert.equal(forcedCredPath.linesAdded, 0)

const diffStat = BakModel.parseDiff(runStub(["diff", "--stat", "--json"]))
assert.equal(diffStat.ok, true)
assert.equal(diffStat.data.statOnly, true)
assert.ok(
  diffStat.data.files.every((f) =>
    f.redacted ? f.hunk === BakModel.REDACTED_PLACEHOLDER : f.hunk === ""
  )
)

const diffEmpty = BakModel.parseDiff(readFixture("diff-empty.json"))
assert.equal(diffEmpty.ok, true)
assert.equal(diffEmpty.data.files.length, 0)

const hunkLines = BakModel.parseHunkLines(diff.data.files[0].hunk)
assert.deepEqual(
  Array.from(hunkLines, (l) => l.kind),
  ["meta", "ctx", "del", "add", "ctx", "ctx"]
)
const redLines = BakModel.parseHunkLines(BakModel.REDACTED_PLACEHOLDER)
assert.equal(redLines.length, 1)
assert.equal(redLines[0].kind, "redacted")
assert.equal(BakModel.parseHunkLines("").length, 0)

// 6. parseRestore (restore & undo preview/applied, token validation, warnings)
const restorePrev = BakModel.parseRestore(runStub(["restore", "--dry-run", "--json"]), "restore")
assert.equal(restorePrev.ok, true)
assert.equal(restorePrev.data.phase, "preview")
assert.match(restorePrev.data.confirmToken, /^ctok_[0-9a-f]{16}$/)
assert.equal(restorePrev.data.expiresAt, "2026-12-25T04:36:00Z")
assert.equal(restorePrev.data.safetySnapshotId, "")
assert.equal(restorePrev.data.skippedCredentialCount, 1)
assert.equal(restorePrev.data.totalFileCount, restorePrev.data.files.length)
assert.equal(restorePrev.data.filesTruncated, false)
assert.ok(restorePrev.data.warnings.length >= 1)

// Over 50 files must be capped at 50 while surfacing truncation metadata
const manyFilesPrev = JSON.parse(readFixture("restore-preview.json"))
manyFilesPrev.data.files = Array.from({ length: 55 }, (_, i) => ({
  path: `.claude/agents/agent-${i}.md`,
  action: "restore",
  is_credential: false,
}))
const parsedMany = BakModel.parseRestore(JSON.stringify(manyFilesPrev), "restore")
assert.equal(parsedMany.ok, true)
assert.equal(parsedMany.data.files.length, 50)
assert.equal(parsedMany.data.totalFileCount, 55)
assert.equal(parsedMany.data.filesTruncated, true)

const restoreApp = BakModel.parseRestore(
  runStub(["restore", "--confirm-token", restorePrev.data.confirmToken, "--json"]),
  "restore"
)
assert.equal(restoreApp.ok, true)
assert.equal(restoreApp.data.phase, "applied")
assert.equal(restoreApp.data.confirmToken, "")
assert.equal(restoreApp.data.restoredCount, 2)
assert.equal(restoreApp.data.safetySnapshotId, "snap_20261225T042100Z_9f8e7d6c")

const undoPrev = BakModel.parseRestore(runStub(["undo", "--dry-run", "--json"]), "undo")
assert.equal(undoPrev.ok, true)
assert.equal(undoPrev.data.command, "undo")
assert.equal(undoPrev.data.phase, "preview")
assert.equal(undoPrev.data.confirmToken, "ctok_0123456789abcdef")

const undoApp = BakModel.parseRestore(
  runStub(["undo", "--confirm-token", undoPrev.data.confirmToken, "--json"]),
  "undo"
)
assert.equal(undoApp.ok, true)
assert.equal(undoApp.data.phase, "applied")
assert.equal(undoApp.data.safetySnapshotId, "snap_20261225T042500Z_7a6b5c4d")

const badToken = JSON.parse(readFixture("restore-preview.json"))
badToken.command = "undo"
badToken.data.confirm_token = "not-a-valid-token"
const badPreview = BakModel.parseRestoreOrUndo(JSON.stringify(badToken), "undo")
assert.equal(badPreview.ok, false)
assert.equal(badPreview.error.code, "INVALID_CONFIRM_TOKEN")

const mismatchRestore = BakModel.parseRestore(readFixture("undo.json"), "restore")
assert.equal(mismatchRestore.ok, false)
assert.equal(mismatchRestore.error.code, "COMMAND_MISMATCH")

// 7. parseDoctor (healthy + exit 0 unhealthy issues)
const doc = BakModel.parseDoctor(runStub(["doctor", "--json"]))
assert.equal(doc.ok, true)
assert.equal(doc.data.healthy, true)
assert.equal(doc.data.v1DetectedReadOnly, true)
assert.equal(doc.data.accountStoreExcluded, true)
assert.equal(doc.data.skippedSymlinkCount, 9)
assert.equal(doc.data.brokenSymlinks.length, 1)

const docIssuesRes = spawnStub(["doctor", "--json"], { BAK_STUB_SCENARIO: "doctor-issues" })
assert.equal(docIssuesRes.status, 0, "bak doctor must exit 0 even when unhealthy")
const docIssues = BakModel.parseDoctor(docIssuesRes.stdout)
assert.equal(docIssues.ok, true)
assert.equal(docIssues.data.healthy, false)
assert.equal(docIssues.data.checks.filter((c) => c.status === "fail").length, 1)
assert.equal(docIssues.data.checks.filter((c) => c.status === "warn").length, 3)
assert.equal(docIssues.data.brokenSymlinks.length, 2)
assert.equal(docIssues.data.omarchyExclusions.rules.length, 4)

// 8. parseConfig (show/get/set + invalid policy fallback + stub validation)
const cfg = BakModel.parseConfig(runStub(["config", "show", "--json"]))
assert.equal(cfg.ok, true)
assert.equal(cfg.data.action, "show")
assert.equal(cfg.data.includeCredentials, false)
assert.equal(cfg.data.debounceSeconds, 60)
assert.equal(cfg.data.volatileDebounceSeconds, 900)
assert.equal(cfg.data.symlinkPolicy, "platform-default")

const cfgGet = BakModel.parseConfig(runStub(["config", "get", "symlink_policy", "--json"]))
assert.equal(cfgGet.ok, true)
assert.equal(cfgGet.data.key, "symlink_policy")
assert.equal(cfgGet.data.value, "platform-default")

const cfgBadPolicy = JSON.parse(readFixture("config.json"))
cfgBadPolicy.data.symlink_policy = "bogus-policy"
assert.equal(BakModel.parseConfig(JSON.stringify(cfgBadPolicy)).data.symlinkPolicy, "platform-default")

const badCfgRes = spawnStub(["config", "set", "bogus_key", "123", "--json"])
assert.equal(badCfgRes.status, 2)
assert.equal(BakModel.parseEnvelope(badCfgRes.stdout, "config").error.code, "VALIDATION_ERROR")

// 9. parseSchedule + parseHookStatus
const sched = BakModel.parseSchedule(runStub(["schedule", "status", "--json"]))
assert.equal(sched.ok, true)
assert.equal(sched.data.installed, true)
assert.equal(sched.data.enabled, true)
assert.equal(sched.data.backend, "systemd-user")
assert.equal(sched.data.intervalSeconds, 900)

const hookStatus = BakModel.parseHookStatus(runStub(["hook", "status", "--json"]))
assert.equal(hookStatus.ok, true)
assert.equal(hookStatus.data.action, "status")
assert.equal(hookStatus.data.snippets.length, 0)

const hookInstall = BakModel.parseHookStatus(runStub(["hook", "install", "--json"]))
assert.equal(hookInstall.ok, true)
assert.equal(hookInstall.data.action, "install")
assert.equal(hookInstall.data.snippets.length, 4)
assert.ok(hookInstall.data.snippets.some((s) => s.agent === "claude"))

// 10. Formatting, timestamps, age, validators & UI helpers
function expectedLocalShort(iso) {
  const dt = new Date(iso)
  const pad = (n) => (n < 10 ? "0" + n : String(n))
  return `${dt.getFullYear()}-${pad(dt.getMonth() + 1)}-${pad(dt.getDate())} ${pad(dt.getHours())}:${pad(dt.getMinutes())}`
}
assert.equal(BakModel.shortTimestamp("2026-12-25T04:18:12Z"), expectedLocalShort("2026-12-25T04:18:12Z"))
assert.equal(BakModel.shortTimestamp("2026-12-25T04:18:12+05:30"), expectedLocalShort("2026-12-25T04:18:12+05:30"))
assert.equal(BakModel.shortTimestamp("2026-12-25T04:18:12-0300"), expectedLocalShort("2026-12-25T04:18:12-03:00"))
assert.equal(BakModel.shortTimestamp("2026-12-25T04:18:12+05:30").includes("Z"), false)
assert.equal(BakModel.shortTimestamp("2026-12-25T04:18:12"), "2026-12-25 04:18")
assert.equal(BakModel.shortTimestamp("Fri, 25 Dec 2026 04:18:12 GMT"), "2026-12-25 04:18 UTC")
assert.equal(BakModel.shortTimestamp(""), "")

assert.equal(BakModel.shortSnapshotId(""), "")
assert.equal(BakModel.shortSnapshotId("snap_123456"), "snap_123456")
assert.equal(
  BakModel.shortSnapshotId("snap_20261225T041812Z_a1b2c3d4"),
  "snap_202\u2026b2c3d4"
)

const nowMs = Date.parse("2026-12-25T12:00:00Z")
assert.equal(BakModel.relativeAge("2026-12-25T11:59:40Z", nowMs), "now")
assert.equal(BakModel.relativeAge("2026-12-25T11:56:00Z", nowMs), "4m ago")
assert.equal(BakModel.relativeAge("2026-12-25T10:00:00Z", nowMs), "2h ago")
assert.equal(BakModel.relativeAge("2026-12-22T12:00:00Z", nowMs), "3d ago")
assert.equal(BakModel.relativeAge("2026-10-20T12:00:00Z", nowMs), "2mo ago")
assert.equal(BakModel.relativeAge("2025-11-01T12:00:00Z", nowMs), "1y ago")
assert.equal(BakModel.relativeAge("", nowMs), "")

assert.equal(BakModel.validConfirmToken("ctok_0123456789abcdef"), true)
assert.equal(BakModel.validConfirmToken("ctok_short"), false)
assert.equal(BakModel.validConfirmToken("bad_0123456789abcdef"), false)

assert.equal(BakModel.sanitizeLabel("  pre-update\u0007\n  "), "pre-update")
assert.equal(BakModel.sanitizeLabel("a".repeat(200)).length, 128)
assert.equal(BakModel.sanitizeLabel("   "), "")

assert.equal(BakModel.validRelPath(".claude/settings.json"), true)
assert.equal(BakModel.validRelPath("/etc/passwd"), false)
assert.equal(BakModel.validRelPath("../secret"), false)
assert.equal(BakModel.validRelPath("a/../b"), false)
assert.equal(BakModel.validRelPath("C:\\Users\\demo"), false)
assert.equal(BakModel.validRelPath("a\x00b"), false)
assert.equal(BakModel.validRelPath(""), false)

assert.equal(BakModel.isCredentialPath(".codex/auth.json"), true)
assert.equal(BakModel.isCredentialPath(".local/state/omarchy/agent-accounts/foo"), true)
assert.equal(BakModel.isCredentialPath(".claude/settings.json"), false)

assert.equal(BakModel.formatBytes(512), "512 B")
assert.equal(BakModel.formatBytes(2048), "2.0 KiB")
assert.equal(BakModel.formatBytes(1024 * 1024 * 1.5), "1.50 MiB")

assert.equal(BakModel.statusTone("clean", false, false, false, false), "accent")
assert.equal(BakModel.statusTone("drifted", false, false, false, false), "warning")
assert.equal(BakModel.statusTone("clean", false, false, true, false), "warning")
assert.equal(BakModel.statusTone("clean", true, false, false, false), "urgent")
assert.equal(BakModel.statusTone("clean", false, false, false, true), "urgent")
assert.equal(BakModel.statusTone("uninitialized", false, false, false, false), "muted")

assert.equal(BakModel.statusHeadline("clean", false, 0), "All clean")
assert.equal(BakModel.statusHeadline("drifted", false, 1), "1 file drifted")
assert.equal(BakModel.statusHeadline("drifted", false, 4), "4 files drifted")
assert.equal(BakModel.statusHeadline("uninitialized", false, 0), "Not initialized")
assert.equal(BakModel.statusHeadline("degraded", false, 0), "Needs attention")
assert.equal(BakModel.statusHeadline("clean", true, 0), "bak not found")

assert.equal(BakModel.barBadgeText(0, false, false), "")
assert.equal(BakModel.barBadgeText(3, false, false), "3")
assert.equal(BakModel.barBadgeText(120, false, false), "99+")
assert.equal(BakModel.barBadgeText(0, true, false), "?")
assert.equal(BakModel.barBadgeText(0, false, true), "!")

assert.equal(BakModel.barLabel(false, "drifted", 3, false, false), "bak 3")
assert.equal(BakModel.barLabel(false, "drifted", 3, false, true), "3")
assert.equal(BakModel.barLabel(false, "clean", 0, true, true), "!")
assert.equal(BakModel.barLabel(true, "unavailable", 0, false, false), "bak ?")
assert.equal(BakModel.barLabel(false, "degraded", 0, false, false), "bak !")
assert.equal(BakModel.statusSummary({ bakMissing: false, repoState: "degraded", driftedCount: 0 }), "degraded")

// 11. Error envelopes & bounds
const errDrift = BakModel.parseEnvelope(readFixture("envelope.json"), "restore")
assert.equal(errDrift.ok, false)
assert.equal(errDrift.error.code, "DRIFT_CONFLICT")
assert.equal(errDrift.error.retryable, true)

const errLock = BakModel.parseEnvelope(readFixture("error-lock-busy.json"), "snap")
assert.equal(errLock.ok, false)
assert.equal(errLock.error.code, "LOCK_BUSY")
assert.equal(errLock.error.retryable, true)

const errTok = BakModel.parseEnvelope(readFixture("error-token-expired.json"), "restore")
assert.equal(errTok.ok, false)
assert.equal(errTok.error.code, "TOKEN_EXPIRED")
assert.equal(errTok.error.retryable, true)

assert.equal(BakModel.parseStatus("").error.code, "EMPTY_OUTPUT")
assert.equal(BakModel.parseStatus("{not-json").error.code, "INVALID_JSON")
const tooLargeRes = BakModel.parseStatus("x".repeat(BakModel.MAX_JSON_BYTES + 1))
assert.equal(tooLargeRes.error.code, "RESPONSE_TOO_LARGE")
assert.ok(tooLargeRes.error.message.includes("1.00 MiB"))
const tooLargeDiffRes = BakModel.parseDiff("x".repeat(BakModel.MAX_JSON_BYTES + 1))
assert.equal(tooLargeDiffRes.error.code, "RESPONSE_TOO_LARGE")
assert.ok(tooLargeDiffRes.error.hint.length > 0)

// UTF-8 byte accounting (ASCII, 2-byte, 3-byte, 4-byte surrogate pair, lone surrogate)
assert.equal(BakModel.utf8ByteLength("abc"), 3)
assert.equal(BakModel.utf8ByteLength("é"), 2)
assert.equal(BakModel.utf8ByteLength("中"), 3)
assert.equal(BakModel.utf8ByteLength("😀"), 4)
assert.equal(BakModel.utf8ByteLength("\ud800"), 3)
assert.ok(BakModel.utf8ByteLength("😀".repeat(20), 10) > 10)

// Multibyte envelope exactly at MAX_JSON_BYTES UTF-8 succeeds; +2 bytes fails
const mbBase = JSON.stringify({
  schema_version: 1,
  ok: true,
  command: "status",
  data: { pad: "" },
})
const mbPrefix = mbBase.slice(0, -3)
const mbSuffix = "\"}}"
let mbRemaining = BakModel.MAX_JSON_BYTES - BakModel.utf8ByteLength(mbPrefix + mbSuffix)
const mbSpacer = mbRemaining % 2 === 1 ? " " : ""
mbRemaining -= mbSpacer.length
assert.equal(mbRemaining % 2, 0)
const mbExact = mbPrefix + mbSpacer + "é".repeat(mbRemaining / 2) + mbSuffix
assert.ok(mbExact.length < BakModel.MAX_JSON_BYTES)
assert.equal(BakModel.utf8ByteLength(mbExact), BakModel.MAX_JSON_BYTES)
assert.equal(BakModel.parseEnvelope(mbExact, "status").ok, true)
const mbOver = mbPrefix + mbSpacer + "é".repeat(mbRemaining / 2 + 1) + mbSuffix
assert.ok(mbOver.length < BakModel.MAX_JSON_BYTES)
assert.equal(BakModel.utf8ByteLength(mbOver), BakModel.MAX_JSON_BYTES + 2)
assert.equal(BakModel.parseEnvelope(mbOver, "status").error.code, "RESPONSE_TOO_LARGE")
assert.equal(
  BakModel.parseStatus(JSON.stringify({ schema_version: 2, ok: true, command: "status", data: {} })).error.code,
  "SCHEMA_MISMATCH"
)

// 11b. Config save notice matching (ignores config-show / stale seq, surfaces returned value)
assert.deepEqual(
  { ...BakModel.resolveConfigSaveNotice(2, "debounce_seconds", null) },
  { matched: false, succeeded: false, pendingSaveSeq: 2, pendingSaveKey: "debounce_seconds", savedNoticeKey: "", savedNoticeValue: "" }
)
assert.deepEqual(
  { ...BakModel.resolveConfigSaveNotice(2, "debounce_seconds", { seq: 1, ok: true, key: "debounce_seconds", value: "60" }) },
  { matched: false, succeeded: false, pendingSaveSeq: 2, pendingSaveKey: "debounce_seconds", savedNoticeKey: "", savedNoticeValue: "" }
)
assert.deepEqual(
  { ...BakModel.resolveConfigSaveNotice(2, "debounce_seconds", { seq: 2, ok: false, key: "debounce_seconds", value: "" }) },
  { matched: true, succeeded: false, pendingSaveSeq: 0, pendingSaveKey: "", savedNoticeKey: "", savedNoticeValue: "" }
)
assert.deepEqual(
  { ...BakModel.resolveConfigSaveNotice(2, "debounce_seconds", { seq: 2, ok: true, key: "debounce_seconds", value: "120" }) },
  { matched: true, succeeded: true, pendingSaveSeq: 0, pendingSaveKey: "", savedNoticeKey: "debounce_seconds", savedNoticeValue: "120" }
)

// 11c. Confirm overlay retry state & schedule backend labels
const validPreviewObj = { targetSnapshotId: "snap_20261225T041812Z_a1b2c3d4", confirmToken: "ctok_0123456789abcdef" }
const stateValid = BakModel.confirmPreviewState("restore", validPreviewObj, "", { command: "restore", snapId: "snap_a", paths: [] }, false)
assert.equal(stateValid.needsRerunPreview, false)
assert.equal(stateValid.canRerunPreview, true)
assert.equal(stateValid.targetText, "Target snapshot: snap_20261225T041812Z_a1b2c3d4")

const stateTokenExpired = BakModel.confirmPreviewState("restore", null, "TOKEN_EXPIRED", { command: "restore", snapId: "snap_a", paths: [".claude/settings.json"] }, false)
assert.equal(stateTokenExpired.needsRerunPreview, true)
assert.equal(stateTokenExpired.canRerunPreview, true)
assert.match(stateTokenExpired.targetText, /expired/i)

const stateDrift = BakModel.confirmPreviewState("undo", null, "DRIFT_CONFLICT", { command: "undo", snapId: "", paths: [] }, false)
assert.equal(stateDrift.needsRerunPreview, true)
assert.equal(stateDrift.canRerunPreview, true)
assert.match(stateDrift.targetText, /changed/i)

const stateLocalExpired = BakModel.confirmPreviewState("restore", validPreviewObj, "", { command: "restore", snapId: "snap_a", paths: [] }, true)
assert.equal(stateLocalExpired.needsRerunPreview, true)
assert.equal(stateLocalExpired.canRerunPreview, true)

const stateNoCtx = BakModel.confirmPreviewState("restore", null, "TOKEN_EXPIRED", null, false)
assert.equal(stateNoCtx.needsRerunPreview, false)
assert.equal(stateNoCtx.canRerunPreview, false)
assert.equal(stateNoCtx.targetText, "Waiting for dry-run preview...")

const stateMissingSnapId = BakModel.confirmPreviewState("restore", null, "TOKEN_EXPIRED", { command: "restore", snapId: "", paths: [] }, false)
assert.equal(stateMissingSnapId.canRerunPreview, false)

const stateMismatchCmd = BakModel.confirmPreviewState("restore", null, "DRIFT_CONFLICT", { command: "undo", snapId: "", paths: [] }, false)
assert.equal(stateMismatchCmd.canRerunPreview, false)

assert.equal(BakModel.scheduleBackendLabel("systemd-user"), "user-level systemd timer")
assert.equal(BakModel.scheduleBackendLabel("launchd"), "user-level launchd agent")
assert.equal(BakModel.scheduleBackendLabel("task-scheduler"), "Windows Task Scheduler task")
assert.equal(BakModel.scheduleBackendLabel("cron"), "cron scheduler")
assert.equal(BakModel.scheduleBackendLabel(""), "user-level scheduled backup job")

// 11d. Attached --label= and --path= argv builders (leading-hyphen safety)
assert.deepEqual(Array.from(BakModel.snapArgv("-hotfix")), [
  "bak", "snap", "--reason", "manual", "--if-changed", "--label=-hotfix", "--json",
])
assert.deepEqual(Array.from(BakModel.snapArgv("   ")), [
  "bak", "snap", "--reason", "manual", "--if-changed", "--json",
])
assert.deepEqual(Array.from(BakModel.diffArgv("snap_a", "snap_b", true, "-weird.json")), [
  "bak", "diff", "snap_a", "snap_b", "--path=-weird.json", "--stat", "--max-lines", "80", "--json",
])
assert.deepEqual(Array.from(BakModel.restorePreviewArgv("snap_a", ["-a.json", "b.json"])), [
  "bak", "restore", "snap_a", "--path=-a.json", "--path=b.json", "--dry-run", "--json",
])
assert.deepEqual(Array.from(BakModel.restoreApplyArgv("snap_a", ["-a.json"], "ctok_0123456789abcdef")), [
  "bak", "restore", "snap_a", "--path=-a.json", "--confirm-token", "ctok_0123456789abcdef", "--json",
])

// 12. IPC payload exposes zero tokens/secrets/paths and preserves JSON key "state"
const ipcJson = JSON.parse(
  BakModel.ipcStatusPayload({
    repoState: "drifted",
    state: "",
    driftedCount: 3,
    lastSnapshot: { id: "snap_20261225T041812Z_a1b2c3d4" },
    schedulerStale: false,
    includeCredentials: true,
    bakMissing: false,
    lastError: "",
    undoPreview: { confirmToken: "ctok_secret_must_never_leak" },
  })
)
assert.equal(ipcJson.state, "drifted")
assert.deepEqual(Object.keys(ipcJson).sort(), [
  "bakMissing",
  "driftedCount",
  "hasError",
  "includeCredentials",
  "lastSnapshotId",
  "schedulerStale",
  "state",
])
assert.equal(JSON.stringify(ipcJson).includes("ctok_"), false)

// 13. bak-stub CLI contract (per-subcommand --json, version, scenarios, stateful mode)
assert.equal(spawnStub(["--json", "status"]).status, 2, "--json before subcommand must fail exit 2")
assert.equal(spawnStub(["status"]).status, 2, "missing --json must fail exit 2")
const verOk = spawnStub(["--version"])
assert.equal(verOk.status, 0)
assert.equal(verOk.stdout.trim(), "bak 2.0.0")
assert.equal(spawnStub(["version", "--json"]).status, 2)

assert.equal(spawnStub(["restore", "--dry-run", "--json"], { BAK_STUB_SCENARIO: "uninitialized" }).status, 5)
assert.equal(spawnStub(["snap", "--json"], { BAK_STUB_SCENARIO: "lock-busy" }).status, 1)
assert.equal(
  spawnStub(["restore", "--confirm-token", "ctok_0123456789abcdef", "--json"], { BAK_STUB_SCENARIO: "token-expired" }).status,
  3
)
assert.equal(spawnStub(["status", "--json"], { BAK_STUB_SCENARIO: "error" }).status, 1)

const t0 = Date.now()
const slowRes = spawnStub(["status", "--json"], { BAK_STUB_SCENARIO: "slow" })
assert.equal(slowRes.status, 0)
assert.ok(Date.now() - t0 >= 300, "slow scenario should delay response")

const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "bak-stub-state-"))
try {
  const stateFile = path.join(tmpDir, "state.json")
  const env = { BAK_STUB_STATE_FILE: stateFile }

  // Snap transitions drifted -> clean, second --if-changed is noop
  const s1 = BakModel.parseSnap(runStub(["snap", "--label", "demo-save", "--if-changed", "--json"], env))
  assert.equal(s1.data.created, true)
  const stAfterSnap = BakModel.parseStatus(runStub(["status", "--json"], env))
  assert.equal(stAfterSnap.data.repoState, "clean")
  assert.equal(stAfterSnap.data.driftedCount, 0)
  const s2 = BakModel.parseSnap(runStub(["snap", "--if-changed", "--json"], env))
  assert.equal(s2.data.created, false)

  // List reflects newly created snapshot first
  const listAfter = BakModel.parseList(runStub(["list", "--limit", "2", "--json"], env), 2)
  assert.equal(listAfter.data.snapshots[0].label, "demo-save")
  assert.ok(listAfter.data.nextCursor)

  // Config set persists across calls
  const cSet = BakModel.parseConfig(runStub(["config", "set", "debounce_seconds", "120", "--json"], env))
  assert.equal(cSet.data.debounceSeconds, 120)
  assert.equal(BakModel.parseConfig(runStub(["config", "set", "symlink_policy", "copy-content", "--json"], env)).data.symlinkPolicy, "copy-content")
  assert.equal(BakModel.parseConfig(runStub(["config", "set", "include_credentials", "true", "--json"], env)).data.includeCredentials, true)
  assert.equal(BakModel.parseStatus(runStub(["status", "--json"], env)).data.includeCredentials, true)

  // Schedule remove + install reflects in status
  assert.equal(BakModel.parseSchedule(runStub(["schedule", "remove", "--json"], env)).data.installed, false)
  const scInst = BakModel.parseSchedule(runStub(["schedule", "install", "--interval", "30m", "--json"], env))
  assert.equal(scInst.data.installed, true)
  assert.equal(scInst.data.intervalSeconds, 1800)

  // Stateful restore preview -> wrong token rejected -> valid token applies -> undo works
  const rp = BakModel.parseRestore(runStub(["restore", "--dry-run", "--json"], env), "restore")
  assert.equal(spawnStub(["restore", "--confirm-token", "ctok_ffffffffffffffff", "--json"], env).status, 3)
  const ra = BakModel.parseRestore(runStub(["restore", "--confirm-token", rp.data.confirmToken, "--json"], env), "restore")
  assert.equal(ra.data.phase, "applied")
  const up = BakModel.parseRestore(runStub(["undo", "--dry-run", "--json"], env), "undo")
  assert.equal(up.data.targetSnapshotId, ra.data.safetySnapshotId)
  const ua = BakModel.parseRestore(runStub(["undo", "--confirm-token", up.data.confirmToken, "--json"], env), "undo")
  assert.equal(ua.data.phase, "applied")

  // Attached --label= and --path= work with leading-hyphen values in stub
  const sHyphen = BakModel.parseSnap(runStub(["snap", "--label=-hotfix", "--json"], env))
  assert.equal(sHyphen.ok, true)
  const listHyphen = BakModel.parseList(runStub(["list", "--limit", "1", "--json"], env), 1)
  assert.equal(listHyphen.data.snapshots[0].label, "-hotfix")
  const diffHyphen = BakModel.parseDiff(runStub(["diff", "--path=-weird.json", "--json"], env))
  assert.equal(diffHyphen.ok, true)
  const prevHyphen = BakModel.parseRestore(runStub(["restore", "--path=-weird.json", "--dry-run", "--json"], env), "restore")
  assert.equal(prevHyphen.ok, true)
} finally {
  fs.rmSync(tmpDir, { recursive: true, force: true })
}

console.log("PASS: BakParsers.js + BakPresenters.js + bak-stub fixture contract tests (13 suites)")
