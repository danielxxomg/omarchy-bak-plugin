.pragma library

var MAX_JSON_BYTES = 131072
var MAX_ERROR_CHARS = 240
var MAX_LIST_ITEMS = 10
var MAX_DIFF_FILES = 50
var MAX_DIFF_LINES = 80
var MAX_DOCTOR_CHECKS = 20
var REDACTED_MARKER = "[REDACTED: credential file]"

function clipText(value, maxChars) {
  var limit = maxChars > 0 ? maxChars : MAX_ERROR_CHARS
  var text = String(value === undefined || value === null ? "" : value)
  text = text.replace(/[\r\n\t]+/g, " ").replace(/\s+/g, " ").trim()
  if (text.length <= limit) return text
  return text.slice(0, Math.max(0, limit - 3)) + "..."
}

function clipMultiline(value, maxLines, maxChars) {
  var text = String(value === undefined || value === null ? "" : value)
  var lines = text.split(/\r?\n/)
  var lineLimit = maxLines > 0 ? maxLines : MAX_DIFF_LINES
  var clipped = false
  if (lines.length > lineLimit) {
    lines = lines.slice(0, lineLimit)
    clipped = true
  }
  var joined = lines.join("\n")
  var charLimit = maxChars > 0 ? maxChars : 4096
  if (joined.length > charLimit) {
    joined = joined.slice(0, Math.max(0, charLimit - 3)) + "..."
    clipped = true
  }
  return { text: joined, clipped: clipped }
}

function isPlainObject(value) {
  return value !== null && typeof value === "object" && !Array.isArray(value)
}

function parseEnvelope(rawText, expectedCommand) {
  var raw = String(rawText || "")
  if (!raw.trim()) {
    return {
      ok: false,
      data: null,
      warnings: [],
      error: { code: "EMPTY_OUTPUT", message: "bak returned empty output", retryable: true, hint: "" }
    }
  }
  if (raw.length > MAX_JSON_BYTES) {
    return {
      ok: false,
      data: null,
      warnings: [],
      error: { code: "RESPONSE_TOO_LARGE", message: "bak JSON response exceeded safety limit", retryable: false, hint: "" }
    }
  }

  var parsed
  try {
    parsed = JSON.parse(raw)
  } catch (err) {
    return {
      ok: false,
      data: null,
      warnings: [],
      error: { code: "INVALID_JSON", message: "failed to parse bak JSON response", retryable: false, hint: "" }
    }
  }

  if (!isPlainObject(parsed) || parsed.schema_version !== 1 || typeof parsed.ok !== "boolean") {
    return {
      ok: false,
      data: null,
      warnings: [],
      error: { code: "SCHEMA_MISMATCH", message: "unsupported bak JSON schema version", retryable: false, hint: "" }
    }
  }

  if (expectedCommand && parsed.command && parsed.command !== expectedCommand) {
    return {
      ok: false,
      data: null,
      warnings: [],
      error: { code: "COMMAND_MISMATCH", message: "unexpected bak command response", retryable: false, hint: "" }
    }
  }

  var warnings = []
  if (Array.isArray(parsed.warnings)) {
    for (var i = 0; i < Math.min(parsed.warnings.length, 10); i++) {
      warnings.push(clipText(parsed.warnings[i], MAX_ERROR_CHARS))
    }
  }

  if (!parsed.ok) {
    var errObj = isPlainObject(parsed.error) ? parsed.error : {}
    return {
      ok: false,
      data: null,
      warnings: warnings,
      error: {
        code: clipText(errObj.code || "CLI_ERROR", 48),
        message: clipText(errObj.message || "bak command failed", MAX_ERROR_CHARS),
        retryable: errObj.retryable === true,
        hint: clipText(errObj.hint || "", MAX_ERROR_CHARS)
      }
    }
  }

  if (!isPlainObject(parsed.data)) {
    return {
      ok: false,
      data: null,
      warnings: warnings,
      error: { code: "INVALID_DATA", message: "bak response missing data object", retryable: false, hint: "" }
    }
  }

  return { ok: true, data: parsed.data, warnings: warnings, error: null }
}

function normalizeSnapshot(entry) {
  if (!isPlainObject(entry)) return null
  var id = clipText(entry.id || "", 96)
  if (!id) return null
  var agents = []
  if (Array.isArray(entry.agents)) {
    for (var i = 0; i < Math.min(entry.agents.length, 12); i++) {
      agents.push(clipText(entry.agents[i], 32))
    }
  }
  return {
    id: id,
    createdAt: clipText(entry.created_at || "", 40),
    reason: clipText(entry.reason || "manual", 24),
    label: entry.label === null || entry.label === undefined ? "" : clipText(entry.label, 80),
    agents: agents,
    fileCount: Number.isFinite(Number(entry.file_count)) ? Math.max(0, Math.round(Number(entry.file_count))) : 0,
    dedupBytes: Number.isFinite(Number(entry.dedup_bytes)) ? Math.max(0, Math.round(Number(entry.dedup_bytes))) : 0,
    containsCredentials: entry.contains_credentials === true,
    containsRotatingAuth: entry.contains_rotating_auth === true
  }
}

function parseStatus(rawText) {
  var env = parseEnvelope(rawText, "status")
  if (!env.ok) return env
  var data = env.data
  var scheduler = isPlainObject(data.scheduler) ? data.scheduler : {}
  var security = isPlainObject(data.security) ? data.security : {}
  var lastSnap = normalizeSnapshot(data.last_snapshot)
  var rawState = String(data.state || "unknown")
  var allowedStates = { clean: true, drifted: true, degraded: true, error: true, uninitialized: true, unavailable: true }
  var state = allowedStates[rawState] ? rawState : "unknown"
  var driftedCount = Number.isFinite(Number(data.drifted_count))
    ? Math.max(0, Math.round(Number(data.drifted_count)))
    : 0
  var agents = []
  if (Array.isArray(data.tracked_agents)) {
    for (var i = 0; i < Math.min(data.tracked_agents.length, 16); i++) {
      agents.push(clipText(data.tracked_agents[i], 32))
    }
  }
  return {
    ok: true,
    warnings: env.warnings,
    error: null,
    data: {
      state: state,
      trackedAgents: agents,
      driftedCount: driftedCount,
      lastSnapshot: lastSnap,
      schedulerInstalled: scheduler.installed === true,
      schedulerBackend: clipText(scheduler.backend || "", 32),
      schedulerIntervalSeconds: Number.isFinite(Number(scheduler.interval_seconds))
        ? Math.max(0, Math.round(Number(scheduler.interval_seconds)))
        : 0,
      schedulerLastRunAt: scheduler.last_run_at ? clipText(scheduler.last_run_at, 40) : "",
      schedulerStale: scheduler.stale === true,
      includeCredentials: security.include_credentials === true,
      includeCredentialsEnabledAt: security.include_credentials_enabled_at
        ? clipText(security.include_credentials_enabled_at, 40)
        : "",
      storeMode: clipText(security.store_mode || "", 24)
    }
  }
}

function parseList(rawText, maxItems) {
  var env = parseEnvelope(rawText, "list")
  if (!env.ok) return env
  var cap = maxItems > 0 ? Math.min(maxItems, 50) : MAX_LIST_ITEMS
  var snapshots = []
  var rawList = Array.isArray(env.data.snapshots) ? env.data.snapshots : []
  for (var i = 0; i < Math.min(rawList.length, cap); i++) {
    var snap = normalizeSnapshot(rawList[i])
    if (snap) snapshots.push(snap)
  }
  return {
    ok: true,
    warnings: env.warnings,
    error: null,
    data: {
      snapshots: snapshots,
      nextCursor: env.data.next_cursor ? clipText(env.data.next_cursor, 96) : ""
    }
  }
}

function parseSnap(rawText) {
  var env = parseEnvelope(rawText, "snap")
  if (!env.ok) return env
  var d = env.data
  return {
    ok: true,
    warnings: env.warnings,
    error: null,
    data: {
      created: d.created === true,
      reason: clipText(d.reason || "manual", 24),
      snapshotId: clipText(d.snapshot_id || "", 96),
      containsCredentials: d.contains_credentials === true,
      skippedCount: Number.isFinite(Number(d.skipped_count)) ? Math.max(0, Math.round(Number(d.skipped_count))) : 0,
      dedupBytes: Number.isFinite(Number(d.dedup_bytes)) ? Math.max(0, Math.round(Number(d.dedup_bytes))) : 0
    }
  }
}

function parseDiff(rawText) {
  var env = parseEnvelope(rawText, "diff")
  if (!env.ok) return env
  var d = env.data
  var files = []
  var rawFiles = Array.isArray(d.files) ? d.files : []
  var truncated = d.truncated === true || rawFiles.length > MAX_DIFF_FILES
  for (var i = 0; i < Math.min(rawFiles.length, MAX_DIFF_FILES); i++) {
    var item = rawFiles[i]
    if (!isPlainObject(item)) continue
    var status = clipText(item.status || "modified", 24)
    var isRedacted = item.redacted === true || status === "skipped_credential"
    var hunkText = ""
    if (isRedacted) {
      hunkText = REDACTED_MARKER
    } else if (item.hunk !== null && item.hunk !== undefined) {
      var clippedHunk = clipMultiline(item.hunk, MAX_DIFF_LINES, 2048)
      hunkText = clippedHunk.text
      if (clippedHunk.clipped) truncated = true
    }
    files.push({
      path: clipText(item.path || "", 180),
      agent: clipText(item.agent || "", 32),
      status: status,
      binary: item.binary === true,
      redacted: isRedacted,
      linesAdded: Number.isFinite(Number(item.lines_added)) ? Math.max(0, Math.round(Number(item.lines_added))) : 0,
      linesRemoved: Number.isFinite(Number(item.lines_removed)) ? Math.max(0, Math.round(Number(item.lines_removed))) : 0,
      hunk: hunkText
    })
  }
  return {
    ok: true,
    warnings: env.warnings,
    error: null,
    data: {
      fromId: clipText(d.from || "", 96),
      toRef: clipText(d.to || "live", 96),
      statOnly: d.stat_only === true,
      truncated: truncated,
      files: files
    }
  }
}

function parseRestoreOrUndo(rawText, expectedCommand) {
  var env = parseEnvelope(rawText, expectedCommand)
  if (!env.ok) return env
  var d = env.data
  var phase = d.phase === "applied" ? "applied" : "preview"
  var files = []
  var rawFiles = Array.isArray(d.files) ? d.files : []
  for (var i = 0; i < Math.min(rawFiles.length, MAX_DIFF_FILES); i++) {
    var entry = rawFiles[i]
    if (!isPlainObject(entry)) continue
    files.push({
      path: clipText(entry.path || "", 180),
      action: clipText(entry.action || "restore", 24),
      isCredential: entry.is_credential === true
    })
  }
  var warnings = env.warnings.slice()
  if (Array.isArray(d.warnings)) {
    for (var j = 0; j < Math.min(d.warnings.length, 10); j++) {
      var msg = clipText(d.warnings[j], MAX_ERROR_CHARS)
      if (warnings.indexOf(msg) === -1) warnings.push(msg)
    }
  }
  var token = phase === "preview" && d.confirm_token ? clipText(d.confirm_token, 80) : ""
  if (phase === "preview" && token && !/^ctok_[A-Za-z0-9_-]{8,64}$/.test(token)) {
    return {
      ok: false,
      data: null,
      warnings: warnings,
      error: { code: "INVALID_CONFIRM_TOKEN", message: "bak returned an invalid restore confirm token", retryable: true, hint: "" }
    }
  }
  return {
    ok: true,
    warnings: warnings,
    error: null,
    data: {
      phase: phase,
      targetSnapshotId: clipText(d.target_snapshot_id || "", 96),
      confirmToken: token,
      expiresAt: d.expires_at ? clipText(d.expires_at, 40) : "",
      safetySnapshotId: d.safety_snapshot_id ? clipText(d.safety_snapshot_id, 96) : "",
      restoredCount: Number.isFinite(Number(d.restored_count)) ? Math.max(0, Math.round(Number(d.restored_count))) : 0,
      skippedCredentialCount: Number.isFinite(Number(d.skipped_credential_count))
        ? Math.max(0, Math.round(Number(d.skipped_credential_count)))
        : 0,
      files: files,
      warnings: warnings
    }
  }
}

function parseDoctor(rawText) {
  var env = parseEnvelope(rawText, "doctor")
  if (!env.ok) return env
  var d = env.data
  var checks = []
  var rawChecks = Array.isArray(d.checks) ? d.checks : []
  for (var i = 0; i < Math.min(rawChecks.length, MAX_DOCTOR_CHECKS); i++) {
    var c = rawChecks[i]
    if (!isPlainObject(c)) continue
    checks.push({
      id: clipText(c.id || "", 48),
      status: clipText(c.status || "warn", 16),
      message: clipText(c.message || "", MAX_ERROR_CHARS),
      hint: c.hint ? clipText(c.hint, MAX_ERROR_CHARS) : ""
    })
  }
  var broken = []
  var rawBroken = Array.isArray(d.broken_symlinks) ? d.broken_symlinks : []
  for (var j = 0; j < Math.min(rawBroken.length, 10); j++) {
    var b = rawBroken[j]
    if (!isPlainObject(b)) continue
    broken.push({
      path: clipText(b.path || "", 180),
      agent: clipText(b.agent || "", 32),
      reason: clipText(b.reason || "", 120)
    })
  }
  var exclusions = isPlainObject(d.omarchy_exclusions) ? d.omarchy_exclusions : {}
  return {
    ok: true,
    warnings: env.warnings,
    error: null,
    data: {
      healthy: d.healthy === true,
      checks: checks,
      v1DetectedReadOnly: d.v1_detected_read_only === true,
      omarchyDetected: exclusions.detected === true,
      skippedSymlinkCount: Number.isFinite(Number(exclusions.skipped_symlink_count))
        ? Math.max(0, Math.round(Number(exclusions.skipped_symlink_count)))
        : 0,
      accountStoreExcluded: exclusions.account_store_excluded === true,
      brokenSymlinks: broken,
      includeCredentials: d.include_credentials === true,
      includeCredentialsEnabledAt: d.include_credentials_enabled_at
        ? clipText(d.include_credentials_enabled_at, 40)
        : ""
    }
  }
}

function formatBytes(bytes) {
  var value = Number(bytes)
  if (!Number.isFinite(value) || value < 0) return "0 B"
  if (value < 1024) return Math.round(value) + " B"
  if (value < 1024 * 1024) return (value / 1024).toFixed(1) + " KiB"
  return (value / (1024 * 1024)).toFixed(2) + " MiB"
}

function shortTimestamp(iso) {
  var s = String(iso || "")
  var match = s.match(/^(\d{4}-\d{2}-\d{2})T(\d{2}:\d{2})/)
  if (!match) return clipText(s, 20)
  return match[1] + " " + match[2] + "Z"
}

function statusSummary(status) {
  if (!status || status.bakMissing) return "bak missing"
  var repoState = status.repoState || ""
  if (repoState === "clean") return "clean"
  if (repoState === "drifted") return status.driftedCount > 0 ? ("drifted (" + status.driftedCount + ")") : "drifted"
  if (repoState === "degraded") return "degraded"
  if (repoState === "uninitialized") return "uninitialized"
  if (repoState === "error") return "error"
  return clipText(repoState || "unknown", 24)
}

function barLabel(bakMissing, repoState, driftedCount, schedulerStale, vertical) {
  if (vertical) {
    if (bakMissing) return "!"
    if (schedulerStale) return "!"
    if (repoState === "degraded") return "!"
    if (repoState === "drifted") return driftedCount > 0 ? String(driftedCount) : "*"
    return "bak"
  }
  if (bakMissing) return "bak ?"
  if (repoState === "degraded") return "bak !"
  if (repoState === "drifted" && driftedCount > 0) return "bak " + driftedCount
  return "bak"
}

function ipcStatusPayload(serviceState) {
  return JSON.stringify({
    state: clipText(serviceState.repoState || "unknown", 24),
    driftedCount: Math.max(0, Math.round(Number(serviceState.driftedCount) || 0)),
    lastSnapshotId: serviceState.lastSnapshot && serviceState.lastSnapshot.id
      ? clipText(serviceState.lastSnapshot.id, 96)
      : "",
    schedulerStale: serviceState.schedulerStale === true,
    includeCredentials: serviceState.includeCredentials === true,
    bakMissing: serviceState.bakMissing === true,
    hasError: Boolean(serviceState.lastError)
  })
}
