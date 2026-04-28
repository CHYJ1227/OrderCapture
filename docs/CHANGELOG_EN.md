# Changelog

[中文](./CHANGELOG.md)

## v2.1.0 (2025-12-19)

### Added
- **Dual-VLM cross-validation pipeline** — two independent VLMs read the same screenshot; result accepted only on consensus, mismatch triggers manual-input dialog
- **Multi-provider AI engine** — Alibaba (Qwen), Zhipu (GLM), Doubao (Volcengine), and any OpenAI-compatible endpoint
- **Auto-detect thinking mode** — `enable_thinking` / `reasoning_effort` / `thinking.type` inferred from model name, injected per-request
- **Sidebar settings UI** — 7-tab layout (General, AI Config, Feishu, Field Mapping, Shortcuts, Debug, Logs)
- **History management** — record list with retry, copy, manual-input actions; auto-cleanup at 100 records
- **In-app log viewer** — last 100 KB of logs viewable from settings
- **Debug mode** — skip duplicate detection, retain Feishu uploads for testing
- **Config import/export** — JSON file containing all providers, Feishu credentials, field mappings, theme

### Changed
- Feishu credentials migrated from UserDefaults to **macOS Keychain** (`SecItemAdd` / `SecItemCopyMatching`)
- Frozen screenshot window: capture via `CGDisplayCreateImage` now runs **before** overlay display, eliminating scroll interference
- Order ID validation: dual regex (exact `P\d{18}` + substring extraction fallback)

### Fixed
- Temp file cleanup on processing failure
- Window flicker and close race condition
- Improved Feishu API error messages (error codes 1254035 / 1254001 / 1254603)

---

## v2.0.0 (2025-12-19)

### Added
- Complete rewrite in **Swift / SwiftUI** (replaced Python + PyInstaller)
- App size reduced from ~100 MB to **~788 KB**
- Native macOS **MenuBarExtra** menu-bar agent
- Full settings UI — all config editable in-app, no code changes needed
- Persistent config via UserDefaults
- Custom global hotkey via KeyboardShortcuts (SPM)
- Modern `UserNotifications` API

---

## v1.0.0 (2025-12-19)

### Added
- macOS menu-bar agent (Python 3.9 + PyInstaller)
- Hotkey `⌘⇧S` triggers region screenshot
- AI-powered extraction of customer nickname, order ID (P+18 digits), product image bbox
- Auto-crop and upload image to Feishu bitable
- Auto-create bitable record with field mapping
- Packaged as standalone `.app`

---

## Roadmap

- [ ] Support more platforms (Douyin, Taobao)
- [ ] Batch screenshot processing mode
- [ ] MCP Server interface (for Claude Code / OpenClaw integration)
