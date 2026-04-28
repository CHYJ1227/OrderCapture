import Foundation
import AppKit
import UserNotifications
import SwiftUI

// MARK: - Processing Errors
enum ProcessingError: LocalizedError {
    case orderIdValidationFailed(rawValue: String?)
    case duplicateOrderId(orderId: String)
    case orderIdMismatch(primary: String, secondary: String)
    case secondaryVerificationFailed(orderId: String)
    
    var errorDescription: String? {
        switch self {
        case .orderIdValidationFailed(let rawValue):
            if let raw = rawValue {
                return "订单号格式校验失败，AI返回: \(raw)"
            }
            return "未识别到订单号"
        case .duplicateOrderId(let orderId):
            return "重复订单: \(orderId) 已存在"
        case .orderIdMismatch(let primary, let secondary):
            return "订单号验证不一致：主AI(\(primary)) vs 辅AI(\(secondary))，请手动确认"
        case .secondaryVerificationFailed(let orderId):
            return "辅助AI验证失败，主AI识别: \(orderId)，请手动确认"
        }
    }
}

// MARK: - Logger (线程安全)
class Logger {
    static let shared = Logger()
    private let logFileURL: URL
    private let logQueue = DispatchQueue(label: "com.ordercapture.logger", qos: .utility)

    private init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let appFolder = appSupport.appendingPathComponent("OrderCapture")

        try? FileManager.default.createDirectory(at: appFolder, withIntermediateDirectories: true)

        self.logFileURL = appFolder.appendingPathComponent("order_capture.log")
    }

    func log(_ message: String) {
        let timestamp = ISO8601DateFormatter().string(from: Date())
        let logMessage = "[\(timestamp)] \(message)\n"
        let data = Data(logMessage.utf8)
        let fileURL = logFileURL

        logQueue.async {
            if FileManager.default.fileExists(atPath: fileURL.path) {
                if let fileHandle = try? FileHandle(forWritingTo: fileURL) {
                    fileHandle.seekToEndOfFile()
                    fileHandle.write(data)
                    fileHandle.closeFile()
                }
            } else {
                try? data.write(to: fileURL)
            }
        }
    }

    /// 获取日志文件路径（供设置界面使用）
    var logFilePath: String {
        return logFileURL.path
    }
}

class CaptureManager: NSObject, ObservableObject {
    static let shared = CaptureManager()

    // 互斥截屏状态 (不能同时开两个截屏)
    @Published var isScreenshotting = false
    // 后台处理任务计数
    @Published var processingTasksCount = 0

    // 兼容 UI 显示的计算属性
    var isProcessing: Bool {
        return isScreenshotting || processingTasksCount > 0
    }

    private override init() {
        super.init()
        requestNotificationPermission()
    }

    private func requestNotificationPermission() {
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, error in
            Logger.shared.log("Notification permission: \(granted), error: \(String(describing: error))")
        }
    }
    
    @MainActor
    func captureAndProcess() {
        guard !isScreenshotting else { return }
        
        Logger.shared.log("Starting capture process")
        
        // 检查配置
        guard AppSettings.shared.isConfigured else {
            showNotification(title: "请先配置", message: "请在设置中填写 API 配置")
            NotificationCenter.default.post(name: .openSettingsWindow, object: nil)
            return
        }
        
        isScreenshotting = true
        
        Task {
            do {
                guard let tempScreenshotPath = try await ScreenCapture.captureRegion() else {
                    // 检查是否因为缺少权限导致截图失败
                    if !CGPreflightScreenCaptureAccess() {
                        showNotification(title: "需要屏幕录制权限", message: "请在系统设置中授权屏幕录制权限")
                        // 打开设置页面
                        PermissionManager.shared.openScreenRecordingSettings()
                    }
                    await MainActor.run { isScreenshotting = false }
                    return
                }
                
                Logger.shared.log("Screenshot captured: \(tempScreenshotPath)")
                
                // 1. 立即归档到历史记录 (文件会被移动到沙盒)
                guard let record = HistoryManager.shared.addRecord(tempImagePath: tempScreenshotPath),
                      let persistentPath = record.fullImageURL?.path else {
                    Logger.shared.log("Failed to create history record or get persistent path")
                    await MainActor.run { isScreenshotting = false }
                    return
                }
                
                await MainActor.run { 
                    isScreenshotting = false
                    processingTasksCount += 1
                }
                
                // 使用持久化路径进行处理
                processScreenshot(path: persistentPath, recordID: record.id)
                
            } catch {
                await MainActor.run { isScreenshotting = false }
                let errorMsg = error.localizedDescription
                Logger.shared.log("Capture failed: \(errorMsg)")
                showNotification(title: "截图失败", message: errorMsg)
            }
        }
    }
    
    // 重试功能
    func retry(record: HistoryRecord) {
        guard let imagePath = record.fullImageURL?.path, FileManager.default.fileExists(atPath: imagePath) else {
            showNotification(title: "无法重试", message: "原始图片文件已丢失")
            return
        }
        
        Logger.shared.log("Retrying record: \(record.id)")
        
        Task {
            await MainActor.run { processingTasksCount += 1 }
            // 重置状态
            HistoryManager.shared.updateStatus(id: record.id, status: .processing, errorMessage: nil)
            processScreenshot(path: imagePath, recordID: record.id)
        }
    }
    
    private func processScreenshot(path imagePath: String, recordID: UUID? = nil) {
        Task.detached(priority: .userInitiated) { [weak self] in
            guard let self = self else { return }
            
            do {
                let totalStartTime = Date()
                Logger.shared.log("Processing screenshot... (Record: \(String(describing: recordID)))")
                
                // 2. AI 识别
                let result = try await AIProviderAPI.analyzeScreenshot(imagePath: imagePath)
                Logger.shared.log("AI Analysis done. User: \(result.username ?? "nil"), Order: \(result.orderId ?? "nil")")
                
                // 3. 校验必要字段：订单号必须存在且格式正确
                guard let orderId = result.orderId else {
                    throw ProcessingError.orderIdValidationFailed(rawValue: result.rawOrderId)
                }
                
                // 4. 辅助AI验证订单号
                Logger.shared.log("🔄 辅助AI验证中...")
                let verifiedOrderId = try await AIProviderAPI.verifyOrderId(imagePath: imagePath)
                Logger.shared.log("辅助AI返回: \(verifiedOrderId ?? "nil")")
                
                // 5. 对比两次结果
                if let verified = verifiedOrderId {
                    if verified != orderId {
                        // 两次结果不一致，需要手动确认
                        throw ProcessingError.orderIdMismatch(primary: orderId, secondary: verified)
                    }
                    // 两次结果一致，继续
                } else if AppSettings.shared.secondaryAIConfig != nil {
                    // 辅助AI已配置但返回nil（识别失败），需要手动确认
                    throw ProcessingError.secondaryVerificationFailed(orderId: orderId)
                }
                // 如果未配置辅助AI，跳过验证
                
                // 6. 重复订单检测（调试模式下跳过）
                if !AppSettings.shared.debugMode {
                    if HistoryManager.shared.containsOrderId(orderId) {
                        throw ProcessingError.duplicateOrderId(orderId: orderId)
                    }
                } else {
                    Logger.shared.log("🔧 调试模式：跳过重复订单检测")
                }
                
                // 4. 裁剪图片（如果有）
                var croppedImagePath: String? = nil
                if let bbox = result.imageBBox {
                    croppedImagePath = try ScreenCapture.cropImage(imagePath: imagePath, bbox: bbox)
                }
                
                // 5. 上传到飞书
                var fileToken: String? = nil
                if let croppedPath = croppedImagePath {
                    fileToken = try await FeishuAPI.uploadImage(imagePath: croppedPath)
                    Logger.shared.log("Image uploaded to Feishu. Token: \(fileToken ?? "")")
                } else {
                    // 如果没有裁剪，尝试上传原图 (虽然通常都有 bbox)
                    // fileToken = try await FeishuAPI.uploadImage(imagePath: imagePath)
                }
                
                // 6. 创建记录
                try await FeishuAPI.createRecord(
                    username: result.username ?? "未识别",
                    orderId: orderId,
                    fileToken: fileToken
                )
                Logger.shared.log("Record created successfully")
                
                // 更新历史记录状态：成功
                let resultText = "用户: \(result.username ?? "-") | 订单: \(result.orderId ?? "-")"
                if let id = recordID {
                    HistoryManager.shared.updateStatus(id: id, status: .success, resultText: resultText)
                }
                
                // 调试模式标记
                let title = AppSettings.shared.debugMode ? "[调试] 保存成功" : "保存成功"
                
                let totalElapsed = Date().timeIntervalSince(totalStartTime)
                Logger.shared.log("⏱️ 总处理耗时: \(String(format: "%.2f", totalElapsed))秒")
                
                await self.showNotification(
                    title: title,
                    message: resultText,
                    isSuccess: true,
                    recordId: recordID
                )
                
                // 清理临时文件 (croppedImage)
                // 注意：原图 imagePath 现在是持久化路径，不能删！
                if let croppedPath = croppedImagePath {
                    try? FileManager.default.removeItem(atPath: croppedPath)
                }
                
            } catch {
                let errorMsg = error.localizedDescription
                Logger.shared.log("Processing failed: \(errorMsg)")
                
                // 更新历史记录状态：失败
                if let id = recordID {
                    HistoryManager.shared.updateStatus(id: id, status: .failure, errorMessage: errorMsg)
                }
                
                await self.showNotification(title: "处理失败", message: errorMsg, isSuccess: false, recordId: recordID)
            }
            
            await MainActor.run {
                self.processingTasksCount -= 1
            }
        }
    }
    
    private func showNotification(title: String, message: String, isSuccess: Bool = true, recordId: UUID? = nil) {
        
        // ========== 播放系统音效（独立于通知） ==========
        // 使用 NSSound 播放 macOS 内置音效，确保声音一定会响
        playSystemSound(isSuccess: isSuccess)
        
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = message
        
        // 通知本身不播放声音，完全由 NSSound 控制
        // 这样避免了重叠播放（通知音 + NSSound）
        content.sound = nil
        
        // 携带recordId用于点击跳转
        if let recordId = recordId {
            content.userInfo = ["recordId": recordId.uuidString]
        }
        
        // 设置分类以便处理点击
        content.categoryIdentifier = "ORDER_RESULT"
        
        let request = UNNotificationRequest(
            identifier: UUID().uuidString,
            content: content,
            trigger: nil
        )
        
        UNUserNotificationCenter.current().add(request) { error in
            if let error = error {
                Logger.shared.log("Notification failed to add: \(error)")
            }
        }
    }
    
    /// 播放系统音效
    /// - Parameter isSuccess: true 播放成功音效，false 播放失败警告音
    private func playSystemSound(isSuccess: Bool) {
        // macOS 系统音效位于 /System/Library/Sounds/
        // 成功: Glass, Ping, Pop, Purr, Tink
        // 失败/警告: Basso, Blow, Bottle, Frog, Funk, Hero, Morse, Sosumi, Submarine
        let soundName = isSuccess ? "Glass" : "Basso"
        
        if let sound = NSSound(named: NSSound.Name(soundName)) {
            sound.play()
        } else {
            // 后备：使用系统 beep
            NSSound.beep()
        }
    }
}

extension Notification.Name {
    static let openSettingsWindow = Notification.Name("openSettingsWindow")
    static let openHistoryWindow = Notification.Name("openHistoryWindow")
    static let showManualInputWindow = Notification.Name("showManualInputWindow")
}
