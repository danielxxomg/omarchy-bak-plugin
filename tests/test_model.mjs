import assert from "node:assert/strict"
import fs from "node:fs"
import path from "node:path"
import vm from "node:vm"
import { execFileSync } from "node:child_process"
import { fileURLToPath } from "node:url"

const __dirname = path.dirname(fileURLToPath(import.meta.url))
const ROOT = path.resolve(__dirname, "..")
const STUB = path.join(__dirname, "bak-stub")

// Load QML `.pragma library` BakModel.js in a clean VM context (strip QML directive only).
const source = fs
  .readFileSync(path.join(ROOT, "BakModel.js"), "utf8")
  .replace(/^\.pragma library\s*\n/, "")
const ctx = vm.createContext({})
vm.runInContext(source, ctx, { filename: "BakModel.js" })
const BakModel = ctx

function readFixture(name) {
  return fs.readFileSync(path.join(__dirname, "fixtures", name), "utf8")
}

function runStub(args) {
  return execFileSync(STUB, args, { encoding: "utf8" })
}

// 1. status (default drifted, creds OFF)
const st = BakModel.parseStatus(runStub(["status", "--json"]))
assert.equal(st.ok, true)
assert.equal(st.data.state, "drifted")
assert.equal(st.data.driftedCount, 3)
assert.equal(st.data.schedulerStale, false)
assert.equal(st.data.includeCredentials, false)
assert.equal(st.data.storeMode, "0700")
assert.equal(BakModel.barLabel(false, st.data.state, st.data.driftedCount, false, false), "bak 3")
assert.equal(BakModel.barLabel(false, st.data.state, st.data.driftedCount, false, true), "3")

// 2. status (creds ON + stale)
const stCreds = BakModel.parseStatus(readFixture("status-creds-on.json"))
assert.equal(stCreds.ok, true)
assert.equal(stCreds.data.includeCredentials, true)
assert.equal(stCreds.data.includeCredentialsEnabledAt, "2026-12-25T04:10:00Z")
const stStale = BakModel.parseStatus(readFixture("status-stale.json"))
assert.equal(stStale.ok, true)
assert.equal(stStale.data.schedulerStale, true)
assert.equal(BakModel.barLabel(false, stStale.data.state, stStale.data.driftedCount, true, true), "!")
assert.equal(BakModel.barLabel(true, "unavailable", 0, false, false), "bak ?")

// 2b. degraded state summary and bar labels (horizontal + vertical)
const degradedRaw = JSON.parse(readFixture("status.json"))
degradedRaw.data.state = "degraded"
degradedRaw.data.drifted_count = 0
const stDegraded = BakModel.parseStatus(JSON.stringify(degradedRaw))
assert.equal(stDegraded.ok, true)
assert.equal(stDegraded.data.state, "degraded")
assert.equal(
  BakModel.statusSummary({ bakMissing: false, repoState: stDegraded.data.state, driftedCount: 0 }),
  "degraded"
)
assert.equal(BakModel.barLabel(false, stDegraded.data.state, 0, false, false), "bak !")
assert.equal(BakModel.barLabel(false, stDegraded.data.state, 0, false, true), "!")

// 3. list
const list = BakModel.parseList(runStub(["list", "--limit", "10", "--json"]), 10)
assert.equal(list.ok, true)
assert.equal(list.data.snapshots.length, 2)
assert.equal(list.data.snapshots[1].label, "before-mcp-update")
assert.equal(list.data.nextCursor, "cur_20261225T030000Z_11223344")

// 4. snap
const snap = BakModel.parseSnap(runStub(["snap", "--reason", "manual", "--if-changed", "--json"]))
assert.equal(snap.ok, true)
assert.equal(snap.data.created, true)
assert.equal(snap.data.snapshotId, "snap_20261225T041812Z_a1b2c3d4")

// 5. diff (credential file must stay redacted)
const diff = BakModel.parseDiff(runStub(["diff", "--max-lines", "80", "--json"]))
assert.equal(diff.ok, true)
const authEntry = diff.data.files.find((f) => f.path === ".codex/auth.json")
assert.ok(authEntry, "expected .codex/auth.json in diff fixture")
assert.equal(authEntry.redacted, true)
assert.equal(authEntry.hunk, "[REDACTED: credential file]")

// Even if a malicious response omits redacted=true on skipped_credential, model forces marker.
const forgedDiff = JSON.parse(readFixture("diff.json"))
forgedDiff.data.files[4].redacted = false
forgedDiff.data.files[4].hunk = "FAKE_LEAK_SHOULD_BE_DROPPED"
const parsedForged = BakModel.parseDiff(JSON.stringify(forgedDiff))
assert.equal(parsedForged.data.files[4].hunk, "[REDACTED: credential file]")

// 6. undo two-phase preview + apply
const preview = BakModel.parseRestoreOrUndo(runStub(["undo", "--dry-run", "--json"]), "undo")
assert.equal(preview.ok, true)
assert.equal(preview.data.phase, "preview")
assert.match(preview.data.confirmToken, /^ctok_/)
assert.equal(preview.data.skippedCredentialCount, 1)

const applied = BakModel.parseRestoreOrUndo(
  runStub(["undo", "--confirm-token", preview.data.confirmToken, "--json"]),
  "undo"
)
assert.equal(applied.ok, true)
assert.equal(applied.data.phase, "applied")
assert.equal(applied.data.restoredCount, 2)
assert.equal(applied.data.safetySnapshotId, "snap_20261225T042500Z_7a6b5c4d")

// Reject malformed confirm token
const badToken = JSON.parse(readFixture("restore-preview.json"))
badToken.command = "undo"
badToken.data.confirm_token = "not-a-valid-token"
const badPreview = BakModel.parseRestoreOrUndo(JSON.stringify(badToken), "undo")
assert.equal(badPreview.ok, false)
assert.equal(badPreview.error.code, "INVALID_CONFIRM_TOKEN")

// 7. doctor
const doc = BakModel.parseDoctor(runStub(["doctor", "--json"]))
assert.equal(doc.ok, true)
assert.equal(doc.data.healthy, true)
assert.equal(doc.data.v1DetectedReadOnly, true)
assert.equal(doc.data.accountStoreExcluded, true)
assert.equal(doc.data.skippedSymlinkCount, 9)

// 8. error envelope & bounds
const err = BakModel.parseEnvelope(readFixture("envelope.json"), "restore")
assert.equal(err.ok, false)
assert.equal(err.error.code, "DRIFT_CONFLICT")
assert.equal(err.error.retryable, true)

const huge = BakModel.parseStatus("x".repeat(BakModel.MAX_JSON_BYTES + 10))
assert.equal(huge.ok, false)
assert.equal(huge.error.code, "RESPONSE_TOO_LARGE")

const wrongVer = BakModel.parseStatus(JSON.stringify({ schema_version: 2, ok: true, command: "status", data: {} }))
assert.equal(wrongVer.ok, false)
assert.equal(wrongVer.error.code, "SCHEMA_MISMATCH")

// 9. IPC payload exposes zero tokens/secrets/paths and preserves JSON key "state"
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
    undoPreview: { confirmToken: "ctok_secret_must_never_leak" }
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
  "state"
])
assert.equal(JSON.stringify(ipcJson).includes("ctok_"), false)

console.log("PASS: BakModel.js + bak-stub fixture contract tests (9 suites)")
