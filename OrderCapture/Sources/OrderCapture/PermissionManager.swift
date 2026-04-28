import Foundation
import AppKit
import AVFoundation
import UserNotifications

/// 权限管理器 - 检查和引导用户获取必要权限
class PermissionManager: ObservableObject {
    static let shared = PermissionManager()
    
    @Published var screenRecordingGranted = false
    @Published var accessibilityGranted = false
    @Published var notificationGranted = false
    
    private init() {
        checkAllPermissions()
    }
    
    // MARK: - Check All Permissions
    
    func checkAllPermissions() {
        checkScreenRecordingPermission()
        checkAccessibilityPermission()
        checkNotificationPermission()
    }
    
    // MARK: - Screen Recording Permission
    
    func checkScreenRecordingPermission() {
        // 检查屏幕录制权限的方法：尝试创建一个小的屏幕捕获
        let hasPermission = CGPreflightScreenCaptureAccess()
        DispatchQueue.main.async {
            self.screenRecordingGranted = hasPermission
        }
    }
    
    func requestScreenRecordingPermission() {
        // 请求屏幕录制权限
        CGRequestScreenCaptureAccess()
        
        // 延迟检查权限状态
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            self.checkScreenRecordingPermission()
        }
    }
    
    // MARK: - Accessibility Permission
    
    func checkAccessibilityPermission() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: false]
        let granted = AXIsProcessTrustedWithOptions(options as CFDictionary)
        DispatchQueue.main.async {
            self.accessibilityGranted = granted
        }
    }
    
    func requestAccessibilityPermission() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
        AXIsProcessTrustedWithOptions(options as CFDictionary)
        
        // 延迟检查权限状态
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            self.checkAccessibilityPermission()
        }
    }
    
    // MARK: - Notification Permission
    
    func checkNotificationPermission() {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            DispatchQueue.main.async {
                self.notificationGranted = settings.authorizationStatus == .authorized
            }
        }
    }
    
    func requestNotificationPermission() {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            DispatchQueue.main.async {
                switch settings.authorizationStatus {
                case .notDetermined:
                    // 首次请求，会弹出系统对话框
                    UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
                        DispatchQueue.main.async {
                            self.notificationGranted = granted
                        }
                    }
                case .denied:
                    // 已被拒绝，需要去系统设置开启
                    self.openNotificationSettings()
                case .authorized, .provisional, .ephemeral:
                    // 已授权
                    self.notificationGranted = true
                @unknown default:
                    self.openNotificationSettings()
                }
            }
        }
    }
    
    // MARK: - Open System Preferences
    
    func openScreenRecordingSettings() {
        // macOS 13+ 新 URL 格式
        if let url = URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }

    func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    func openNotificationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }
    
    // MARK: - Helper
    
    var allPermissionsGranted: Bool {
        return screenRecordingGranted && accessibilityGranted && notificationGranted
    }
    
    var missingPermissions: [String] {
        var missing: [String] = []
        if !screenRecordingGranted { missing.append("屏幕录制") }
        if !accessibilityGranted { missing.append("辅助功能") }
        if !notificationGranted { missing.append("通知") }
        return missing
    }
}
