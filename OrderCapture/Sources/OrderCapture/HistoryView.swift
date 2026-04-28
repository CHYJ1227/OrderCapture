import SwiftUI

// MARK: - 图片缓存
final class ImageCache {
    static let shared = ImageCache()
    private var cache = NSCache<NSURL, NSImage>()

    func image(for url: URL) -> NSImage? {
        cache.object(forKey: url as NSURL)
    }

    func setImage(_ image: NSImage, for url: URL) {
        cache.setObject(image, forKey: url as NSURL)
    }
}

// MARK: - 异步图片加载视图
struct AsyncImageView: View {
    let url: URL?
    @State private var image: NSImage?

    var body: some View {
        Group {
            if let image = image {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
            } else {
                Rectangle()
                    .fill(Color.gray.opacity(0.1))
                    .overlay(
                        ProgressView()
                            .scaleEffect(0.5)
                    )
            }
        }
        .onAppear {
            loadIfNeeded()
        }
        .onChange(of: url) { _ in loadIfNeeded() }
    }

    private func loadIfNeeded() {
        guard let url = url else { return }
        if let cached = ImageCache.shared.image(for: url) {
            self.image = cached
            return
        }
        DispatchQueue.global(qos: .userInitiated).async {
            let loaded = NSImage(contentsOf: url)
            if let loaded = loaded {
                ImageCache.shared.setImage(loaded, for: url)
                DispatchQueue.main.async {
                    self.image = loaded
                }
            }
        }
    }
}

struct HistoryView: View {
    @StateObject private var historyManager = HistoryManager.shared
    @State private var isPinned = false
    @State private var isSimplified = false
    @State private var showClearConfirmation = false
    
    /// 排序后的记录：失败状态优先显示，然后按时间倒序
    private var sortedRecords: [HistoryRecord] {
        historyManager.records.sorted { a, b in
            // 失败状态优先
            if a.status == .failure && b.status != .failure {
                return true
            }
            if a.status != .failure && b.status == .failure {
                return false
            }
            // 处理中状态次优先
            if a.status == .processing && b.status == .success {
                return true
            }
            if a.status == .success && b.status == .processing {
                return false
            }
            // 同状态按时间倒序（新的在前）
            return a.timestamp > b.timestamp
        }
    }
    
    var body: some View {
        VStack(spacing: 0) {
            // MARK: - Toolbar
            HStack {
                Text("历史记录")
                    .font(.headline)
                
                Spacer()
                
                // 简化模式切换
                Button(action: { isSimplified.toggle() }) {
                    Image(systemName: isSimplified ? "list.bullet.rectangle" : "list.bullet")
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
                .help(isSimplified ? "切换到详细模式" : "切换到精简模式")
                
                // 置顶按钮
                Button(action: togglePin) {
                    Image(systemName: isPinned ? "pin.fill" : "pin")
                        .foregroundColor(isPinned ? .accentColor : .secondary)
                }
                .buttonStyle(.plain)
                .help("置顶窗口")
                
                // 清空按钮
                Button(action: { showClearConfirmation = true }) {
                    Image(systemName: "trash")
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
                .help("清空记录")
                .alert("确认清空", isPresented: $showClearConfirmation) {
                    Button("清空", role: .destructive) { historyManager.clearAll() }
                    Button("取消", role: .cancel) {}
                } message: {
                    Text("确定要清空所有历史记录吗？此操作不可恢复。")
                }
            }
            .padding()
            .background(Color(NSColor.windowBackgroundColor).opacity(0.5)) // Toolbar 毛玻璃透视
            
            Divider()
            
            // MARK: - List
            if sortedRecords.isEmpty {
                VStack {
                    Spacer()
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.largeTitle)
                        .foregroundColor(.secondary)
                    Text("暂无记录")
                        .foregroundColor(.secondary)
                        .padding(.top, 8)
                    Spacer()
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(sortedRecords) { record in
                            if isSimplified {
                                SimplifiedHistoryRow(record: record)
                            } else {
                                HistoryRow(record: record)
                            }
                        }
                    }
                    .padding(12)
                }
                .scrollContentBackground(.hidden)
            }
        }
        .frame(minWidth: 350, minHeight: 400)
        .background(.ultraThinMaterial) // 全局毛玻璃背景
    }
    
    private func togglePin() {
        isPinned.toggle()
        if let window = NSApp.windows.first(where: { $0.title == "历史记录" }) {
            window.level = isPinned ? .floating : .normal
        }
    }
}

struct SimplifiedHistoryRow: View {
    let record: HistoryRecord
    @State private var isHovering = false
    
    var body: some View {
        HStack(spacing: 12) {
            StatusCapsule(status: record.status)
            
            Text(record.timestamp.formatted(date: .omitted, time: .shortened))
                .font(.caption2)
                .foregroundColor(.secondary)
                .monospacedDigit()
            
            if record.status == .success {
                let display = oneLineContent(record.resultText)
                Text(display)
                    .font(.caption)
                    .lineLimit(1)
                    .truncationMode(.tail)
            } else if record.status == .failure {
                Text(record.errorMessage ?? "失败")
                    .font(.caption)
                    .foregroundColor(.red)
                    .lineLimit(1)
            } else {
                Text("处理中...")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            // Action Buttons (Only visible on hover)
            if isHovering {
                HStack(spacing: 8) {
                    // Retry Button (only for failed records)
                    if record.status == .failure {
                        Button(action: {
                            CaptureManager.shared.retry(record: record)
                        }) {
                            Image(systemName: "arrow.clockwise.circle.fill")
                                .foregroundColor(.orange.opacity(0.8))
                        }
                        .buttonStyle(.plain)
                        .help("重试")
                    }
                    
                    // Delete Button
                    Button(action: {
                        HistoryManager.shared.deleteRecord(record)
                    }) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.secondary.opacity(0.8))
                    }
                    .buttonStyle(.plain)
                    .help("删除")
                }
                .transition(.opacity)
            }
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(NSColor.controlBackgroundColor).opacity(0.5))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.primary.opacity(isHovering ? 0.1 : 0), lineWidth: 1)
        )
        .onHover { hover in
            withAnimation(.easeInOut(duration: 0.2)) {
                isHovering = hover
            }
        }
        .onTapGesture {
            if let url = record.fullImageURL {
                NSWorkspace.shared.open(url)
            }
        }
    }
    
    private func oneLineContent(_ text: String?) -> String {
        guard let text = text else { return "" }
        return text.replacingOccurrences(of: "\n", with: " ")
    }
}

struct HistoryRow: View {
    let record: HistoryRecord
    @State private var isHovering = false
    
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            // Thumbnail
            ZStack {
                if let url = record.fullImageURL {
                    AsyncImageView(url: url)
                } else {
                    Rectangle()
                        .fill(Color.gray.opacity(0.1))
                        .overlay(Text("无图").font(.caption2).foregroundColor(.secondary))
                }
            }
            .frame(width: 80, height: 80)
            .cornerRadius(6)
            .shadow(radius: 1)
            .onTapGesture {
                if let url = record.fullImageURL {
                    NSWorkspace.shared.open(url)
                }
            }
            
            VStack(alignment: .leading, spacing: 6) {
                // Header
                HStack {
                    StatusCapsule(status: record.status)
                    Text(record.timestamp.formatted(date: .omitted, time: .standard))
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .monospacedDigit()
                    
                    Spacer()
                    
                    // Delete Button (Hover only)
                    if isHovering {
                        Button(action: {
                            HistoryManager.shared.deleteRecord(record)
                        }) {
                            Image(systemName: "trash")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                        }
                        .buttonStyle(.plain)
                        .transition(.opacity)
                    }
                }
                
                // Content
                if record.status == .success {
                    if let text = record.resultText, text.contains("|") {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(text.components(separatedBy: "|"), id: \.self) { part in
                                Text(part.trimmingCharacters(in: .whitespaces))
                                    .font(.system(size: 12))
                                    .foregroundColor(.primary)
                                    .fixedSize(horizontal: false, vertical: true) // 允许换行
                            }
                        }
                    } else {
                        Text(record.resultText ?? "无内容")
                            .font(.system(size: 12))
                            .foregroundColor(.primary)
                            .lineLimit(3)
                            .textSelection(.enabled)
                    }
                } else if record.status == .failure {
                    Text(record.errorMessage ?? "未知错误")
                        .font(.system(size: 12))
                        .foregroundColor(.red)
                        .lineLimit(3)
                        .textSelection(.enabled)
                } else {
                    Text("AI 正在识别中...")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                        .italic()
                }
                
                Spacer()
                
                // Actions
                if isHovering {
                    HStack(spacing: 8) {
                        if record.status == .failure || record.status == .success {
                            Button(action: {
                                CaptureManager.shared.retry(record: record)
                            }) {
                                Label("重试", systemImage: "arrow.clockwise")
                                    .font(.system(size: 11, weight: .medium))
                            }
                            .buttonStyle(.bordered)
                            .tint(.orange)
                            .controlSize(.small)
                        }
                        
                        if record.status == .failure {
                            Button(action: {
                                if let imagePath = record.fullImageURL?.path {
                                    NotificationCenter.default.post(
                                        name: .showManualInputWindow,
                                        object: nil,
                                        userInfo: [
                                            "imagePath": imagePath,
                                            "recordID": record.id,
                                            "username": NSNull(),
                                            "rawOrderId": NSNull()
                                        ]
                                    )
                                }
                            }) {
                                Label("手动填写", systemImage: "pencil.line")
                                    .font(.system(size: 11, weight: .medium))
                            }
                            .buttonStyle(.bordered)
                            .tint(.blue)
                            .controlSize(.small)
                        } else if record.status == .success {
                            Button(action: {
                                let textToCopy = record.resultText ?? ""
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(textToCopy, forType: .string)
                            }) {
                                Label("复制", systemImage: "doc.on.doc")
                                    .font(.system(size: 11, weight: .medium))
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color(NSColor.controlBackgroundColor).opacity(0.6))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.primary.opacity(isHovering ? 0.1 : 0), lineWidth: 1)
        )
        .onHover { hover in
            withAnimation(.easeInOut(duration: 0.2)) {
                isHovering = hover
            }
        }
    }
}

// MARK: - Components
struct StatusCapsule: View {
    let status: HistoryRecord.Status
    
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: iconName)
                .font(.system(size: 8, weight: .bold))
            if status == .failure {
                Text("失败")
                    .font(.system(size: 9, weight: .bold))
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(backgroundColor)
        .foregroundColor(foregroundColor)
        .clipShape(Capsule())
    }
    
    var iconName: String {
        switch status {
        case .processing: return "hourglass"
        case .success: return "checkmark"
        case .failure: return "xmark"
        }
    }
    
    var backgroundColor: Color {
        switch status {
        case .processing: return Color.yellow.opacity(0.2)
        case .success: return Color.green.opacity(0.2)
        case .failure: return Color.red.opacity(0.2)
        }
    }
    
    var foregroundColor: Color {
        switch status {
        case .processing: return .yellow
        case .success: return .green
        case .failure: return .red
        }
    }
}
