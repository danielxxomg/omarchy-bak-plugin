# Changelog

All notable changes to `omarchy-bak-plugin` are documented in this file.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.2.0] - 2026-12-25

### Added
- 4-tab popup architecture (**Overview**, **History**, **Doctor**, **Config**) with keyboard navigation (`1`–`4`, `j`/`k`, `Enter`, `s`, `r`, `Esc`), `HeroHeader`, `TabStrip`, and shared overlay/state components.
- Diff inspector with stat summary and unified patch view, forcing `[REDACTED: credential file]` for redacted or `skipped_credential` entries.
- Selective two-phase restore (`bak restore <id> [--path <rel>] --dry-run --json` followed by `--confirm-token <tok>`) alongside two-phase undo in a unified `ConfirmOverlay`.
- `bak 2.0.0` integration:
  - Scheduled backups (`bak schedule status|install|remove --json`) supporting `5m`, `15m`, `30m`, and `1h` intervals with inline confirmation (**Install Timer** / **Remove Timer**).
  - Read-only `bak hook install --json` snippet viewer in the Config tab (does not modify agent config files).
  - Allowlisted config editor for `debounce_seconds` (`1`–`86400`), `volatile_debounce_seconds` (`1`–`86400`), and `symlink_policy` (`platform-default`, `preserve-relative`, `copy-content`, `skip`).
  - CLI-only note keeping encrypted `age` bundles (`bak export` / `bak import`) out of the bar popup.
- `barDisplay` widget setting (`"compact"` | `"label"`) in `manifest.json` and `BarWidget.qml`.
- Marketplace static preview (`preview.png`, 1200x700) and animated demo (`assets/preview.gif`, 6 views) generated from fictional `tests/bak-stub` captures.

### Changed
- Renamed credential opt-in confirmation button label from **Confirm Enable** to **Enable Credentials** inside `ConfirmOverlay.qml`.
- Moved animated README demo from root `preview.gif` to `assets/preview.gif` so root `preview.png` serves as the sole Marketplace `preview.*` image.
- Updated `README.md` and `SECURITY.md` with v0.2.0 settings, shortcuts, allowlist, IPC exclusions, and honest compatibility notes.

### Fixed
- Preserved `ConfirmOverlay` open with inline error details when `config-creds`, `schedule-install`, `schedule-remove`, `restore-apply`, or `undo-apply` fails, closing only on success.
- Ensured `_finishCommand` clears active command state reliably inside `finally` ordering and guarded `BakPopup.qml` confirm-close transitions with `Qt.callLater`.
- Tightened Qt 6.12 layout, clipping, and visual polish across popup views, overlays, and bar widget states.

## [0.1.1] - 2026-12-25

### Fixed
- Moved `Connections` inside `bodyCol` in `BakPopup.qml` so `PopupCard.contentItem` only receives visual `QQuickItem` children (fixes popup load failure under Qt 6.12).
- Switched `BarWidget.qml` `Loader` to `setSource(Qt.resolvedUrl("BakPopup.qml"), { anchorItem, bar, owner, service })` so `PopupCard`'s required `anchorItem` and `bar` properties are provided at instantiation time.
- Surfaced `busy`, `lastError`, and `lastNotice` in `BarWidget.qml`'s tooltip summary so right-click `snapNow()` provides immediate feedback.

### Changed
- Updated `README.md` and `BakPopup.qml` missing-CLI guidance to highlight live `cargo install bak-cli --locked`, Homebrew (`danielxxomg/bak-cli-tap`), and GitHub Releases (`v2.0.0+`) while AUR registrations remain closed in 2026.

## [0.1.0] - 2026-12-25

### Added
- Pure QML Omarchy 4 Quattro bar widget (`BarWidget.qml`) and shared polling service (`Service.qml`) for `bak --json` (`schema_version: 1`).
- Popup card (`BakPopup.qml`) with snapshot summary, recent snapshots, Snap Now, two-phase Undo preview/confirmation, redacted Diff viewer, Doctor summary, and explicit credential opt-in confirmation view.
- Persistent amber `CREDS ON` badge when `bak` reports `include_credentials = true`.
- Bounded `BakModel.js` parser/formatter and `ShellIpc` target (`io.github.danielxxomg.bak`) exposing only `refresh()`, `snapNow()`, and metadata-only `status()`.
- Isolated fixture test suite (`tests/run`, `tests/test_model.mjs`) and GitHub Actions CI workflow (`.github/workflows/ci.yml`) with Dependabot config.
- `SECURITY.md` documenting trust boundaries and credential safeguards.

### Fixed
- Corrected missing-CLI install guidance in `BakPopup.qml` from `bak-bin` to `bak-cli-bin`.
- Renamed `Service.qml` `state` property to `repoState` to avoid overriding `QQuickItem::state`, while preserving the JSON IPC output key `"state"`.
- Highlighted the `degraded` status with warning styling in `BarWidget.qml` and `BakPopup.qml`, distinct from urgent `error` styling, and surfaced `"bak !"` / `"!"` in `BakModel.barLabel()`.
- Replaced the fixed-width header spacer in `BakPopup.qml` with a `RowLayout` flex spacer and right-eliding status text so the `CREDS ON` badge does not overflow or clip.
- Updated `Service.qml` process exit handling so unexpected post-start terminations and `CrashExit` statuses are reported as errors instead of being masked as `bakMissing`.
