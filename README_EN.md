<h1 align="center">OrderCapture</h1>

<p align="center">
  <strong>AI-Driven Order Screenshot Recognition Agent</strong><br>
  A macOS native menu-bar agent that captures e-commerce customer-service screenshots,<br>
  extracts order data via dual VLM cross-validation, and auto-writes to Lark (Feishu) spreadsheets.<br>
  Turning a 30-second manual workflow into a 3-second automated one.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Swift-5.9-orange" alt="Swift 5.9">
  <img src="https://img.shields.io/badge/platform-macOS%2013%2B-blue" alt="macOS 13+">
  <img src="https://img.shields.io/badge/license-MIT-green" alt="MIT">
  <a href="./README.md">中文</a>
</p>

---

## Problem

E-commerce customer-service reps (especially on Xiaohongshu / RED) must manually read order IDs from a fast-scrolling chat interface, type them into a spreadsheet, and attach the relevant product image. At peak traffic this repetitive task becomes a bottleneck and error source — a single mistyped digit in an 18-character order ID (`P` + 18 digits) invalidates the entire entry.

## Dual-AI Agent Pipeline

OrderCapture orchestrates two independent Vision-Language Models in a **verify-then-commit** loop:

```
  Hotkey ⌘⇧S
      │
      ▼
┌──────────────────────────┐
│  Frozen Screenshot        │   CGDisplayCreateImage → static overlay
│  (frame-freeze capture)   │   eliminates scroll interference
└────────────┬─────────────┘
             │  user selects region
             ▼
┌──────────────────────────┐
│  Primary VLM              │   Extracts:
│  (Qwen-VL / GLM-4V /     │   • Customer nickname
│   Doubao-Seed …)          │   • Order ID (P+18d)
│                            │   • Product image bbox (0-1000 coords)
└────────────┬─────────────┘
             │
             ▼
┌──────────────────────────┐
│  Secondary VLM            │   Independent re-read of the same crop.
│  (cross-validation)       │   Only proceeds if both AIs agree on
│                            │   the order ID — otherwise surfaces a
│                            │   manual-confirmation dialog.
└────────────┬─────────────┘
             │  consensus reached
             ▼
┌──────────────────────────┐
│  Duplicate Check          │   Scans last 100 records for the same
│                            │   order ID; skips if already processed.
└────────────┬─────────────┘
             │
             ▼
┌──────────────────────────┐
│  Feishu / Lark Write      │   • Upload cropped image (multipart)
│                            │   • Create bitable record with field
│                            │     mapping (nickname, order, image, time)
└────────────┬─────────────┘
             │
             ▼
       System notification (sound + banner)
```

## Key Design Decisions

| Challenge | Approach |
|-----------|----------|
| Chat keeps scrolling while user tries to screenshot | **Frame-freeze window**: captures screen pixels via `CGDisplayCreateImage` *before* the overlay appears, then displays as a static image the user can calmly select from. |
| VLM sometimes misreads digits (1/7, 3/8, 5/6) | **Dual-AI cross-validation**: two independent VLMs read the same crop; result is only accepted on consensus. Mismatch triggers a manual-input dialog. |
| Order ID must be exact (P + 18 digits) | **Regex validation** on both VLM outputs, plus a fallback extraction pattern for partial matches. |
| Multiple AI providers with different "thinking" APIs | **Provider-agnostic engine**: Alibaba `enable_thinking`, Doubao `reasoning_effort`, Zhipu `thinking.type` are auto-detected from model name and injected per-request. |
| Credentials must not leak | **Feishu credentials stored in macOS Keychain** (`SecItemAdd` / `SecItemCopyMatching`). AI Provider config persisted to UserDefaults. Zero hardcoded keys in source code. |

## Architecture

```
Sources/OrderCapture/
├── OrderCaptureApp.swift        @main entry · MenuBarExtra · global hotkey
├── CaptureManager.swift         Pipeline orchestrator (capture → AI → validate → upload)
├── AIProviderAPI.swift          Dual-VLM calls · bbox parsing · order-ID regex
├── FeishuAPI.swift              Lark auth · image upload · record create
├── FrozenScreenshotWindow.swift Frame-freeze overlay · mouse selection · ESC cancel
├── ScreenCapture.swift          CGDisplay capture · bbox-guided crop
├── AppSettings.swift            Keychain CRUD · multi-provider config · thinking-mode routing
├── HistoryManager.swift         Record persistence · image lifecycle management
├── SettingsView.swift           Sidebar settings UI (7 tabs)
├── HistoryView.swift            Record list · retry · copy · manual input
├── ManualInputView.swift        Manual confirmation dialog when AI consensus fails
├── PermissionManager.swift      Screen recording · accessibility · notification permissions
├── GeneralSettingsTab.swift     Theme · permissions · config import/export
├── LogManagementTab.swift       In-app log viewer (last 100KB)
└── MenuBarIconView.swift        Menu bar animated icon (spinning on processing)
```

**Tech Stack**: Swift / SwiftUI · macOS MenuBarExtra (Ventura+) · Security.framework (Keychain) · KeyboardShortcuts (SPM)

## Quick Start

```bash
git clone https://github.com/<your-username>/OrderCapture.git
cd OrderCapture/OrderCapture
swift build -c release
./package.sh        # → dist/OrderCapture.app
open dist/OrderCapture.app
```

Grant **Screen Recording** and **Accessibility** permissions on first launch, then configure:

1. **AI Provider** — any OpenAI-compatible VLM endpoint
2. **Feishu / Lark** — App ID, App Secret, Bitable App Token, Table ID
3. **Field Mapping** — map extracted fields to your spreadsheet columns

Press **⌘⇧S** on any customer-service chat to capture → extract → write.

## Supported AI Providers

| Provider | Thinking Mode | Tested Models |
|----------|--------------|---------------|
| Alibaba (Qwen) | `extra_body.enable_thinking` | `qwen3-vl-flash` |
| Zhipu (GLM) | `thinking.type: enabled` | `glm-4v-plus` |
| Doubao (Volcengine) | `reasoning_effort` | `doubao-seed-1-6-lite-251015` |
| Any OpenAI-compatible | — | Any vision model |

## Usage

1. Open a customer order conversation in Xiaohongshu seller workspace
2. Press `⌘⇧S` — the interface freezes instantly
3. Drag to select the region containing order information
4. Release the mouse — the Agent handles recognition, validation, and data entry
5. System notification confirms the result (success sound / failure warning)

**Other Features**: History view with retry · Debug mode · Config import/export · In-app log viewer

## Documentation

- [Changelog](docs/CHANGELOG_EN.md) · [更新日志](docs/CHANGELOG.md)
- [Troubleshooting](docs/TROUBLESHOOTING_EN.md) · [故障排查](docs/TROUBLESHOOTING.md)

## License

MIT
