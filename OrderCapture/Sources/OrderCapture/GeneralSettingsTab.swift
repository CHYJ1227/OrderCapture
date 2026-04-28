import SwiftUI
import AppKit

// MARK: - 通用设置Tab（权限、主题、导入导出）
struct GeneralSettingsTab: View {
    @ObservedObject private var settings = AppSettings.shared
    @ObservedObject private var permissionManager = PermissionManager.shared
    @State private var importExportMessage: String?
    @State private var isSuccess = false
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // 权限状态
                GroupBox(label: Label("权限状态", systemImage: "shield.checkered")) {
                    VStack(alignment: .leading, spacing: 12) {
                        // 屏幕录制权限
                        HStack {
                            Image(systemName: permissionManager.screenRecordingGranted ? "checkmark.circle.fill" : "xmark.circle.fill")
                                .foregroundColor(permissionManager.screenRecordingGranted ? .green : .red)
                            Text("屏幕录制")
                            Text("(必需)")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Spacer()
                            if !permissionManager.screenRecordingGranted {
                                Button("请求授权") {
                                    permissionManager.requestScreenRecordingPermission()
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                            }
                            Button("打开设置") {
                                permissionManager.openScreenRecordingSettings()
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                        
                        // 辅助功能权限
                        HStack {
                            Image(systemName: permissionManager.accessibilityGranted ? "checkmark.circle.fill" : "xmark.circle.fill")
                                .foregroundColor(permissionManager.accessibilityGranted ? .green : .orange)
                            Text("辅助功能")
                            Text("(推荐)")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Spacer()
                            if !permissionManager.accessibilityGranted {
                                Button("请求授权") {
                                    permissionManager.requestAccessibilityPermission()
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                            }
                            Button("打开设置") {
                                permissionManager.openAccessibilitySettings()
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                        
                        // 通知权限
                        HStack {
                            Image(systemName: permissionManager.notificationGranted ? "checkmark.circle.fill" : "xmark.circle.fill")
                                .foregroundColor(permissionManager.notificationGranted ? .green : .orange)
                            Text("通知")
                            Text("(可选)")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Spacer()
                            if !permissionManager.notificationGranted {
                                Button("请求授权") {
                                    permissionManager.requestNotificationPermission()
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                            }
                            Button("打开设置") {
                                permissionManager.openNotificationSettings()
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                        
                        Divider()
                        
                        HStack {
                            Button("刷新状态") {
                                permissionManager.checkAllPermissions()
                            }
                            .buttonStyle(.bordered)
                            
                            if permissionManager.screenRecordingGranted {
                                Text("✅ 核心权限已授权")
                                    .font(.caption)
                                    .foregroundColor(.green)
                            } else {
                                Text("⚠️ 请先授权屏幕录制权限")
                                    .font(.caption)
                                    .foregroundColor(.orange)
                            }
                        }
                    }
                    .padding(8)
                }
                
                // 主题设置
                GroupBox(label: Label("外观", systemImage: "paintbrush")) {
                    HStack {
                        Text("主题模式")
                        Spacer()
                        Picker("", selection: $settings.themeMode) {
                            ForEach(AppSettings.ThemeMode.allCases, id: \.self) { mode in
                                Text(mode.rawValue).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 220)
                    }
                    .padding(8)
                }
                
                // 配置导入/导出
                GroupBox(label: Label("配置管理", systemImage: "doc.badge.gearshape")) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("导出配置可以备份所有设置，导入配置可以快速恢复或迁移到新电脑")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        
                        HStack(spacing: 12) {
                            Button("导出配置") {
                                exportConfig()
                            }
                            .buttonStyle(.bordered)
                            
                            Button("导入配置") {
                                importConfig()
                            }
                            .buttonStyle(.bordered)
                        }
                        
                        if let message = importExportMessage {
                            Text(message)
                                .font(.caption)
                                .foregroundColor(isSuccess ? .green : .red)
                        }
                    }
                    .padding(8)
                }
                
                Spacer()
            }
            .padding()
        }
        .onAppear {
            permissionManager.checkAllPermissions()
            settings.applyTheme()
        }
    }
    
    private func exportConfig() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "OrderCapture_Config.json"
        panel.allowedContentTypes = [.json]
        
        if panel.runModal() == .OK, let url = panel.url {
            if let data = settings.exportConfig() {
                do {
                    try data.write(to: url)
                    importExportMessage = "✅ 配置已导出到: \(url.lastPathComponent)"
                    isSuccess = true
                } catch {
                    importExportMessage = "❌ 导出失败: \(error.localizedDescription)"
                    isSuccess = false
                }
            }
        }
    }
    
    private func importConfig() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        
        if panel.runModal() == .OK, let url = panel.urls.first {
            do {
                let data = try Data(contentsOf: url)
                try settings.importConfig(from: data)
                importExportMessage = "✅ 配置导入成功！"
                isSuccess = true
            } catch {
                importExportMessage = "❌ 导入失败: \(error.localizedDescription)"
                isSuccess = false
            }
        }
    }
}
