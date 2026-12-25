# Security Policy

## Scope and Trust Model

`omarchy-bak-plugin` is a **pure QML** Omarchy 4 Quattro shell plugin (`service` + `bar-widget`). It ships no compiled binaries, no install scripts, and no background daemons.

- **No privilege escalation:** No `sudo` or `pkexec` is required or executed.
- **No network egress or telemetry:** The plugin makes no HTTP, WebSocket, or remote calls and does not load dynamic code (`eval`, `Function`, `createQmlObject`).
- **Fixed argument-array execution:** `Service.qml` invokes `bak` directly via `Process` argument arrays (never `sh -c`) with a command timeout watchdog and bounded stdout/stderr capture.
- **Read-only local footprint:** The plugin writes no state files, caches, or credential files of its own.

## Credential and Redaction Controls

- **Default OFF:** `include_credentials` defaults to `false`.
- **Double confirmation to enable:** The popup never exposes a 1-click credential toggle. Enabling `include_credentials` requires opening the confirmation view, toggling the explicit acknowledgment button, and pressing **Confirm Enable**. `Service.setIncludeCredentials(enabled, confirmed)` rejects enabling unless `confirmed === true`.
- **Redacted diffs:** `BakModel.parseDiff` forces `[REDACTED: credential file]` whenever `redacted === true` or `status === "skipped_credential"`, even if a CLI response omits the redaction flag.
- **Plain-text rendering:** External text rendered in QML uses `Text.PlainText`.
- **Bounded IPC surface:** `ShellIpc` target `io.github.danielxxomg.bak` exposes only `refresh()`, `snapNow()`, and bounded metadata `status()`. It intentionally excludes `setIncludeCredentials`, never returns `confirm_token`, secret values, or raw file paths, and preserves the JSON `"state"` status key without exposing internal QML properties.

## Supported Versions

| Version | Supported |
| --- | --- |
| `0.1.x` | Yes |

## Reporting a Vulnerability

Please report suspected vulnerabilities privately through GitHub Security Advisories at:
<https://github.com/danielxxomg/omarchy-bak-plugin/security/advisories>

Include the plugin version/commit, Omarchy shell version, reproduction steps using synthetic fixtures, and impact. Do not attach real credential files or tokens to reports.
