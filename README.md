<h1 align="center">OrderCapture</h1>

<p align="center">
  <strong>AI 驱动的订单截图识别 Agent</strong><br>
  macOS 原生菜单栏 Agent：冻结截图 → 双 VLM 交叉验证 → 自动写入飞书多维表格<br>
  将客服 30 秒的手动录入压缩至 3 秒
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Swift-5.9-orange" alt="Swift 5.9">
  <img src="https://img.shields.io/badge/platform-macOS%2013%2B-blue" alt="macOS 13+">
  <img src="https://img.shields.io/badge/license-MIT-green" alt="MIT">
  <a href="./README_EN.md">English</a>
</p>

---

## 核心痛点

电商客服（小红书等平台）每天需要从快速滚动的聊天界面中手动读取 18 位订单号（`P` + 18 位数字），逐条录入飞书表格并附上商品图片。高峰期重复劳动极大，一个数字输错就整条作废。

## 双 AI Agent Pipeline

OrderCapture 编排两个独立的视觉语言模型，形成 **verify-then-commit** 闭环：

```
  快捷键 ⌘⇧S
      │
      ▼
┌──────────────────────────┐
│  冻结截图                  │   CGDisplayCreateImage → 静态覆盖层
│  (画面瞬间冻结)            │   消除聊天滚动干扰
└────────────┬─────────────┘
             │  用户拖选区域
             ▼
┌──────────────────────────┐
│  主 VLM                    │   提取：
│  (Qwen-VL / GLM-4V /     │   • 用户昵称
│   Doubao-Seed …)          │   • 订单号 (P+18d)
│                            │   • 商品图片 bbox (0-1000)
└────────────┬─────────────┘
             │
             ▼
┌──────────────────────────┐
│  辅助 VLM                  │   独立重新读取同一截图
│  (交叉验证)                │   仅当两个 AI 对订单号达成共识才继续
│                            │   不一致 → 弹出人工确认窗口
└────────────┬─────────────┘
             │  共识达成
             ▼
┌──────────────────────────┐
│  重复检测                   │   扫描最近 100 条记录
│                            │   相同订单号自动跳过
└────────────┬─────────────┘
             │
             ▼
┌──────────────────────────┐
│  飞书 / Lark 写入          │   上传裁剪图片 + 创建多维表格记录
└────────────┬─────────────┘
             │
             ▼
       系统通知（音效 + 横幅）
```

## 技术亮点

| 挑战 | 方案 |
|------|------|
| 聊天持续滚动，截图时机难把握 | **冻结截图窗口**：覆盖层显示前先通过 `CGDisplayCreateImage` 捕获像素，再以静态图呈现供从容框选 |
| VLM 偶尔误读数字 (1/7, 3/8, 5/6) | **双 AI 交叉验证**：两个独立 VLM 读取同一截图，仅在订单号一致时通过，不一致则弹出人工填写窗口 |
| 订单号格式必须精确 (P+18 位) | 两层正则校验（精确匹配 + 子串提取），VLM 返回不合法时自动拒绝 |
| 多家 AI 的「深度思考」API 各不相同 | **Provider 无关引擎**：从模型名自动检测思考模式（阿里 / 豆包 / 智谱）并按需注入请求参数 |
| 凭据安全 | **飞书凭据存储于 macOS Keychain**（`SecItemAdd` / `SecItemCopyMatching`），AI Provider 配置持久化于 UserDefaults，源码零硬编码密钥 |

## 架构

```
Sources/OrderCapture/
├── OrderCaptureApp.swift        @main 入口 · MenuBarExtra · 全局快捷键
├── CaptureManager.swift         Pipeline 编排器 (截图 → AI → 验证 → 上传)
├── AIProviderAPI.swift          双 VLM 调用 · bbox 解析 · 订单号正则
├── FeishuAPI.swift              飞书鉴权 · 图片上传 · 记录创建
├── FrozenScreenshotWindow.swift 冻结截图覆盖层 · 鼠标框选 · ESC 取消
├── ScreenCapture.swift          CGDisplay 截取 · bbox 引导裁剪
├── AppSettings.swift            Keychain CRUD · 多 Provider 配置 · 思考模式路由
├── HistoryManager.swift         记录持久化 · 图片生命周期管理
├── SettingsView.swift           侧边栏设置界面 (7 个 Tab)
├── HistoryView.swift            历史记录列表 · 重试 · 复制 · 手动填写
├── ManualInputView.swift        AI 共识失败时的人工确认对话框
├── PermissionManager.swift      屏幕录制 · 辅助功能 · 通知权限
├── GeneralSettingsTab.swift     主题 · 权限 · 配置导入/导出
├── LogManagementTab.swift       应用内日志查看器 (最近 100KB)
└── MenuBarIconView.swift        菜单栏动态图标 (处理中旋转)
```

**技术栈**：Swift / SwiftUI · macOS MenuBarExtra (Ventura+) · Security.framework (Keychain) · KeyboardShortcuts (SPM)

## 快速开始

```bash
git clone https://github.com/<your-username>/OrderCapture.git
cd OrderCapture/OrderCapture
swift build -c release
./package.sh        # → dist/OrderCapture.app
open dist/OrderCapture.app
```

首次启动授予 **屏幕录制** 和 **辅助功能** 权限，然后配置：

1. **AI Provider** — 任何 OpenAI 兼容的 VLM 端点
2. **飞书 / Lark** — App ID · App Secret · 多维表格 App Token · Table ID
3. **字段映射** — 将提取字段映射到你的表格列

在任意客服对话界面按 **⌘⇧S** 即可 截图 → 提取 → 写入。

## 支持的 AI 服务商

| 服务商 | 思考模式 | 测试模型 |
|--------|---------|---------|
| 阿里 (通义千问) | `extra_body.enable_thinking` | `qwen3-vl-flash` |
| 智谱 (GLM) | `thinking.type: enabled` | `glm-4v-plus` |
| 豆包 (火山引擎) | `reasoning_effort` | `doubao-seed-1-6-lite-251015` |
| 其他 OpenAI 兼容 | — | 任何视觉模型 |

## 使用流程

1. 在小红书客服工作台打开订单对话
2. 按 `⌘⇧S` — 界面瞬间冻结
3. 拖动鼠标框选包含订单信息的区域
4. 松开鼠标 — Agent 自动完成识别、验证、录入
5. 系统通知确认结果（成功音效 / 失败警告）

**其他功能**：历史记录查看与重试 · 调试模式 · 配置导入导出 · 应用内日志查看

## 文档

- [更新日志](docs/CHANGELOG.md) · [Changelog](docs/CHANGELOG_EN.md)
- [故障排查](docs/TROUBLESHOOTING.md) · [Troubleshooting](docs/TROUBLESHOOTING_EN.md)

## 许可证

MIT
