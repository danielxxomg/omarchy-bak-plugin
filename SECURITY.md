# Security Policy

## Scope and Trust Model

`omarchy-bak-plugin` is a **pure QML** Omarchy 4 Quattro shell plugin (`service` + `bar-widget`). It ships no compiled binaries, no install scripts, and no background daemons.

- **No privilege escalation:** No `sudo` or `pkexec` is required or executed.
- **No network egress or telemetry:** The plugin makes no HTTP, WebSocket, or remote calls and does not load dynamic code (`eval`, `Function`, `createQmlObject`).
- **Fixed argument-array execution:** `Service.qml` invokes `bak` directly via `Process` argument arrays (never `sh -c`) with a command timeout watchdog and bounded stdout/stderr capture (`MAX_JSON_BYTES = 131072` plus 1-byte overflow sentinel, stderr truncated to 1024 chars).
- **Read-only local footprint:** The plugin writes no state files, caches, or credential files of its own. Only ordinary widget settings live in Omarchy's `shell.json`.
- **Static checks are not an audit:** Passing fixture tests or Marketplace static preflight checks does **not** certify this plugin as security-audited.

## Credential, Config, and Operation Controls

- **Default OFF:** `include_credentials` defaults to `false`.
- **Double confirmation to enable:** The popup never exposes a 1-click credential toggle. Enabling `include_credentials` requires opening the confirmation overlay, toggling the explicit acknowledgment control, and pressing **Enable Credentials**. `Service.setIncludeCredentials(enabled, confirmed)` rejects enabling unless `confirmed === true`.
- **Allowlisted config mutations:** `Service.setConfigValue(key, value)` accepts only non-credential keys validated client-side before invoking `bak config set`:
  - `debounce_seconds` (integer `1`–`86400`)
  - `volatile_debounce_seconds` (integer `1`–`86400`)
  - `symlink_policy` (`platform-default`, `preserve-relative`, `copy-content`, or `skip`)
  - All other keys (including `include_credentials`) are rejected.
- **Inline confirmation for scheduled backups:** Installing or removing a `bak` timer (`5m`, `15m`, `30m`, or `1h`) always goes through `ConfirmOverlay` (**Install Timer** / **Remove Timer**).
- **Two-phase restore and undo:** Both selective restore (`bak restore <id> [--path <rel>]`) and undo require a `--dry-run --json` preview followed by an explicit confirmation overlay presenting the previewed changes and submitting `--confirm-token <tok>`.
- **Read-only hook snippets:** The Config tab invokes `bak hook install --json`, which is strictly read-only in `bak 2.0.0` (prints JSON snippets without editing agent config files).
- **CLI-only encrypted exports/imports:** `bak export` and `bak import` (encrypted `age` bundles) are intentionally **not** exposed in the bar popup and must be run directly in a terminal.
- **Forced credential redaction:** `BakParsers.parseDiff` forces `[REDACTED: credential file]` whenever `redacted === true` or `status === "skipped_credential"`, even if a CLI response omits redaction text.
- **Plain-text rendering:** External text rendered in QML uses `Text.PlainText`.

## Bounded IPC Surface

`ShellIpc` target `io.github.danielxxomg.bak` exposes **only**:

- `refresh()`
- `snapNow()`
- `status()` (bounded metadata JSON; preserves the `"state"` key without exposing internal QML properties)

Intentionally **excluded** from IPC:

- `setIncludeCredentials`, `setConfigValue`, `installSchedule`, `removeSchedule`, `confirmRestore`, `confirmUndo`, `loadDiff`, `loadHooks`, and `loadConfig`
- `confirm_token` values, secret values, file bodies, and raw file paths

## Supported Versions

| Version | Supported |
| --- | --- |
| `0.2.x` | Yes |
| `0.1.x` | No (upgrade to `0.2.x`) |

## Reporting a Vulnerability

Please report suspected vulnerabilities privately through GitHub Security Advisories at:
<https://github.com/danielxxomg/omarchy-bak-plugin/security/advisories>

Include the plugin version/commit, Omarchy shell version, reproduction steps using synthetic fixtures, and impact. Do not attach real credential files or tokens to reports.
