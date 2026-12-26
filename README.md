# bak — Omarchy Shell Plugin

Pure QML Omarchy 4 Quattro bar widget and singleton service for [`bak`](https://github.com/danielxxomg/bak-cli) local AI coding agent configuration snapshots.

![bak Omarchy plugin preview](preview.gif)

No sudo or pkexec is required.

## What it does

- Displays snapshot health, drifted file count, and scheduler heartbeat staleness in the Omarchy bar (horizontal and vertical layouts supported).
- Shows a persistent amber **`CREDS ON`** badge whenever `bak` has `include_credentials = true`.
- Opens a popup card with:
  - Recent snapshot list and last snapshot summary
  - **Snap Now** (`bak snap --reason manual --if-changed --json`)
  - **Undo** with mandatory **two-phase preview and confirm token** (`bak undo --dry-run --json`, then `bak undo --confirm-token <tok> --json`)
  - **Diff** viewer (always redacted by `bak --json`; zero raw secrets enter QML)
  - **Doctor** summary (permissions, scheduler heartbeat, read-only v1 notice, Omarchy exclusions)
  - **Credential Opt-In confirmation view** (never a 1-click toggle; requires explicit acknowledgment before flipping `include_credentials` on)

## Dependencies

- Omarchy 4 Quattro shell (`service` + `bar-widget` hosted under the built-in bar)
- `bak` CLI on `PATH` (v2 contract, `schema_version: 1`)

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

## What persists

- This plugin writes **no state files, caches, or credentials** of its own.
- Ordinary widget options (`pollIntervalSeconds`, `recentLimit`) live inline in Omarchy's `shell.json`.
- `bak` itself stores v2 configuration and snapshots in `bak/v2/` (never mutating legacy v1 config). Removing this plugin leaves your `bak/v2/` history intact.

## Security & Credential Policy

- `include_credentials` defaults to `false` (OFF).
- Enabling it from the plugin requires opening the in-panel confirmation screen, checking the acknowledgment control, and clicking **Confirm Enable**.
- This plugin never reads credential files, never parses secret values, and never returns secrets, file bodies, or restore tokens through IPC.
- `ShellIpc` target `io.github.danielxxomg.bak` exposes only `refresh()`, `snapNow()`, and bounded metadata `status()`. Flipping `include_credentials` is intentionally **not** exposed over IPC.
- Every `Process` invocation passes a fixed argument array directly to `bak` with bounded stdout capture and a command timeout watchdog.

## Bar interactions

- **Left-click**: Open or close the `bak` popup card
- **Right-click**: Trigger **Snap Now** (`--if-changed`)
- **Middle-click**: Refresh status and recent snapshots

## Replacement bar note

Full shared-service lookup (`bar.shell.serviceFor`) is guaranteed under the trusted built-in Omarchy bar. Under third-party replacement bars that withhold service access, the widget displays an explicit unavailable state instead of starting duplicate pollers.

## Tests

Run the self-contained fixture test suite (uses fictional `schemas/v1` JSON payloads; never touches your real `HOME` or live `bak` store):

```bash
./tests/run
```

## License

MIT — see [LICENSE](LICENSE).
