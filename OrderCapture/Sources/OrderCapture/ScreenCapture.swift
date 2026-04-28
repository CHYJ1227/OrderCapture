import Foundation
import AppKit

struct ScreenCapture {
    
    // 保持对窗口的强引用，防止过早释放
    private static var activeFrozenWindow: FrozenScreenshotWindow?
    
    /// 使用冻结截图窗口进行区域截图
    static func captureRegion() async throws -> String? {
        return await withCheckedContinuation { continuation in
            DispatchQueue.main.async {
                // ========== 权限检查 ==========
                // 如果没有屏幕录制权限，CGDisplayCreateImage 会返回只有桌面的图片
                // 这会导致用户困惑，所以在截图前检查权限
                if !CGPreflightScreenCaptureAccess() {
                    Logger.shared.log("⚠️ 未获得屏幕录制权限，无法截图")
                    // 不在这里请求权限（会导致重复弹窗），只返回 nil
                    // 由 CaptureManager 显示通知提示用户
                    continuation.resume(returning: nil)
                    return
                }
                
                // 获取鼠标所在的显示器（而不是主显示器）
                let mouseLocation = NSEvent.mouseLocation
                var targetScreen: NSScreen? = nil
                
                // 找到鼠标所在的屏幕
                for screen in NSScreen.screens {
                    if screen.frame.contains(mouseLocation) {
                        targetScreen = screen
                        break
                    }
                }
                
                // 如果没找到，使用主屏幕
                guard let screen = targetScreen ?? NSScreen.main else {
                    continuation.resume(returning: nil)
                    return
                }
                
                let screenRect = screen.frame
                
                // 获取该屏幕对应的displayID
                let screenNumber = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID ?? CGMainDisplayID()
                
                guard let cgImage = CGDisplayCreateImage(screenNumber) else {
                    continuation.resume(returning: nil)
                    return
                }
                
                // 显式创建 NSImage 以处理 HiDPI 和缩放分辨率
                // 关键：必须显式设置 rep.size 为逻辑尺寸，否则 NSImage 可能会根据 DPI 自动推断错误的尺寸
                let screenshot = NSImage(size: screenRect.size)
                let rep = NSBitmapImageRep(cgImage: cgImage)
                rep.size = screenRect.size 
                screenshot.addRepresentation(rep)
                
                // 创建窗口并保持强引用
                let frozenWindow = FrozenScreenshotWindow(screenshot: screenshot, screenRect: screenRect)
                frozenWindow.isReleasedWhenClosed = false  // 关闭时不自动释放
                activeFrozenWindow = frozenWindow  // 保持强引用
                
                frozenWindow.show { selectedImage in
                    // 清理窗口引用
                    DispatchQueue.main.async {
                        activeFrozenWindow = nil
                    }
                    
                    if let image = selectedImage {
                        // 保存截图到临时文件
                        let timestamp = Int(Date().timeIntervalSince1970)
                        let tempDir = FileManager.default.temporaryDirectory
                        let screenshotPath = tempDir.appendingPathComponent("order_screenshot_\(timestamp).png")
                        
                        if let tiffData = image.tiffRepresentation,
                           let bitmapRep = NSBitmapImageRep(data: tiffData),
                           let pngData = bitmapRep.representation(using: .png, properties: [:]) {
                            do {
                                try pngData.write(to: screenshotPath)
                                continuation.resume(returning: screenshotPath.path)
                            } catch {
                                Logger.shared.log("❌ 保存截图失败: \(error)")
                                continuation.resume(returning: nil)
                            }
                        } else {
                            continuation.resume(returning: nil)
                        }
                    } else {
                        // 用户取消
                        continuation.resume(returning: nil)
                    }
                }
            }
        }
    }
    
    /// 根据边界框裁剪图片
    static func cropImage(imagePath: String, bbox: [Int]) throws -> String {
        guard bbox.count == 4 else {
            throw CaptureError.invalidBBox
        }
        
        guard let image = NSImage(contentsOfFile: imagePath) else {
            throw CaptureError.imageLoadFailed
        }
        
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            throw CaptureError.imageConversionFailed
        }
        
        let imageWidth = CGFloat(cgImage.width)
        let imageHeight = CGFloat(cgImage.height)
        
        // AI返回的是归一化坐标 [xmin, ymin, xmax, ymax]，范围 0-1000
        let xmin = CGFloat(bbox[0]) / 1000.0 * imageWidth
        let ymin = CGFloat(bbox[1]) / 1000.0 * imageHeight
        let xmax = CGFloat(bbox[2]) / 1000.0 * imageWidth
        let ymax = CGFloat(bbox[3]) / 1000.0 * imageHeight
        
        
        // 计算裁剪区域
        let x = max(0, xmin)
        let y = max(0, ymin)
        let width = min(imageWidth - x, xmax - xmin)
        let height = min(imageHeight - y, ymax - ymin)
        

        
        let cropRect = CGRect(x: x, y: y, width: width, height: height)
        
        guard let croppedCGImage = cgImage.cropping(to: cropRect) else {
            throw CaptureError.cropFailed
        }
        
        let croppedImage = NSImage(cgImage: croppedCGImage, size: NSSize(width: Int(width), height: Int(height)))
        
        // 保存裁剪后的图片
        let timestamp = Int(Date().timeIntervalSince1970)
        let tempDir = FileManager.default.temporaryDirectory
        let croppedPath = tempDir.appendingPathComponent("cropped_image_\(timestamp).png")
        
        guard let tiffData = croppedImage.tiffRepresentation,
              let bitmapRep = NSBitmapImageRep(data: tiffData),
              let pngData = bitmapRep.representation(using: .png, properties: [:]) else {
            throw CaptureError.saveFailed
        }
        
        try pngData.write(to: croppedPath)
        
        return croppedPath.path
    }
    
    enum CaptureError: LocalizedError {
        case invalidBBox
        case imageLoadFailed
        case imageConversionFailed
        case cropFailed
        case saveFailed
        
        var errorDescription: String? {
            switch self {
            case .invalidBBox: return "无效的裁剪坐标"
            case .imageLoadFailed: return "图片加载失败"
            case .imageConversionFailed: return "图片转换失败"
            case .cropFailed: return "图片裁剪失败"
            case .saveFailed: return "图片保存失败"
            }
        }
    }
}
