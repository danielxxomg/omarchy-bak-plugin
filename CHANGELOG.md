# Changelog

All notable changes to `omarchy-bak-plugin` are documented in this file.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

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
