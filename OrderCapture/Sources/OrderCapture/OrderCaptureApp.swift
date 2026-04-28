import SwiftUI
import KeyboardShortcuts
import AppKit
import UserNotifications

// 定义快捷键名称
extension KeyboardShortcuts.Name {
    static let captureScreen = Self("captureScreen")
}

@main
struct OrderCaptureApp: App {
    @StateObject private var captureManager = CaptureManager.shared
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    
    // 动画状态
    @State private var rotation: Double = 0
    @State private var timer: Timer?
    
    var body: some Scene {
        // macOS 13+ 使用 MenuBarExtra (使用 label 闭包以确保响应式更新)
        MenuBarExtra {
            // Status Header (Disabled)
            Button(action: {}) {
                Text(captureManager.processingTasksCount > 0 ? "正在处理 \(captureManager.processingTasksCount) 个任务..." : "OrderCapture 就绪")
                    .foregroundColor(.secondary)
            }
            .disabled(true)
            
            Divider()
            
            Button {
                captureManager.captureAndProcess()
            } label: {
                Label("截图识别", systemImage: "viewfinder")
            }
            .keyboardShortcut("s", modifiers: [.command, .shift])
            .disabled(captureManager.isScreenshotting)
            
            Button {
                appDelegate.openHistoryWindow()
            } label: {
                Label("历史记录", systemImage: "clock")
            }
            .keyboardShortcut("h", modifiers: .command)
            
            Divider()
            
            Button {
                appDelegate.showSettingsWindow()
            } label: {
                Label("设置...", systemImage: "gearshape")
            }
            .keyboardShortcut(",", modifiers: .command)
            
            Divider()
            
            Button {
                NSApp.terminate(nil)
            } label: {
                Label("退出 OrderCapture", systemImage: "power")
            }
            .keyboardShortcut("q", modifiers: .command)
            
        } label: {
            MenuBarIconView()
        }
        .menuBarExtraStyle(.menu)
    }
}

class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, UNUserNotificationCenterDelegate {
    var settingsWindow: NSWindow?
    var historyWindow: NSWindow?
    var manualInputWindow: NSWindow?
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        // 设置通知代理，确保前台也能弹窗
        UNUserNotificationCenter.current().delegate = self
        
        // 注册通知监听
        NotificationCenter.default.addObserver(self, selector: #selector(openSettings), name: .openSettingsWindow, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(openHistory), name: .openHistoryWindow, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(showManualInput(_:)), name: .showManualInputWindow, object: nil)
        
        // 注册默认快捷键
        if KeyboardShortcuts.getShortcut(for: .captureScreen) == nil {
            KeyboardShortcuts.setShortcut(.init(.s, modifiers: [.command, .shift]), for: .captureScreen)
        }
        
        // 监听快捷键
        KeyboardShortcuts.onKeyUp(for: .captureScreen) { 
            CaptureManager.shared.captureAndProcess()
        }
    }
    
    // 即使应用在前台，也显示通知
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        // .banner 是 macOS 11+ / iOS 14+ 新名，旧版本为 .alert。
        // 为了兼容性及明确性，使用推断并确保写对
        completionHandler([.banner, .list])
    }
    
    // 处理通知点击
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
        // 获取 recordId
        if let recordIdString = response.notification.request.content.userInfo["recordId"] as? String {
             // 这里可以处理打开历史记录并高亮
             self.openHistoryWindow()
        }
        completionHandler()
    }
    
    @objc func openSettings() {
        DispatchQueue.main.async {
            self.showSettingsWindow()
        }
    }
    
    @objc func openHistory() {
        DispatchQueue.main.async {
            self.openHistoryWindow()
        }
    }
    
    func showSettingsWindow() {
        if let window = settingsWindow {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        
        let settingsView = SettingsView()
        let hostingController = NSHostingController(rootView: settingsView)
        
        settingsWindow = NSWindow(contentViewController: hostingController)
        settingsWindow?.title = "订单截图 - 设置"
        settingsWindow?.styleMask = [.titled, .closable, .resizable, .fullSizeContentView]
        settingsWindow?.titlebarAppearsTransparent = true
        settingsWindow?.titleVisibility = .visible
        settingsWindow?.setContentSize(NSSize(width: 800, height: 600))
        settingsWindow?.minSize = NSSize(width: 600, height: 400)
        settingsWindow?.center()
        settingsWindow?.delegate = self
        settingsWindow?.isReleasedWhenClosed = false
        settingsWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
    
    func openHistoryWindow() {
        if let window = historyWindow {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        
        let historyView = HistoryView()
        let hostingController = NSHostingController(rootView: historyView)
        
        historyWindow = NSWindow(contentViewController: hostingController)
        historyWindow?.title = "历史记录"
        historyWindow?.styleMask = [.titled, .closable, .resizable, .fullSizeContentView]
        historyWindow?.titlebarAppearsTransparent = true
        historyWindow?.titleVisibility = .visible
        historyWindow?.setContentSize(NSSize(width: 400, height: 550))
        historyWindow?.minSize = NSSize(width: 300, height: 400)
        
        // 放在屏幕右侧
        if let screenFrame = NSScreen.main?.visibleFrame {
            let windowWidth: CGFloat = 400
            let windowHeight: CGFloat = 550
            let x = screenFrame.maxX - windowWidth - 20
            let y = screenFrame.maxY - windowHeight - 20
            historyWindow?.setFrameOrigin(NSPoint(x: x, y: y))
        } else {
            historyWindow?.center()
        }
        
        historyWindow?.delegate = self
        historyWindow?.isReleasedWhenClosed = false
        historyWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
    
    @objc func showManualInput(_ notification: Notification) {
        DispatchQueue.main.async {
            // 如果窗口已存在且可见，直接激活它
            if let existingWindow = self.manualInputWindow, existingWindow.isVisible {
                existingWindow.makeKeyAndOrderFront(nil)
                NSApp.activate(ignoringOtherApps: true)
                return
            }
            
            guard let userInfo = notification.userInfo,
                  let imagePath = userInfo["imagePath"] as? String else {
                return
            }
            

            
            let recordID = userInfo["recordID"] as? UUID
            let username = userInfo["username"] as? String
            let rawOrderId = userInfo["rawOrderId"] as? String
            
            let manualInputView = ManualInputView(
                imagePath: imagePath,
                recordID: recordID,
                initialUsername: username,
                initialRawOrderId: rawOrderId
            )
            let hostingController = NSHostingController(rootView: manualInputView)
            
            self.manualInputWindow = NSWindow(contentViewController: hostingController)
            self.manualInputWindow?.title = "手动填写订单信息"
            self.manualInputWindow?.styleMask = [.titled, .closable, .resizable]
            self.manualInputWindow?.setContentSize(NSSize(width: 450, height: 500))
            self.manualInputWindow?.minSize = NSSize(width: 400, height: 400)
            self.manualInputWindow?.center()
            self.manualInputWindow?.delegate = self
            self.manualInputWindow?.isReleasedWhenClosed = false
            self.manualInputWindow?.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            
            Logger.shared.log("📝 Manual input window should be visible now")
        }
    }
    
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        // 只有在用户点击 Dock 图标且没有可见窗口时才打开历史记录
        // 避免应用重启时自动打开历史记录
        if !flag {
            openHistoryWindow()
        }
        return true
    }
    
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        // 在应用终止前，强制关闭所有窗口上的 sheet
        // 这样可以避免权限引导等弹窗阻止应用关闭
        for window in NSApp.windows {
            if let sheet = window.attachedSheet {
                window.endSheet(sheet)
            }
        }
        return .terminateNow
    }
    
    func windowWillClose(_ notification: Notification) {
        // 窗口关闭时只隐藏，不销毁 (由 isReleasedWhenClosed handle)
    }
}
