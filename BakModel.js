.pragma library

var SCHEMA_VERSION = 1
var MAX_JSON_BYTES = 1048576
var MAX_ERROR_CHARS = 240
var MAX_LIST_ITEMS = 50
var MAX_DIFF_FILES = 50
var MAX_DIFF_LINES = 80
var MAX_HUNK_LINES = 200
var MAX_DOCTOR_CHECKS = 40
var MAX_DEBOUNCE_SECONDS = 86400
var MAX_LABEL_CHARS = 128
var CONFIRM_TOKEN_RE = /^ctok_[A-Za-z0-9_-]{8,64}$/
var REF_ID_RE = /^[A-Za-z0-9_.:-]{1,96}$/
var AGENT_ID_RE = /^[a-z0-9][a-z0-9_-]{0,31}$/
var REDACTED_PLACEHOLDER = "[REDACTED: credential file]"
var REDACTED_MARKER = REDACTED_PLACEHOLDER

var BUILTIN_AGENTS = [
  "antigravity",
  "gemini",
  "claude",
  "codex",
  "opencode",
  "agents",
  "pi",
  "cursor",
  "windsurf",
  "kilocode",
  "cline",
  "roocode",
  "kiro",
  "omarchy",
  "bak"
]

var VALID_SCHEDULE_INTERVALS = ["5m", "15m", "30m", "1h"]

// Verified against bak-cli crates/bak-cli/src/ops.rs and crates/bak-cas/src/config_io.rs.
var VALID_SYMLINK_POLICIES = [
  "platform-default",
  "preserve-relative",
  "copy-content",
  "skip"
]

var ALLOWED_REPO_STATES = {
  clean: true,
  drifted: true,
  degraded: true,
  error: true,
  uninitialized: true,
  unavailable: true
}

var BROWSER_DIRS = [
  "google-chrome",
  "chromium",
  "chrome",
  "brave-browser",
  "microsoft-edge",
  "firefox",
  "mozilla",
  "safari",
  "antigravity"
]

var BROWSER_SECRET_FILES = {
  "cookies": true,
  "cookies-journal": true,
  "cookies.sqlite": true,
  "cookies.sqlite-wal": true,
  "cookies.sqlite-shm": true,
  "login data": true,
  "login data-journal": true,
  "login data for account": true,
  "logins.json": true,
  "key4.db": true,
  "key3.db": true,
  "web data": true
}

var EXACT_CREDENTIAL_FILES = {
  ".credentials.json": true,
  "oauth_creds.json": true,
  "mcp-auth.json": true,
  "mcp_oauth_tokens.json": true,
  "plugin-secrets.json": true,
  "settings_cache.json": true,
  "google_accounts.json": true,
  "account.json": true,
  "credential-user-scope": true
}

function clipText(value, maxChars) {
  const limit = maxChars > 0 ? maxChars : MAX_ERROR_CHARS
  let text = String(value === undefined || value === null ? "" : value)
  text = text.replace(/[\r\n\t]+/g, " ").replace(/[\x00-\x1f\x7f]+/g, "").replace(/\s+/g, " ").trim()
  if (text.length <= limit) return text
  return text.slice(0, Math.max(0, limit - 3)) + "..."
}

function clipMultiline(value, maxLines, maxChars) {
  const text = String(value === undefined || value === null ? "" : value)
  let lines = text.split(/\r?\n/)
  const lineLimit = maxLines > 0 ? maxLines : MAX_DIFF_LINES
  let clipped = false
  if (lines.length > lineLimit) {
    lines = lines.slice(0, lineLimit)
    clipped = true
  }
  let joined = lines.join("\n")
  const charLimit = maxChars > 0 ? maxChars : 4096
  if (joined.length > charLimit) {
    joined = joined.slice(0, Math.max(0, charLimit - 3)) + "..."
    clipped = true
  }
  return { text: joined, clipped: clipped }
}

function isPlainObject(value) {
  return value !== null && typeof value === "object" && !Array.isArray(value)
}

function nonNegativeInt(value) {
  const n = Number(value)
  return Number.isFinite(n) ? Math.max(0, Math.round(n)) : 0
}

function validConfirmToken(token) {
  return typeof token === "string" && CONFIRM_TOKEN_RE.test(token)
}

function validRefId(ref) {
  return typeof ref === "string" && REF_ID_RE.test(ref)
}

function validAgentId(agent) {
  return typeof agent === "string" && AGENT_ID_RE.test(agent)
}

function sanitizeLabel(label) {
  if (label === undefined || label === null) return ""
  let cleaned = String(label).replace(/[\x00-\x1f\x7f]+/g, "").trim()
  if (!cleaned) return ""
  if (cleaned.length > MAX_LABEL_CHARS) cleaned = cleaned.slice(0, MAX_LABEL_CHARS).trim()
  return cleaned
}

function validRelPath(path) {
  if (typeof path !== "string") return false
  if (!path || path.length > 512) return false
  if (/[\x00-\x1f\x7f]/.test(path)) return false
  if (path.charAt(0) === "/" || path.charAt(0) === "\\") return false
  if (/^[A-Za-z]:/.test(path)) return false
  const parts = path.split(/[\/\\]/)
  for (let i = 0; i < parts.length; i++) {
    const seg = parts[i]
    if (!seg || seg === "." || seg === "..") return false
  }
  return true
}

function hasExtension(file, ext) {
  const dot = file.lastIndexOf(".")
  return dot > 0 && file.slice(dot + 1) === ext
}

function hasDirPrefix(folded, dir) {
  let start = 0
  while (start <= folded.length - dir.length) {
    const pos = folded.indexOf(dir, start)
    if (pos === -1) return false
    const startsOk = pos === 0 || folded.charAt(pos - 1) === "/"
    const endsOk = folded.charAt(pos + dir.length) === "/"
    if (startsOk && endsOk) return true
    start = pos + 1
  }
  return false
}

function hasPathSegment(folded, seg) {
  const parts = folded.split("/")
  for (let i = 0; i < parts.length; i++) {
    if (parts[i] === seg) return true
  }
  return false
}

// Mirrors crates/bak-core/src/policy.rs Tier 0 and Tier 1 path classification.
function isCredentialPath(path) {
  if (typeof path !== "string" || !path) return false
  const folded = path.replace(/\\/g, "/").toLowerCase().replace(/^\/+/, "")
  const slash = folded.lastIndexOf("/")
  const file = slash === -1 ? folded : folded.slice(slash + 1)

  if (hasDirPrefix(folded, ".local/state/omarchy/agent-accounts")) return true
  if (hasDirPrefix(folded, ".local/state/omarchy/agents/accounts")) return true
  if (hasDirPrefix(folded, ".config/omarchy/credentials")) return true
  if (folded.startsWith(".ssh/id_") || folded.indexOf("/.ssh/id_") !== -1) return true
  if (hasExtension(file, "pem") || hasExtension(file, "p12") || hasExtension(file, "pfx")) return true
  if (folded === "library/keychains/login.keychain-db" || folded.endsWith("/library/keychains/login.keychain-db")) return true
  if (hasExtension(file, "agekey")) return true
  if (folded.startsWith("bak/v2/identity") || folded.indexOf("/bak/v2/identity") !== -1) return true

  let inBrowser = false
  for (let i = 0; i < BROWSER_DIRS.length; i++) {
    if (hasPathSegment(folded, BROWSER_DIRS[i])) {
      inBrowser = true
      break
    }
  }
  if (inBrowser && BROWSER_SECRET_FILES[file]) return true

  if (hasDirPrefix(folded, ".config/opencode/secrets") || hasDirPrefix(folded, "opencode/secrets")) return true
  if (hasPathSegment(folded, "mcp-oauth")) return true
  if (EXACT_CREDENTIAL_FILES[file]) return true
  if (file === "auth.json" || file.startsWith("auth.json.")) return true
  if (file.startsWith(".claude-") && hasExtension(file, "json")) return true
  if (file === ".env" || file.startsWith(".env.")) return true

  return false
}

function failEnvelope(code, message, retryable, hint, command, warnings, rawError) {
  return {
    ok: false,
    command: command ? clipText(command, 32) : "",
    data: null,
    warnings: Array.isArray(warnings) ? warnings : [],
    error: {
      code: clipText(code || "CLI_ERROR", 48),
      message: clipText(message || "bak command failed", MAX_ERROR_CHARS),
      hint: clipText(hint || "", MAX_ERROR_CHARS),
      retryable: retryable === true
    },
    rawError: clipText(rawError || message || "", MAX_ERROR_CHARS)
  }
}

function utf8ByteLength(value, maxBytes) {
  const s = String(value === undefined || value === null ? "" : value)
  const limit = Number.isFinite(Number(maxBytes)) && Number(maxBytes) >= 0 ? Number(maxBytes) : Infinity
  let bytes = 0
  for (let i = 0; i < s.length; i++) {
    const code = s.charCodeAt(i)
    if (code < 0x80) {
      bytes += 1
    } else if (code < 0x800) {
      bytes += 2
    } else if (code >= 0xd800 && code <= 0xdbff) {
      const next = i + 1 < s.length ? s.charCodeAt(i + 1) : 0
      if (next >= 0xdc00 && next <= 0xdfff) {
        bytes += 4
        i += 1
      } else {
        bytes += 3
      }
    } else {
      bytes += 3
    }
    if (bytes > limit) return bytes
  }
  return bytes
}

function parseEnvelope(rawText, expectedCommand) {
  const raw = String(rawText === undefined || rawText === null ? "" : rawText)
  if (!raw.trim()) {
    return failEnvelope("EMPTY_OUTPUT", "bak returned empty output", true, "", expectedCommand || "", [], "")
  }
  if (utf8ByteLength(raw, MAX_JSON_BYTES) > MAX_JSON_BYTES) {
    const hint = expectedCommand === "diff"
      ? "Use stat mode or filter by path to narrow large diffs."
      : "Narrow the query or run the bak command in a terminal."
    return failEnvelope(
      "RESPONSE_TOO_LARGE",
      "bak JSON response exceeded " + formatBytes(MAX_JSON_BYTES) + " safety limit",
      false,
      hint,
      expectedCommand || "",
      [],
      ""
    )
  }

  let parsed
  try {
    parsed = JSON.parse(raw)
  } catch (err) {
    return failEnvelope("INVALID_JSON", "failed to parse bak JSON response", false, "", expectedCommand || "", [], raw)
  }

  if (!isPlainObject(parsed) || parsed.schema_version !== SCHEMA_VERSION || typeof parsed.ok !== "boolean") {
    return failEnvelope("SCHEMA_MISMATCH", "unsupported bak JSON schema version", false, "", "", [], raw)
  }

  const cmd = parsed.command ? clipText(parsed.command, 32) : ""
  if (expectedCommand && cmd && cmd !== expectedCommand) {
    return failEnvelope("COMMAND_MISMATCH", "unexpected bak command response", false, "", cmd, [], "")
  }

  const warnings = []
  if (Array.isArray(parsed.warnings)) {
    for (let i = 0; i < Math.min(parsed.warnings.length, 10); i++) {
      warnings.push(clipText(parsed.warnings[i], MAX_ERROR_CHARS))
    }
  }

  if (!parsed.ok) {
    const errObj = isPlainObject(parsed.error) ? parsed.error : {}
    const msg = errObj.message || "bak command failed"
    return failEnvelope(
      errObj.code || "CLI_ERROR",
      msg,
      errObj.retryable === true,
      errObj.hint || "",
      cmd,
      warnings,
      msg
    )
  }

  if (!isPlainObject(parsed.data)) {
    return failEnvelope("INVALID_DATA", "bak response missing data object", false, "", cmd, warnings, "")
  }

  return { ok: true, command: cmd, data: parsed.data, warnings: warnings, error: null, rawError: "" }
}

function normalizeSnapshot(entry) {
  if (!isPlainObject(entry)) return null
  const id = clipText(entry.id || "", 96)
  if (!id) return null
  const agents = []
  if (Array.isArray(entry.agents)) {
    for (let i = 0; i < Math.min(entry.agents.length, 16); i++) {
      const a = clipText(entry.agents[i], 32)
      if (a) agents.push(a)
    }
  }
  return {
    id: id,
    createdAt: clipText(entry.created_at || "", 40),
    reason: clipText(entry.reason || "manual", 24),
    label: entry.label === null || entry.label === undefined ? "" : clipText(entry.label, MAX_LABEL_CHARS),
    agents: agents,
    fileCount: nonNegativeInt(entry.file_count),
    dedupBytes: nonNegativeInt(entry.dedup_bytes),
    containsCredentials: entry.contains_credentials === true,
    containsRotatingAuth: entry.contains_rotating_auth === true
  }
}

function parseStatus(rawText) {
  const env = parseEnvelope(rawText, "status")
  if (!env.ok) return env
  const data = env.data
  const scheduler = isPlainObject(data.scheduler) ? data.scheduler : {}
  const security = isPlainObject(data.security) ? data.security : {}
  const lastSnap = normalizeSnapshot(data.last_snapshot)
  const rawState = String(data.state || "unknown")
  const state = ALLOWED_REPO_STATES[rawState] ? rawState : "unknown"
  const driftedCount = nonNegativeInt(data.drifted_count)
  const agents = []
  if (Array.isArray(data.tracked_agents)) {
    for (let i = 0; i < Math.min(data.tracked_agents.length, 24); i++) {
      const a = clipText(data.tracked_agents[i], 32)
      if (a) agents.push(a)
    }
  }
  const schedObj = {
    installed: scheduler.installed === true,
    enabled: scheduler.enabled === true ? true : (scheduler.enabled === false ? false : null),
    backend: clipText(scheduler.backend || "", 32),
    intervalSeconds: nonNegativeInt(scheduler.interval_seconds),
    lastRunAt: scheduler.last_run_at ? clipText(scheduler.last_run_at, 40) : "",
    stale: scheduler.stale === true
  }
  const secObj = {
    includeCredentials: security.include_credentials === true,
    includeCredentialsEnabledAt: security.include_credentials_enabled_at
      ? clipText(security.include_credentials_enabled_at, 40)
      : "",
    storeMode: clipText(security.store_mode || "", 24)
  }
  return {
    ok: true,
    command: "status",
    warnings: env.warnings,
    error: null,
    rawError: "",
    data: {
      state: state,
      repoState: state,
      trackedAgents: agents,
      driftedCount: driftedCount,
      lastSnapshot: lastSnap,
      scheduler: schedObj,
      security: secObj,
      statusWarnings: env.warnings.slice(),
      schedulerInstalled: schedObj.installed,
      schedulerEnabled: schedObj.enabled,
      schedulerBackend: schedObj.backend,
      schedulerIntervalSeconds: schedObj.intervalSeconds,
      schedulerLastRunAt: schedObj.lastRunAt,
      schedulerStale: schedObj.stale,
      includeCredentials: secObj.includeCredentials,
      includeCredentialsEnabledAt: secObj.includeCredentialsEnabledAt,
      storeMode: secObj.storeMode
    }
  }
}

function parseList(rawText, maxItems) {
  const env = parseEnvelope(rawText, "list")
  if (!env.ok) return env
  const cap = maxItems > 0 ? Math.min(Math.round(Number(maxItems)), 200) : MAX_LIST_ITEMS
  const snapshots = []
  const rawList = Array.isArray(env.data.snapshots) ? env.data.snapshots : []
  for (let i = 0; i < Math.min(rawList.length, cap); i++) {
    const snap = normalizeSnapshot(rawList[i])
    if (snap) snapshots.push(snap)
  }
  const limit = Number.isFinite(Number(env.data.limit))
    ? Math.max(1, Math.min(200, Math.round(Number(env.data.limit))))
    : cap
  return {
    ok: true,
    command: "list",
    warnings: env.warnings,
    error: null,
    rawError: "",
    data: {
      limit: limit,
      snapshots: snapshots,
      nextCursor: env.data.next_cursor ? clipText(env.data.next_cursor, 96) : ""
    }
  }
}

function parseSnap(rawText) {
  const env = parseEnvelope(rawText, "snap")
  if (!env.ok) return env
  const d = env.data
  return {
    ok: true,
    command: "snap",
    warnings: env.warnings,
    error: null,
    rawError: "",
    data: {
      created: d.created === true,
      reason: clipText(d.reason || "manual", 24),
      snapshotId: d.snapshot_id ? clipText(d.snapshot_id, 96) : "",
      containsCredentials: d.contains_credentials === true,
      skippedCount: nonNegativeInt(d.skipped_count),
      dedupBytes: nonNegativeInt(d.dedup_bytes)
    }
  }
}

function parseDiff(rawText) {
  const env = parseEnvelope(rawText, "diff")
  if (!env.ok) return env
  const d = env.data
  const files = []
  const rawFiles = Array.isArray(d.files) ? d.files : []
  const maxLines = Number.isFinite(Number(d.max_lines))
    ? Math.max(1, Math.min(MAX_HUNK_LINES, Math.round(Number(d.max_lines))))
    : MAX_DIFF_LINES
  const statOnly = d.stat_only === true
  let truncated = d.truncated === true || rawFiles.length > MAX_DIFF_FILES
  const totalFileCount = rawFiles.length
  const filesTruncated = rawFiles.length > MAX_DIFF_FILES
  for (let i = 0; i < Math.min(rawFiles.length, MAX_DIFF_FILES); i++) {
    const item = rawFiles[i]
    if (!isPlainObject(item)) continue
    const filePath = clipText(item.path || "", 240)
    const status = clipText(item.status || "modified", 24)
    const isRedacted = item.redacted === true || status === "skipped_credential" || isCredentialPath(filePath)
    let hunkText = ""
    let linesAdded = 0
    let linesRemoved = 0
    let sizeBytes = null
    let sha256Prefix = null
    if (isRedacted) {
      hunkText = REDACTED_PLACEHOLDER
    } else {
      linesAdded = nonNegativeInt(item.lines_added)
      linesRemoved = nonNegativeInt(item.lines_removed)
      sizeBytes = item.size_bytes === null || item.size_bytes === undefined ? null : nonNegativeInt(item.size_bytes)
      sha256Prefix = item.sha256_prefix ? clipText(item.sha256_prefix, 24) : null
      if (!statOnly && item.hunk !== null && item.hunk !== undefined) {
        const clippedHunk = clipMultiline(item.hunk, maxLines, 4096)
        hunkText = clippedHunk.text
        if (clippedHunk.clipped) truncated = true
      }
    }
    files.push({
      path: filePath,
      agent: item.agent ? clipText(item.agent, 32) : "",
      status: status,
      binary: item.binary === true,
      redacted: isRedacted,
      sizeBytes: sizeBytes,
      sha256Prefix: sha256Prefix,
      hunk: hunkText,
      linesAdded: linesAdded,
      linesRemoved: linesRemoved
    })
  }
  const fromRef = d.from ? clipText(d.from, 96) : ""
  const toRef = d.to ? clipText(d.to, 96) : "live"
  return {
    ok: true,
    command: "diff",
    warnings: env.warnings,
    error: null,
    rawError: "",
    data: {
      from: fromRef,
      fromId: fromRef,
      to: toRef,
      toRef: toRef,
      statOnly: statOnly,
      maxLines: maxLines,
      truncated: truncated,
      totalFileCount: totalFileCount,
      filesTruncated: filesTruncated,
      files: files
    }
  }
}

function parseRestore(rawText, expectedCommand) {
  const env = parseEnvelope(rawText, expectedCommand || "")
  if (!env.ok) return env
  if (!expectedCommand && env.command !== "restore" && env.command !== "undo") {
    return failEnvelope("COMMAND_MISMATCH", "unexpected bak command response", false, "", env.command, env.warnings, "")
  }
  const d = env.data
  const phase = d.phase === "applied" ? "applied" : "preview"
  const files = []
  const rawFiles = Array.isArray(d.files) ? d.files : []
  const totalFileCount = rawFiles.length
  const filesTruncated = rawFiles.length > MAX_DIFF_FILES
  for (let i = 0; i < Math.min(rawFiles.length, MAX_DIFF_FILES); i++) {
    const entry = rawFiles[i]
    if (!isPlainObject(entry)) continue
    const filePath = clipText(entry.path || "", 240)
    files.push({
      path: filePath,
      action: clipText(entry.action || "restore", 24),
      isCredential: entry.is_credential === true || isCredentialPath(filePath)
    })
  }
  const warnings = env.warnings.slice()
  if (Array.isArray(d.warnings)) {
    for (let j = 0; j < Math.min(d.warnings.length, 10); j++) {
      const msg = clipText(d.warnings[j], MAX_ERROR_CHARS)
      if (warnings.indexOf(msg) === -1) warnings.push(msg)
    }
  }
  const token = phase === "preview" && d.confirm_token ? clipText(d.confirm_token, 80) : ""
  if (phase === "preview" && token && !validConfirmToken(token)) {
    return failEnvelope(
      "INVALID_CONFIRM_TOKEN",
      "bak returned an invalid restore confirm token",
      true,
      "Re-run preview to request a fresh token.",
      env.command,
      warnings,
      ""
    )
  }
  return {
    ok: true,
    command: env.command,
    warnings: warnings,
    error: null,
    rawError: "",
    data: {
      command: env.command,
      phase: phase,
      targetSnapshotId: clipText(d.target_snapshot_id || "", 96),
      confirmToken: token,
      expiresAt: d.expires_at ? clipText(d.expires_at, 40) : "",
      safetySnapshotId: d.safety_snapshot_id ? clipText(d.safety_snapshot_id, 96) : "",
      restoredCount: nonNegativeInt(d.restored_count),
      skippedCredentialCount: nonNegativeInt(d.skipped_credential_count),
      files: files,
      totalFileCount: totalFileCount,
      filesTruncated: filesTruncated,
      warnings: warnings
    }
  }
}

function parseRestoreOrUndo(rawText, expectedCommand) {
  return parseRestore(rawText, expectedCommand)
}

function parseDoctor(rawText) {
  const env = parseEnvelope(rawText, "doctor")
  if (!env.ok) return env
  const d = env.data
  const checks = []
  const rawChecks = Array.isArray(d.checks) ? d.checks : []
  for (let i = 0; i < Math.min(rawChecks.length, MAX_DOCTOR_CHECKS); i++) {
    const c = rawChecks[i]
    if (!isPlainObject(c)) continue
    const rawStatus = clipText(c.status || "warn", 16)
    const status = (rawStatus === "pass" || rawStatus === "warn" || rawStatus === "fail" || rawStatus === "skip")
      ? rawStatus
      : "warn"
    checks.push({
      id: clipText(c.id || "", 48),
      status: status,
      message: clipText(c.message || "", MAX_ERROR_CHARS),
      hint: c.hint ? clipText(c.hint, MAX_ERROR_CHARS) : ""
    })
  }
  const broken = []
  const rawBroken = Array.isArray(d.broken_symlinks) ? d.broken_symlinks : []
  for (let j = 0; j < Math.min(rawBroken.length, 25); j++) {
    const b = rawBroken[j]
    if (!isPlainObject(b)) continue
    broken.push({
      path: clipText(b.path || "", 240),
      agent: b.agent ? clipText(b.agent, 32) : "",
      reason: clipText(b.reason || "", 120)
    })
  }
  const exclusions = isPlainObject(d.omarchy_exclusions) ? d.omarchy_exclusions : {}
  const rules = []
  if (Array.isArray(exclusions.rules)) {
    for (let k = 0; k < Math.min(exclusions.rules.length, 24); k++) {
      const r = clipText(exclusions.rules[k], 120)
      if (r) rules.push(r)
    }
  }
  const omarchyObj = {
    detected: exclusions.detected === true,
    skippedSymlinkCount: nonNegativeInt(exclusions.skipped_symlink_count),
    accountStoreExcluded: exclusions.account_store_excluded === true,
    rules: rules
  }
  return {
    ok: true,
    command: "doctor",
    warnings: env.warnings,
    error: null,
    rawError: "",
    data: {
      healthy: d.healthy === true,
      checks: checks,
      v1DetectedReadOnly: d.v1_detected_read_only === true,
      omarchyExclusions: omarchyObj,
      omarchyDetected: omarchyObj.detected,
      skippedSymlinkCount: omarchyObj.skippedSymlinkCount,
      accountStoreExcluded: omarchyObj.accountStoreExcluded,
      brokenSymlinks: broken,
      includeCredentials: d.include_credentials === true,
      includeCredentialsEnabledAt: d.include_credentials_enabled_at
        ? clipText(d.include_credentials_enabled_at, 40)
        : ""
    }
  }
}

function parseConfig(rawText) {
  const env = parseEnvelope(rawText, "config")
  if (!env.ok) return env
  const d = env.data
  const rawPolicy = clipText(d.symlink_policy || "platform-default", 32)
  const symlinkPolicy = VALID_SYMLINK_POLICIES.indexOf(rawPolicy) !== -1 ? rawPolicy : "platform-default"
  const debounce = nonNegativeInt(d.debounce_seconds)
  const volatileDebounce = nonNegativeInt(d.volatile_debounce_seconds)
  return {
    ok: true,
    command: "config",
    warnings: env.warnings,
    error: null,
    rawError: "",
    data: {
      action: clipText(d.action || "show", 16),
      includeCredentials: d.include_credentials === true,
      includeCredentialsEnabledAt: d.include_credentials_enabled_at
        ? clipText(d.include_credentials_enabled_at, 40)
        : "",
      debounceSeconds: debounce > 0 ? Math.min(debounce, MAX_DEBOUNCE_SECONDS) : 60,
      volatileDebounceSeconds: volatileDebounce > 0 ? Math.min(volatileDebounce, MAX_DEBOUNCE_SECONDS) : 900,
      symlinkPolicy: symlinkPolicy,
      key: d.key ? clipText(d.key, 48) : "",
      value: d.value === null || d.value === undefined ? "" : clipText(d.value, 64)
    }
  }
}

function parseSchedule(rawText) {
  const env = parseEnvelope(rawText, "schedule")
  if (!env.ok) return env
  const d = env.data
  return {
    ok: true,
    command: "schedule",
    warnings: env.warnings,
    error: null,
    rawError: "",
    data: {
      action: clipText(d.action || "status", 16),
      profile: clipText(d.profile || "default", 32),
      backend: clipText(d.backend || "", 32),
      installed: d.installed === true,
      enabled: d.enabled === true ? true : (d.enabled === false ? false : null),
      intervalSeconds: nonNegativeInt(d.interval_seconds)
    }
  }
}

function parseHookStatus(rawText) {
  const env = parseEnvelope(rawText, "hook")
  if (!env.ok) return env
  const d = env.data
  const snippets = []
  const rawSnippets = Array.isArray(d.snippets) ? d.snippets : []
  for (let i = 0; i < Math.min(rawSnippets.length, 16); i++) {
    const s = rawSnippets[i]
    if (!isPlainObject(s)) continue
    const clippedSnippet = clipMultiline(s.snippet === undefined || s.snippet === null ? "" : s.snippet, 120, 4096)
    snippets.push({
      agent: clipText(s.agent || "", 32),
      targetPath: clipText(s.target_path || "", 240),
      snippet: clippedSnippet.text
    })
  }
  const debounce = nonNegativeInt(d.debounce_seconds)
  const volatileDebounce = nonNegativeInt(d.volatile_debounce_seconds)
  return {
    ok: true,
    command: "hook",
    warnings: env.warnings,
    error: null,
    rawError: "",
    data: {
      action: clipText(d.action || "status", 16),
      debounceSeconds: debounce > 0 ? Math.min(debounce, MAX_DEBOUNCE_SECONDS) : 60,
      volatileDebounceSeconds: volatileDebounce > 0 ? Math.min(volatileDebounce, MAX_DEBOUNCE_SECONDS) : 900,
      snippets: snippets
    }
  }
}

function formatBytes(bytes) {
  const value = Number(bytes)
  if (!Number.isFinite(value) || value < 0) return "0 B"
  if (value < 1024) return Math.round(value) + " B"
  if (value < 1024 * 1024) return (value / 1024).toFixed(1) + " KiB"
  return (value / (1024 * 1024)).toFixed(2) + " MiB"
}

function shortTimestamp(iso) {
  const s = String(iso || "").trim()
  if (!s) return ""
  const pad = function(n) { return n < 10 ? "0" + n : String(n) }
  const match = s.match(/^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})(?::\d{2}(?:\.\d+)?)?(Z|[+-]\d{2}:?\d{2})?$/i)
  if (!match) {
    const fallbackMs = Date.parse(s)
    if (!Number.isFinite(fallbackMs)) return clipText(s, 20)
    const dt = new Date(fallbackMs)
    return dt.getUTCFullYear() + "-" + pad(dt.getUTCMonth() + 1) + "-" + pad(dt.getUTCDate())
      + " " + pad(dt.getUTCHours()) + ":" + pad(dt.getUTCMinutes()) + " UTC"
  }
  const month = Number(match[2])
  const day = Number(match[3])
  const hour = Number(match[4])
  const minute = Number(match[5])
  if (month < 1 || month > 12 || day < 1 || day > 31 || hour > 23 || minute > 59) return clipText(s, 20)
  const tz = match[6] || ""
  if (!tz) {
    return match[1] + "-" + match[2] + "-" + match[3] + " " + match[4] + ":" + match[5]
  }
  const normIso = tz.indexOf(":") === -1 && tz.length === 5
    ? s.slice(0, s.length - 2) + ":" + s.slice(s.length - 2)
    : s
  const parsedMs = Date.parse(normIso)
  if (!Number.isFinite(parsedMs)) return clipText(s, 20)
  const localDt = new Date(parsedMs)
  return localDt.getFullYear() + "-" + pad(localDt.getMonth() + 1) + "-" + pad(localDt.getDate())
    + " " + pad(localDt.getHours()) + ":" + pad(localDt.getMinutes())
}

function shortSnapshotId(id) {
  const s = clipText(id || "", 96)
  if (!s) return ""
  if (s.length <= 16) return s
  return s.slice(0, 8) + "\u2026" + s.slice(-6)
}

function relativeAge(iso, nowMs) {
  const s = String(iso || "").trim()
  if (!s) return ""
  const ts = Date.parse(s)
  if (!Number.isFinite(ts)) return ""
  const ref = nowMs !== undefined && nowMs !== null && Number.isFinite(Number(nowMs))
    ? Number(nowMs)
    : Date.now()
  const diffSec = Math.floor((ref - ts) / 1000)
  if (diffSec < 45) return "now"
  if (diffSec < 3600) return Math.max(1, Math.floor(diffSec / 60)) + "m ago"
  if (diffSec < 86400) return Math.floor(diffSec / 3600) + "h ago"
  if (diffSec < 86400 * 30) return Math.floor(diffSec / 86400) + "d ago"
  if (diffSec < 86400 * 365) return Math.floor(diffSec / (86400 * 30)) + "mo ago"
  return Math.floor(diffSec / (86400 * 365)) + "y ago"
}

function parseHunkLines(hunkText) {
  if (!hunkText) return []
  const lines = String(hunkText).split(/\r?\n/)
  const out = []
  const limit = Math.min(lines.length, MAX_HUNK_LINES)
  for (let i = 0; i < limit; i++) {
    const line = lines[i]
    if (line === REDACTED_PLACEHOLDER) {
      out.push({ kind: "redacted", text: line })
    } else if (/^(@@|---|\+\+\+|diff\s|index\s|\\ No newline)/.test(line)) {
      out.push({ kind: "meta", text: line })
    } else if (line.charAt(0) === "+") {
      out.push({ kind: "add", text: line })
    } else if (line.charAt(0) === "-") {
      out.push({ kind: "del", text: line })
    } else {
      out.push({ kind: "ctx", text: line })
    }
  }
  return out
}

function statusTone(repoState, bakMissing, schedulerStale, includeCredentials, hasError) {
  if (bakMissing || hasError || repoState === "error" || repoState === "unavailable") return "urgent"
  if (repoState === "degraded" || repoState === "drifted" || schedulerStale || includeCredentials) return "warning"
  if (repoState === "clean") return "accent"
  return "muted"
}

function statusHeadline(repoState, bakMissing, driftedCount) {
  if (bakMissing) return "bak not found"
  if (repoState === "loading") return "Checking snapshots..."
  if (repoState === "uninitialized") return "Not initialized"
  if (repoState === "clean") return "All clean"
  if (repoState === "drifted") {
    const n = nonNegativeInt(driftedCount)
    if (n === 1) return "1 file drifted"
    if (n > 1) return n + " files drifted"
    return "Changes detected"
  }
  if (repoState === "degraded") return "Needs attention"
  if (repoState === "error") return "Status error"
  if (repoState === "unavailable") return "Unavailable"
  return clipText(repoState || "Unknown", 24)
}

function barBadgeText(driftedCount, bakMissing, hasError) {
  if (bakMissing) return "?"
  if (hasError) return "!"
  const n = nonNegativeInt(driftedCount)
  if (n > 99) return "99+"
  if (n > 0) return String(n)
  return ""
}

function statusSummary(status) {
  if (!status || status.bakMissing) return "bak missing"
  const repoState = status.repoState || ""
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

function resolveConfigSaveNotice(pendingSeq, pendingKey, event) {
  const seq = Number(pendingSeq || 0)
  const key = pendingKey ? String(pendingKey) : ""
  if (!seq || !isPlainObject(event) || Number(event.seq || 0) !== seq) {
    return {
      matched: false,
      succeeded: false,
      pendingSaveSeq: seq,
      pendingSaveKey: key,
      savedNoticeKey: "",
      savedNoticeValue: ""
    }
  }
  if (event.ok === true) {
    return {
      matched: true,
      succeeded: true,
      pendingSaveSeq: 0,
      pendingSaveKey: "",
      savedNoticeKey: event.key ? clipText(event.key, 48) : key,
      savedNoticeValue: event.value === null || event.value === undefined ? "" : clipText(event.value, 64)
    }
  }
  return {
    matched: true,
    succeeded: false,
    pendingSaveSeq: 0,
    pendingSaveKey: "",
    savedNoticeKey: "",
    savedNoticeValue: ""
  }
}

function confirmPreviewState(mode, pending, errorCode, lastPreviewContext, tokenExpired) {
  const expected = mode === "undo" ? "undo" : (mode === "restore" ? "restore" : "")
  const ctx = isPlainObject(lastPreviewContext) ? lastPreviewContext : null
  const canRerun = expected !== ""
    && ctx !== null
    && ctx.command === expected
    && (expected === "undo" || (typeof ctx.snapId === "string" && ctx.snapId.trim() !== ""))
  const code = errorCode ? String(errorCode) : ""
  if (pending && pending.targetSnapshotId) {
    return {
      needsRerunPreview: tokenExpired === true && canRerun,
      canRerunPreview: canRerun,
      targetText: "Target snapshot: " + String(pending.targetSnapshotId)
    }
  }
  if (canRerun && code === "TOKEN_EXPIRED") {
    return {
      needsRerunPreview: true,
      canRerunPreview: true,
      targetText: "Confirmation token expired. Re-run preview to obtain a fresh token."
    }
  }
  if (canRerun && code === "DRIFT_CONFLICT") {
    return {
      needsRerunPreview: true,
      canRerunPreview: true,
      targetText: "Files changed since preview. Re-run preview to inspect the latest diff."
    }
  }
  if (canRerun && (code === "INVALID_CONFIRM_TOKEN" || code === "MISSING_PREVIEW")) {
    return {
      needsRerunPreview: true,
      canRerunPreview: true,
      targetText: "Preview unavailable. Re-run preview to obtain a fresh confirm token."
    }
  }
  return {
    needsRerunPreview: false,
    canRerunPreview: canRerun,
    targetText: "Waiting for dry-run preview..."
  }
}

function scheduleBackendLabel(backend) {
  const b = String(backend === undefined || backend === null ? "" : backend).trim()
  if (b === "systemd-user") return "user-level systemd timer"
  if (b === "launchd") return "user-level launchd agent"
  if (b === "task-scheduler") return "Windows Task Scheduler task"
  if (b) return clipText(b, 32) + " scheduler"
  return "user-level scheduled backup job"
}

function snapArgv(label) {
  const cleanLabel = sanitizeLabel(label)
  const argv = ["bak", "snap", "--reason", "manual", "--if-changed"]
  if (cleanLabel) argv.push("--label=" + cleanLabel)
  argv.push("--json")
  return argv
}

function diffArgv(fromRef, toRef, statOnly, pathFilter) {
  const argv = ["bak", "diff"]
  if (fromRef) {
    argv.push(fromRef)
    if (toRef) argv.push(toRef)
  }
  if (pathFilter) argv.push("--path=" + pathFilter)
  if (statOnly === true) argv.push("--stat")
  argv.push("--max-lines")
  argv.push("80")
  argv.push("--json")
  return argv
}

function restorePreviewArgv(snapId, paths) {
  const argv = ["bak", "restore", snapId]
  if (Array.isArray(paths)) {
    for (let i = 0; i < paths.length; i++) {
      if (validRelPath(paths[i])) argv.push("--path=" + paths[i])
    }
  }
  argv.push("--dry-run")
  argv.push("--json")
  return argv
}

function restoreApplyArgv(snapId, paths, token) {
  const argv = ["bak", "restore", snapId]
  if (Array.isArray(paths)) {
    for (let i = 0; i < paths.length; i++) {
      if (validRelPath(paths[i])) argv.push("--path=" + paths[i])
    }
  }
  argv.push("--confirm-token")
  argv.push(token)
  argv.push("--json")
  return argv
}

function ipcStatusPayload(serviceState) {
  return JSON.stringify({
    state: clipText(serviceState.repoState || "unknown", 24),
    driftedCount: nonNegativeInt(serviceState.driftedCount),
    lastSnapshotId: serviceState.lastSnapshot && serviceState.lastSnapshot.id
      ? clipText(serviceState.lastSnapshot.id, 96)
      : "",
    schedulerStale: serviceState.schedulerStale === true,
    includeCredentials: serviceState.includeCredentials === true,
    bakMissing: serviceState.bakMissing === true,
    hasError: Boolean(serviceState.lastError)
  })
}
