# OrderCapture — AI-Driven Order Screenshot Recognition Agent

> A macOS native menu-bar agent that captures e-commerce customer-service screenshots, extracts order data via **dual VLM cross-validation**, and auto-writes to Lark (Feishu) spreadsheets — turning a 30-second manual workflow into a 3-second automated one.

---

## Problem

E-commerce customer-service reps (especially on Xiaohongshu / RED) must manually read order IDs from a fast-scrolling chat interface, type them into a spreadsheet, and attach the relevant product image. At peak traffic this repetitive task becomes a bottleneck and error source — a single mistyped digit in an 18-character order ID (`P` + 18 digits) invalidates the entire entry.

## Solution — Dual-AI Agent Pipeline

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
│                           │   • Product image bbox (0-1000 coords)
└────────────┬─────────────┘
             │
             ▼
┌──────────────────────────┐
│  Secondary VLM            │   Independent re-read of the same crop.
│  (cross-validation)       │   Only proceeds if both AIs agree on
│                           │   the order ID — otherwise surfaces a
│                           │   manual-confirmation dialog.
└────────────┬─────────────┘
             │  consensus reached
             ▼
┌──────────────────────────┐
│  Duplicate Check          │   Scans last 100 records for the same
│                           │   order ID; skips if already processed.
└────────────┬─────────────┘
             │
             ▼
┌──────────────────────────┐
│  Feishu / Lark Write      │   • Upload cropped image (multipart)
│                           │   • Create bitable record with field
│                           │     mapping (nickname, order, image, time)
└────────────┬─────────────┘
             │
             ▼
        System notification (sound + banner)
```

### Key Design Decisions

| Challenge | Approach |
|-----------|----------|
| Chat keeps scrolling while user tries to screenshot | **Frame-freeze window**: captures screen pixels via `CGDisplayCreateImage` *before* the overlay appears, then displays as a static image the user can calmly select from. |
| VLM sometimes misreads digits (1/7, 3/8, 5/6) | **Dual-AI cross-validation**: two independent VLMs read the same crop; result is only accepted on consensus. Mismatch triggers a manual-input dialog. |
| Order ID must be exact (P + 18 digits) | **Regex validation** on both VLM outputs, plus a fallback extraction pattern for partial matches. |
| Multiple AI providers with different "thinking" APIs | **Provider-agnostic engine**: Alibaba `enable_thinking`, Doubao `reasoning_effort`, Zhipu `thinking.type` are auto-detected from model name and injected per-request. |
| Credentials must not leak | **All secrets stored in macOS Keychain** (`SecItemAdd` / `SecItemCopyMatching`). Source code contains zero hardcoded keys — `apiKey` fields are empty model defaults. |

---

## Architecture

```
Sources/OrderCapture/
├── OrderCaptureApp.swift        @main entry, MenuBarExtra, global hotkey
├── CaptureManager.swift         Pipeline orchestrator (capture → AI → validate → upload)
├── AIProviderAPI.swift          Dual-VLM calls + bbox parsing + order-ID regex
├── FeishuAPI.swift              Lark auth (tenant token) + image upload + record create
├── FrozenScreenshotWindow.swift Frame-freeze overlay + mouse selection + ESC cancel
├── ScreenCapture.swift          CGDisplay capture + bbox-guided crop
├── AppSettings.swift            Keychain CRUD + multi-provider config + thinking-mode routing
├── HistoryManager.swift         Record persistence (UserDefaults) + image lifecycle
├── SettingsView.swift           Full settings UI (sidebar layout, 7 tabs)
├── HistoryView.swift            Record list with retry, copy, manual-input actions
├── ManualInputView.swift        Fallback dialog when AI consensus fails
├── PermissionManager.swift      Screen recording / accessibility / notification checks
├── GeneralSettingsTab.swift     Theme, permissions, config import/export
├── LogManagementTab.swift       In-app log viewer (last 100 KB)
└── MenuBarIconView.swift        Animated menu-bar indicator (spinning on processing)
```

Tech stack: **Swift / SwiftUI** · **macOS MenuBarExtra** (Ventura+) · **Security.framework** (Keychain) · **KeyboardShortcuts** (SPM)

---

## Quick Start

```bash
git clone https://github.com/<your-username>/OrderCapture.git
cd OrderCapture/OrderCapture
swift build -c release
./package.sh        # → dist/OrderCapture.app
open dist/OrderCapture.app
```

Grant **Screen Recording** and **Accessibility** permissions on first launch, then configure:

1. **AI Provider** — any OpenAI-compatible VLM endpoint (Qwen-VL, GLM-4V, Doubao-Seed, …)
2. **Feishu / Lark** — App ID, App Secret, Bitable App Token, Table ID
3. **Field Mapping** — map extracted fields to your spreadsheet columns

Press **⌘⇧S** on any customer-service chat to capture → extract → write.

---

## Supported AI Providers

| Provider | Thinking Mode | Tested Models |
|----------|--------------|---------------|
| Alibaba (Qwen) | `extra_body.enable_thinking` | `qwen3-vl-flash` |
| Zhipu (GLM) | `thinking.type: enabled` | `glm-4v-plus` |
| Doubao (Volcengine) | `reasoning_effort` (minimal/low/medium/high) | `doubao-seed-1-6-lite-251015` |
| Any OpenAI-compatible | — | Any vision model |

---

## Configuration Import/Export

Settings → General → Export/Import a JSON file containing all AI providers, Feishu credentials, field mappings, and theme preference. Useful for team rollouts or machine migration.

---

## License

MIT
