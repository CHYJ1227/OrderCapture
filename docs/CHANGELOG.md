# 版本记录

[English](./CHANGELOG_EN.md)

## v2.1.0 (2025-12-19)

### 新增
- **双 VLM 交叉验证 Pipeline** — 两个独立 VLM 读取同一截图；仅在共识时接受结果，不一致则弹出人工填写窗口
- **多 Provider AI 引擎** — 阿里（通义千问）、智谱（GLM）、豆包（火山引擎）及任意 OpenAI 兼容端点
- **自动检测思考模式** — 从模型名推断 `enable_thinking` / `reasoning_effort` / `thinking.type`，按请求注入参数
- **侧边栏设置界面** — 7 个 Tab（通用、AI 配置、飞书、字段映射、快捷键、调试、日志）
- **历史记录管理** — 记录列表支持重试、复制、手动填写；自动清理上限 100 条
- **应用内日志查看器** — 可查看最近 100KB 日志
- **调试模式** — 跳过重复检测，保留飞书上传便于测试
- **配置导入/导出** — JSON 文件包含所有 Provider、飞书凭据、字段映射、主题设置

### 变更
- 飞书凭据从 UserDefaults 迁移至 **macOS Keychain**（`SecItemAdd` / `SecItemCopyMatching`）
- 冻结截图窗口：`CGDisplayCreateImage` 捕获现在在覆盖层显示**之前**执行，消除滚动干扰
- 订单号校验：双层正则（精确 `P\d{18}` + 子串提取回退）

### 修复
- 处理失败时临时文件未清理
- 窗口闪烁和关闭竞态条件
- 改进飞书 API 错误提示（错误码 1254035 / 1254001 / 1254603）

---

## v2.0.0 (2025-12-19)

### 新增
- 使用 **Swift / SwiftUI** 完全重写（替代 Python + PyInstaller）
- 应用体积从约 100MB 缩减至 **约 788KB**
- 原生 macOS **MenuBarExtra** 菜单栏 Agent
- 完整设置界面 — 所有配置可在应用内修改，无需改代码
- UserDefaults 持久化存储
- 通过 KeyboardShortcuts (SPM) 支持自定义全局快捷键
- 使用现代 `UserNotifications` API

---

## v1.0.0 (2025-12-19)

### 新增
- macOS 菜单栏 Agent（Python 3.9 + PyInstaller）
- 快捷键 `⌘⇧S` 触发区域截图
- AI 驱动提取用户昵称、订单号（P+18 位）、商品图片坐标
- 自动裁剪图片并上传飞书多维表格
- 自动创建多维表格记录（字段映射）
- 打包为独立 `.app` 应用

---

## Roadmap

- [ ] 支持更多电商平台（抖音、淘宝）
- [ ] 批量截图处理模式
- [ ] MCP Server 接口（供 Claude Code / OpenClaw 调用）
