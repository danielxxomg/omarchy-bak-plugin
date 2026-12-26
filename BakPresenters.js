.pragma library
.import "BakParsers.js" as BakParsers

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
    const n = BakParsers.nonNegativeInt(driftedCount)
    if (n === 1) return "1 file drifted"
    if (n > 1) return n + " files drifted"
    return "Changes detected"
  }
  if (repoState === "degraded") return "Needs attention"
  if (repoState === "error") return "Status error"
  if (repoState === "unavailable") return "Unavailable"
  return BakParsers.clipText(repoState || "Unknown", 24)
}

function barBadgeText(driftedCount, bakMissing, hasError) {
  if (bakMissing) return "?"
  if (hasError) return "!"
  const n = BakParsers.nonNegativeInt(driftedCount)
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
  return BakParsers.clipText(repoState || "unknown", 24)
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
  if (!seq || !BakParsers.isPlainObject(event) || Number(event.seq || 0) !== seq) {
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
      savedNoticeKey: event.key ? BakParsers.clipText(event.key, 48) : key,
      savedNoticeValue: event.value === null || event.value === undefined ? "" : BakParsers.clipText(event.value, 64)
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
  const ctx = BakParsers.isPlainObject(lastPreviewContext) ? lastPreviewContext : null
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
  if (b) return BakParsers.clipText(b, 32) + " scheduler"
  return "user-level scheduled backup job"
}

function ipcStatusPayload(serviceState) {
  return JSON.stringify({
    state: BakParsers.clipText(serviceState.repoState || "unknown", 24),
    driftedCount: BakParsers.nonNegativeInt(serviceState.driftedCount),
    lastSnapshotId: serviceState.lastSnapshot && serviceState.lastSnapshot.id
      ? BakParsers.clipText(serviceState.lastSnapshot.id, 96)
      : "",
    schedulerStale: serviceState.schedulerStale === true,
    includeCredentials: serviceState.includeCredentials === true,
    bakMissing: serviceState.bakMissing === true,
    hasError: Boolean(serviceState.lastError)
  })
}
