# OrderCapture — AI 驱动的订单截图识别 Agent

> macOS 原生菜单栏 Agent：冻结截图 → 双 VLM 交叉验证 → 自动写入飞书多维表格。将客服 30 秒的手动录入流程压缩至 3 秒。

---

## 核心痛点

电商客服（尤其是小红书）每天需要从快速滚动的聊天界面中手动读取订单号、用户名，再逐条录入飞书表格并附上商品图片。高峰期重复劳动极大，且 18 位订单号（P + 18 位数字）一旦输错一位就整条作废。

## 双 AI Agent Pipeline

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
│  (通义千问-VL / GLM-4V /  │   • 用户昵称
│   豆包-Seed …)             │   • 订单号 (P+18位)
│                            │   • 商品图片坐标 (0-1000)
└────────────┬─────────────┘
             │
             ▼
┌──────────────────────────┐
│  辅助 VLM                  │   独立重新读取同一截图
│  (交叉验证)                │   仅当两个 AI 对订单号达成共识
│                            │   才继续，否则弹出人工确认窗口
└────────────┬─────────────┘
             │  共识达成
             ▼
┌──────────────────────────┐
│  重复检测                   │   扫描最近 100 条记录，
│                            │   相同订单号自动跳过
└────────────┬─────────────┘
             │
             ▼
┌──────────────────────────┐
│  飞书写入                   │   • 上传裁剪后的图片 (multipart)
│                            │   • 创建多维表格记录（昵称/订单/图片/时间）
└────────────┬─────────────┘
             │
             ▼
       系统通知（音效 + 横幅）
```

---

## 技术亮点

| 挑战 | 方案 |
|------|------|
| 聊天持续滚动，截图时机难把握 | **冻结截图窗口**：在覆盖层显示前先通过 `CGDisplayCreateImage` 捕获像素，再以静态图呈现供用户从容框选 |
| VLM 偶尔误读数字 (1/7, 3/8, 5/6) | **双 AI 交叉验证**：两个独立 VLM 读取同一截图，仅在订单号一致时才通过，不一致则弹出人工填写窗口 |
| 订单号格式必须精确 (P+18位) | 两层正则校验（精确匹配 + 子串提取），VLM 返回结果不合法时自动拒绝 |
| 多家 AI 的「深度思考」API 各不相同 | **Provider 无关引擎**：从模型名自动检测思考模式（阿里 `enable_thinking` / 豆包 `reasoning_effort` / 智谱 `thinking.type`）并按需注入请求参数 |
| 凭据不能泄露 | **全部密钥存储于 macOS Keychain**（`SecItemAdd` / `SecItemCopyMatching`），源码中 `apiKey` 字段为空模型默认值 |

---

## 架构

```
Sources/OrderCapture/
├── OrderCaptureApp.swift        @main 入口, MenuBarExtra, 全局快捷键
├── CaptureManager.swift         Pipeline 编排器 (截图 → AI → 验证 → 上传)
├── AIProviderAPI.swift          双 VLM 调用 + bbox 解析 + 订单号正则
├── FeishuAPI.swift              飞书鉴权 + 图片上传 + 记录创建
├── FrozenScreenshotWindow.swift 冻结截图覆盖层 + 鼠标框选 + ESC 取消
├── ScreenCapture.swift          CGDisplay 截取 + bbox 引导裁剪
├── AppSettings.swift            Keychain CRUD + 多 Provider 配置 + 思考模式路由
├── HistoryManager.swift         记录持久化 + 图片生命周期管理
├── SettingsView.swift           侧边栏设置界面 (7 个 Tab)
├── HistoryView.swift            历史记录列表 (重试/复制/手动填写)
├── ManualInputView.swift        AI 共识失败时的人工确认对话框
├── PermissionManager.swift      屏幕录制/辅助功能/通知权限管理
├── GeneralSettingsTab.swift     主题/权限/配置导入导出
├── LogManagementTab.swift       应用内日志查看器 (最近 100KB)
└── MenuBarIconView.swift        菜单栏动态图标 (处理中旋转)
```

技术栈：**Swift / SwiftUI** · **macOS MenuBarExtra** (Ventura+) · **Security.framework** (Keychain) · **KeyboardShortcuts** (SPM)

---

## 快速开始

```bash
git clone https://github.com/<your-username>/OrderCapture.git
cd OrderCapture/OrderCapture
swift build -c release
./package.sh        # → dist/OrderCapture.app
open dist/OrderCapture.app
```

首次启动授予 **屏幕录制** 和 **辅助功能** 权限，然后配置：

1. **AI Provider** — 任何 OpenAI 兼容的 VLM 端点（通义千问-VL、GLM-4V、豆包-Seed 等）
2. **飞书** — App ID、App Secret、多维表格 App Token、Table ID
3. **字段映射** — 将提取字段映射到你的表格列

在任意客服对话界面按 **⌘⇧S** 即可 截图 → 提取 → 写入。

---

## 支持的 AI 服务商

| 服务商 | 思考模式 | 测试模型 |
|--------|---------|---------|
| 阿里 (通义千问) | `extra_body.enable_thinking` | `qwen3-vl-flash` |
| 智谱 (GLM) | `thinking.type: enabled` | `glm-4v-plus` |
| 豆包 (火山引擎) | `reasoning_effort` (minimal/low/medium/high) | `doubao-seed-1-6-lite-251015` |
| 其他 OpenAI 兼容 | — | 任何视觉模型 |

---

## 配置导入/导出

设置 → 通用 → 导出/导入 JSON 文件，包含所有 AI 配置、飞书凭据、字段映射和主题偏好。适合团队部署或设备迁移。

---

## 常见问题

详见 [TROUBLESHOOTING.md](./TROUBLESHOOTING.md)

**快速检查**：
1. AI 配置中的 Base URL 和 API Key 是否正确？
2. 飞书机器人是否有多维表格的编辑权限？
3. 字段映射的列名是否与飞书表格表头完全一致？
4. 日志中是否有报错信息？

---

## 更新日志

详见 [CHANGELOG.md](./CHANGELOG.md)

## 许可证

MIT
