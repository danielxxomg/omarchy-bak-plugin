# bak — Omarchy Shell Plugin

Pure QML Omarchy 4 Quattro bar widget and singleton service for [`bak`](https://github.com/danielxxomg/bak-cli) local AI coding agent configuration snapshots.

![bak Omarchy plugin demo](assets/preview.gif)

Marketplace static preview: [preview.png](preview.png) (generated with fictional `tests/bak-stub` data — never live user configs).

No sudo or pkexec is required.

## What it does

- Displays snapshot health, drifted file count, scheduler status, and a persistent amber **`CREDS ON`** badge (when `include_credentials = true`) in horizontal and vertical bar layouts.
- Supports compact icon+badge and label bar display modes via `barDisplay`.
- Opens a 4-tab popup card (**Overview**, **History**, **Doctor**, **Config**):
  - **Overview**: Snapshot health summary, drift status, quick **Snap Now** (`bak snap --reason manual --if-changed --json`), scheduler status, and recent snapshots.
  - **History**: Filterable snapshot list with agent chips, pagination, and quick access to diff and selective restore.
  - **Diff Inspector**: Stat and unified patch views (always redacted by `bak --json` and forced to `[REDACTED: credential file]` in `BakParsers.js` whenever `redacted === true` or `status === "skipped_credential"`).
  - **Doctor**: File permission checks, scheduler heartbeat status, read-only v1 notice, and Omarchy exclusion summary.
  - **Config**: Allowlisted `bak 2.0.0` settings (`debounce_seconds`, `volatile_debounce_seconds`, `symlink_policy`), scheduled backups (`bak schedule` with inline confirmation for `5m`, `15m`, `30m`, or `1h`), read-only `bak hook install --json` snippets, and explicit **Enable Credentials** confirmation overlay (never a 1-click toggle).
- Supports **selective two-phase Restore** (`bak restore <id> [--path <rel>] --dry-run --json`, then `--confirm-token <tok>`) and **two-phase Undo** (`bak undo --dry-run --json`, then `--confirm-token <tok>`).
- Keeps encrypted `age` bundle operations (**`bak export` / `bak import`**) strictly **CLI-only** (not exposed in the bar popup).

## Dependencies

- Omarchy 4 Quattro shell (`service` + `bar-widget` hosted under the built-in bar)
- `bak` CLI on `PATH` (`v2.0.0`+, `schema_version: 1`)

This repository contains **no compiled binaries** and runs **no shell scripts or installers** on add. Install `bak` (`v2.0.0`+) separately:

```bash
# Recommended on Arch / Omarchy while AUR new-account registrations are closed (2026)
cargo install bak-cli --locked

# Homebrew (macOS / Linux)
brew install --cask danielxxomg/bak-cli-tap/bak

# Direct prebuilt archive (verified SHA-256 + SLSA attestations)
# https://github.com/danielxxomg/bak-cli/releases/latest
```

Once Arch Linux reopens AUR registrations, `bak-cli-bin` will also be published there (`omarchy pkg aur add bak-cli-bin`).

## Install the plugin

```bash
omarchy plugin add https://github.com/danielxxomg/omarchy-bak-plugin --enable right
```

Validate locally without enabling:

```bash
omarchy plugin validate /path/to/omarchy-bak-plugin
```

## Update

```bash
omarchy plugin update io.github.danielxxomg.bak
```

## Removal / Uninstall

```bash
omarchy plugin remove io.github.danielxxomg.bak
```

## Settings

Widget settings are stored inline in Omarchy's `shell.json`:

| Setting | Type | Range / Options | Default | Description |
| --- | --- | --- | --- | --- |
| `pollIntervalSeconds` | integer | `15`–`3600` (step `15`) | `60` | Background status refresh interval in seconds |
| `recentLimit` | integer | `1`–`50` | `10` | Number of recent snapshots shown |
| `barDisplay` | enum | `"compact"` \| `"label"` | `"compact"` | Compact glyph + badges or text label in horizontal bar |

## What persists

- This plugin writes **no state files, caches, or credentials** of its own.
- Only ordinary widget settings (`pollIntervalSeconds`, `recentLimit`, `barDisplay`) live inline in Omarchy's `shell.json`.
- `bak` itself stores v2 configuration and snapshots in `bak/v2/` (never mutating legacy v1 config). Removing this plugin leaves your `bak/v2/` history intact.

## Bar interactions

- **Left-click**: Open or close the `bak` popup card
- **Right-click**: Trigger **Snap Now** (`--if-changed`)
- **Middle-click**: Refresh status and recent snapshots

## Keyboard shortcuts

When the popup is focused (and no text input or dropdown is active):

- **`1`–`4`**: Switch tabs (`1` Overview, `2` History, `3` Doctor, `4` Config)
- **`j` / `k`**: Move cursor down / up
- **`Enter`**: Activate selected item
- **`s`**: Trigger **Snap Now** (`--if-changed`)
- **`r`**: Refresh the current view
- **`Esc`**: Close active overlay, return from diff view, or close popup

## Security & Credential Policy

See [SECURITY.md](SECURITY.md) for the full trust model and controls.

- `include_credentials` defaults to `false` (OFF). Enabling it requires opening the confirmation overlay, toggling the acknowledgment checkbox, and clicking **Enable Credentials**.
- This plugin never reads credential files, never parses secret values, and forces credential redaction in diff views.
- `ShellIpc` target `io.github.danielxxomg.bak` exposes only `refresh()`, `snapNow()`, and bounded metadata `status()` — mutations such as credential opt-in, config edits, scheduling, restore, and undo are excluded.
- Encrypted `age` bundles (`bak export` / `bak import`) remain CLI-only.
- Every `Process` invocation passes a fixed argument array directly to `bak` with bounded stdout/stderr capture and a timeout watchdog.

## Compatibility note

This release is tested against the built-in Omarchy 4 Quattro bar and `bak` `v2.0.0` (`schema_version: 1`) on Qt 6.12 using isolated `tests/bak-stub` fixtures. It has **not** been tested on every Omarchy version and has **not** undergone an independent third-party security audit.

Under third-party replacement bars that withhold `bar.shell.serviceFor`, the widget displays an explicit unavailable state instead of starting duplicate pollers.

## Tests

Run the self-contained fixture test suite (uses fictional `schemas/v1` JSON payloads; never touches your real `HOME` or live `bak` store):

```bash
./tests/run
```

## License

MIT — see [LICENSE](LICENSE).
