import Cocoa
import AppKit
import AudioToolbox

/// 冻结截图窗口 - 实现专业截图软件的界面冻结效果
class FrozenScreenshotWindow: NSWindow {
    private var screenshotImage: NSImage
    private var selectionView: SelectionOverlayView?
    private var completionHandler: ((NSImage?) -> Void)?
    private var timeoutTimer: Timer?  // 超时自动关闭
    private var eventMonitor: Any?  // 键盘事件监视器
    
    init(screenshot: NSImage, screenRect: CGRect) {
        self.screenshotImage = screenshot
        
        super.init(
            contentRect: screenRect,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        
        // 设置窗口位置到目标屏幕
        self.setFrame(screenRect, display: true)
        
        // 使用非常高的窗口层级，确保在所有普通窗口之上
        // .screenSaver (1000) 比 .floating (3) 高很多，能覆盖大多数应用窗口
        self.level = .screenSaver
        self.backgroundColor = .clear
        self.isOpaque = false
        self.hasShadow = false
        self.ignoresMouseEvents = false
        
        // 设置窗口行为：
        // - canJoinAllSpaces: 在所有桌面空间中显示
        // - fullScreenAuxiliary: 可以覆盖全屏应用
        // - stationary: 不随桌面切换移动
        self.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        
        // 关键修复：禁用窗口动画，防止出现“缩放”视觉效果
        self.animationBehavior = .none
        
        setupUI()
        setupTimeout()
    }
    
    /// 设置UI
    private func setupUI() {
        // 创建选择覆盖层
        // 关键修复：View 的 frame 应该是相对于 Window 的（从 0,0 开始）
        // 如果直接用 self.frame（屏幕坐标），在副屏（可能有负坐标）上会导致 View 偏移出窗口
        var contentRect = NSRect(origin: .zero, size: self.frame.size)
        
        selectionView = SelectionOverlayView(frame: contentRect)
        selectionView?.backgroundImage = screenshotImage
        selectionView?.onCancel = { [weak self] in
            self?.cancel()
        }
        selectionView?.onComplete = { [weak self] selectedRect in
            self?.completeWithSelection(selectedRect)
        }
        
        self.contentView = selectionView
    }
    
    /// 设置超时保护（2分钟自动关闭）
    private func setupTimeout() {
        timeoutTimer = Timer.scheduledTimer(withTimeInterval: 120, repeats: false) { [weak self] _ in
            Logger.shared.log("⏱️ 截图窗口超时自动关闭")
            self?.cancel()
        }
    }
    
    /// 显示截图窗口
    func show(completion: @escaping (NSImage?) -> Void) {
        self.completionHandler = completion
        
        // 重要：先激活应用，再显示窗口，避免其他窗口抢占焦点
        NSApp.activate(ignoringOtherApps: true)
        
        // 短暂延迟确保激活生效
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            guard let self = self else { return }
            
            // 强制将窗口置于最前并成为 key window
            self.orderFrontRegardless()
            self.makeKey()
            
            // 让view成为第一响应者以接收键盘事件
            self.makeFirstResponder(self.selectionView)
            
            // 再次确保激活状态（双重保障）
            NSApp.activate(ignoringOtherApps: true)
        }
        
        // 使用本地事件监视器捕获ESC键（最可靠的方式）
        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 {  // ESC
                self?.cancel()
                return nil  // 消费这个事件
            }
            return event
        }
    }
    
    /// 取消截图
    private func cancel() {
        // 清理事件监视器
        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
            eventMonitor = nil
        }
        
        timeoutTimer?.invalidate()
        timeoutTimer = nil
        
        let handler = completionHandler
        completionHandler = nil
        
        // 先关闭窗口
        self.close()
        
        // 延迟调用handler，确保窗口完全清理
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            handler?(nil)
        }
    }
    
    /// 完成选择
    private func completeWithSelection(_ rect: CGRect) {
        // 清理事件监视器
        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
            eventMonitor = nil
        }
        
        timeoutTimer?.invalidate()
        timeoutTimer = nil
        
        // ========== 播放截图完成音效 ==========
        // 已在 SelectionOverlayView 中播放，此处不再重复
        
        guard let cgImage = screenshotImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            let handler = completionHandler
            completionHandler = nil
            self.close()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                handler?(nil)
            }
            return
        }
        
        // 计算缩放比例（Retina屏幕 cgImage 可能是 2x）
        let imageWidth = CGFloat(cgImage.width)
        let imageHeight = CGFloat(cgImage.height)
        let screenWidth = screenshotImage.size.width
        let screenHeight = screenshotImage.size.height
        
        let scaleX = imageWidth / screenWidth
        let scaleY = imageHeight / screenHeight
        
        // 转换坐标（rect已经是CGImage坐标系：左上角为原点）
        let scaledRect = CGRect(
            x: rect.origin.x * scaleX,
            y: rect.origin.y * scaleY,
            width: rect.width * scaleX,
            height: rect.height * scaleY
        )
        
        // 裁剪选中区域
        let croppedImage: NSImage?
        if let croppedCGImage = cgImage.cropping(to: scaledRect) {
            croppedImage = NSImage(cgImage: croppedCGImage, size: NSSize(width: rect.width, height: rect.height))
        } else {
            croppedImage = nil
        }
        
        let handler = completionHandler
        completionHandler = nil
        
        // 先关闭窗口
        self.close()
        
        // 延迟调用handler，确保窗口完全清理
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            handler?(croppedImage)
        }
    }
}

/// 选择覆盖层视图
class SelectionOverlayView: NSView {
    var backgroundImage: NSImage?
    var onCancel: (() -> Void)?
    var onComplete: ((CGRect) -> Void)?
    
    private var startPoint: CGPoint?
    private var currentPoint: CGPoint?
    private var isDragging = false
    
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupTrackingArea()
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    private func setupTrackingArea() {
        let trackingArea = NSTrackingArea(
            rect: bounds,
            options: [.activeAlways, .mouseMoved, .mouseEnteredAndExited],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(trackingArea)
    }
    
    override func mouseDown(with event: NSEvent) {
        startPoint = convert(event.locationInWindow, from: nil)
        currentPoint = startPoint
        isDragging = true
        needsDisplay = true
    }
    
    override func mouseDragged(with event: NSEvent) {
        guard isDragging else { return }
        currentPoint = convert(event.locationInWindow, from: nil)
        needsDisplay = true
    }
    
    override func mouseUp(with event: NSEvent) {
        guard isDragging,
              let start = startPoint,
              let end = currentPoint else {
            isDragging = false
            return
        }
        
        isDragging = false
        
        // 计算选择区域
        let minX = min(start.x, end.x)
        let minY = min(start.y, end.y)
        let maxX = max(start.x, end.x)
        let maxY = max(start.y, end.y)
        
        let width = maxX - minX
        let height = maxY - minY
        
            // 最小尺寸检查（避免误点击）
        if width > 10 && height > 10 {
            // 播放快门音效 (使用 Tink 模拟，确保可靠性)
            NSSound(named: "Tink")?.play()
            
            // 转换坐标系（NSView坐标系是左下角为原点，但CGImage是左上角）
            let flippedY = bounds.height - maxY
            let selectedRect = CGRect(x: minX, y: flippedY, width: width, height: height)
            onComplete?(selectedRect)
        }
    }
    
    override func keyDown(with event: NSEvent) {
        // ESC键取消
        if event.keyCode == 53 {
            onCancel?()
        }
    }
    
    override var acceptsFirstResponder: Bool {
        return true
    }
    
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        
        guard let image = backgroundImage else { return }
        
        // 计算选择区域（如果有）
        var selectionRect: CGRect? = nil
        if let start = startPoint, let end = currentPoint, isDragging {
            let minX = min(start.x, end.x)
            let minY = min(start.y, end.y)
            let maxX = max(start.x, end.x)
            let maxY = max(start.y, end.y)
            selectionRect = CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
        }
        
        // ========== 关键修复 ==========
        // 采用正确的绘制顺序，确保窗口完全不透明，底层内容不会透出来：
        // 1. 先绘制完整的截图作为背景（覆盖整个窗口）
        // 2. 在选区之外绘制遮罩（使用 clip 限制绘制区域）
        
        // 第一步：绘制完整截图（这确保了整个窗口是不透明的）
        image.draw(in: bounds)
        
        // 第二步：绘制遮罩（在选区外的区域）
        if let selection = selectionRect {
            // 保存图形上下文状态
            NSGraphicsContext.saveGraphicsState()
            
            // 创建一个路径：整个bounds减去选区
            let maskPath = NSBezierPath(rect: bounds)
            let selectionPath = NSBezierPath(rect: selection)
            maskPath.append(selectionPath.reversed)  // 挖空选区
            
            // 使用这个路径作为裁剪区域
            maskPath.addClip()
            
            // 在裁剪区域内绘制遮罩
            NSColor(white: 0, alpha: 0.3).setFill()
            bounds.fill()
            
            // 恢复图形上下文状态
            NSGraphicsContext.restoreGraphicsState()
            
            // 绘制选择框边框
            NSColor.white.setStroke()
            let borderPath = NSBezierPath(rect: selection)
            borderPath.lineWidth = 2
            borderPath.stroke()
            
            // 绘制尺寸提示
            let width = Int(selection.width)
            let height = Int(selection.height)
            let sizeText = "\(width) × \(height)"
            
            let attributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 12),
                .foregroundColor: NSColor.white,
                .backgroundColor: NSColor(white: 0, alpha: 0.7)
            ]
            
            let textSize = sizeText.size(withAttributes: attributes)
            let textRect = CGRect(
                x: selection.maxX - textSize.width - 5,
                y: selection.minY - textSize.height - 5,
                width: textSize.width + 4,
                height: textSize.height + 4
            )
            
            sizeText.draw(in: textRect, withAttributes: attributes)
        } else {
            // 没有选区时，整个区域都绘制遮罩
            NSColor(white: 0, alpha: 0.3).setFill()
            bounds.fill()
        }
        
        // 绘制提示文字
        if !isDragging {
            let hintText = "拖动鼠标框选区域 | ESC取消"
            let attributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 14),
                .foregroundColor: NSColor.white,
                .backgroundColor: NSColor(white: 0, alpha: 0.6)
            ]
            
            let textSize = hintText.size(withAttributes: attributes)
            let textRect = CGRect(
                x: (bounds.width - textSize.width) / 2,
                y: bounds.height - textSize.height - 20,
                width: textSize.width + 10,
                height: textSize.height + 6
            )
            
            hintText.draw(in: textRect, withAttributes: attributes)
        }
    }
}
