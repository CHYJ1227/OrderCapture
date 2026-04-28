import SwiftUI
import AppKit

// MARK: - 日志管理Tab
struct LogManagementTab: View {
    @State private var logContent: String = ""
    @State private var logFileSize: String = "0 KB"
    @State private var isLoading = false
    
    // 使用 Logger 中的路径，避免直接访问桌面
    private var logFilePath: String {
        Logger.shared.logFilePath
    }
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // 标题
                HStack {
                    Text("日志管理")
                        .font(.title2)
                        .fontWeight(.semibold)
                    
                    Spacer()
                    
                    Text("文件大小: \(logFileSize)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
                Divider()
                
                // 操作按钮
                HStack(spacing: 12) {
                    Button(action: loadLog) {
                        Label("刷新日志", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(.bordered)
                    
                    Button(action: openLogFile) {
                        Label("在Finder中打开", systemImage: "folder")
                    }
                    .buttonStyle(.bordered)
                    
                    Spacer()
                    
                    Button(role: .destructive, action: clearLog) {
                        Label("清空日志", systemImage: "trash")
                    }
                    .buttonStyle(.borderedProminent)
                }
                
                // 日志内容显示
                GroupBox("日志内容") {
                    if isLoading {
                        ProgressView("加载中...")
                            .frame(maxWidth: .infinity, minHeight: 300)
                    } else if logContent.isEmpty {
                        Text("日志为空")
                            .foregroundColor(.secondary)
                            .frame(maxWidth: .infinity, minHeight: 300)
                    } else {
                        ScrollView {
                            Text(logContent)
                                .font(.system(size: 11, design: .monospaced))
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(8)
                        }
                        .frame(minHeight: 300, maxHeight: 500)
                        .background(Color(NSColor.textBackgroundColor))
                        .cornerRadius(4)
                    }
                }
                
                // 说明文字
                VStack(alignment: .leading, spacing: 8) {
                    Text("说明：")
                        .font(.caption)
                        .fontWeight(.semibold)
                    
                    HStack(alignment: .top) {
                        Text("•")
                        Text("日志文件位于: ~/Library/Application Support/OrderCapture/")
                    }
                    .font(.caption)
                    
                    HStack(alignment: .top) {
                        Text("•")
                        Text("日志包含AI识别、飞书上传等所有操作记录")
                    }
                    .font(.caption)
                    
                    HStack(alignment: .top) {
                        Text("•")
                        Text("调试问题时可将日志发送给开发者")
                    }
                    .font(.caption)
                }
                .foregroundColor(.secondary)
                .padding()
                .background(Color(NSColor.controlBackgroundColor).opacity(0.5))
                .cornerRadius(8)
            }
            .padding()
        }
        .onAppear {
            loadLog()
        }
    }
    
    private func loadLog() {
        isLoading = true
        DispatchQueue.global(qos: .userInitiated).async {
            var content: String
            let size: String
            
            if FileManager.default.fileExists(atPath: logFilePath) {
                // 只读取最后100KB，避免大文件卡住
                let maxBytes = 100 * 1024  // 100KB
                
                if let attributes = try? FileManager.default.attributesOfItem(atPath: logFilePath),
                   let fileSize = attributes[.size] as? UInt64 {
                    size = ByteCountFormatter.string(fromByteCount: Int64(fileSize), countStyle: .file)
                    
                    if fileSize > maxBytes {
                        // 大文件只读最后100KB
                        if let handle = FileHandle(forReadingAtPath: logFilePath) {
                            let offset = fileSize - UInt64(maxBytes)
                            handle.seek(toFileOffset: offset)
                            let data = handle.readDataToEndOfFile()
                            handle.closeFile()
                            
                            content = String(data: data, encoding: .utf8) ?? "无法读取日志文件"
                            // 跳过第一行（可能是截断的行）
                            if let newlineIndex = content.firstIndex(of: "\n") {
                                content = "⚠️ 日志过大，只显示最后部分...\n\n" + String(content[content.index(after: newlineIndex)...])
                            }
                        } else {
                            content = "无法读取日志文件"
                        }
                    } else {
                        // 小文件直接读取
                        content = (try? String(contentsOfFile: logFilePath)) ?? "无法读取日志文件"
                    }
                } else {
                    content = (try? String(contentsOfFile: logFilePath)) ?? "无法读取日志文件"
                    size = "未知"
                }
            } else {
                content = "日志文件不存在"
                size = "0 KB"
            }
            
            DispatchQueue.main.async {
                self.logContent = content
                self.logFileSize = size
                self.isLoading = false
            }
        }
    }
    
    private func clearLog() {
        do {
            try "".write(toFile: logFilePath, atomically: true, encoding: .utf8)
            loadLog()
            
            // 显示成功提示
            let alert = NSAlert()
            alert.messageText = "日志已清空"
            alert.informativeText = "日志文件已成功清空"
            alert.alertStyle = .informational
            alert.addButton(withTitle: "确定")
            alert.runModal()
        } catch {
            let alert = NSAlert()
            alert.messageText = "清空失败"
            alert.informativeText = error.localizedDescription
            alert.alertStyle = .warning
            alert.addButton(withTitle: "确定")
            alert.runModal()
        }
    }
    
    private func openLogFile() {
        if FileManager.default.fileExists(atPath: logFilePath) {
            NSWorkspace.shared.selectFile(logFilePath, inFileViewerRootedAtPath: "")
        }
    }
}
