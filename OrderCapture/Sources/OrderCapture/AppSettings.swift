import Foundation
import AppKit
import Security

class AppSettings: ObservableObject {
    static let shared = AppSettings()

    private let defaults = UserDefaults.standard

    // MARK: - Keychain Helpers
    private static func keychainSave(key: String, value: String) {
        guard let data = value.data(using: .utf8) else { return }
        // 先删除旧值
        let deleteQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: key,
        ]
        SecItemDelete(deleteQuery as CFDictionary)
        // 添加新值
        let addQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: key,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlocked,
        ]
        SecItemAdd(addQuery as CFDictionary, nil)
    }

    private static func keychainLoad(key: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private static func keychainDelete(key: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: key,
        ]
        SecItemDelete(query as CFDictionary)
    }
    
    // MARK: - 字段配置模型
    struct FieldConfig: Identifiable, Codable, Equatable {
        var id: UUID = UUID()
        var type: FieldType
        var feishuFieldName: String
        var isEnabled: Bool
        
        enum FieldType: String, Codable, CaseIterable {
            case orderId = "订单号"
            case username = "用户昵称"
            case image = "图片"
            case time = "登记时间"
        }
    }
    
    // MARK: - 动态字段列表
    @Published var fieldConfigs: [FieldConfig] {
        didSet {
            if let data = try? JSONEncoder().encode(fieldConfigs) {
                defaults.set(data, forKey: Keys.fieldConfigs)
            }
        }
    }
    
    // MARK: - AI Provider Model
    struct AIProviderConfig: Identifiable, Codable, Equatable {
        var id: UUID = UUID()
        var name: String
        var baseURL: String
        var apiKey: String
        var model: String
        
        // 思考模式配置
        var thinkingMode: ThinkingMode = .auto
        var isThinkingEnabled: Bool = true
        var thinkingLevel: String? = "medium"  // 豆包专用：minimal/low/medium/high
        
        enum ThinkingMode: String, Codable, CaseIterable, Equatable {
            case alibaba = "阿里（enable_thinking）"
            case doubao = "豆包（reasoning_effort）"
            case zhipu = "智谱（thinking.type）"
            case auto = "自动识别"
            case none = "不支持思考"
            
            var displayName: String { rawValue }
        }
        
        /// 根据模型名称自动推荐思考模式
        static func detectThinkingMode(from modelName: String) -> ThinkingMode {
            let lowercased = modelName.lowercased()
            
            if lowercased.contains("doubao") || lowercased.contains("seed") {
                return .doubao
            } else if lowercased.contains("qwen") {
                return .alibaba
            } else if lowercased.contains("glm") {
                return .zhipu
            } else {
                return .none
            }
        }
        
        /// 获取实际使用的思考模式（处理 auto 类型）
        func resolvedThinkingMode() -> ThinkingMode {
            if thinkingMode == .auto {
                return Self.detectThinkingMode(from: model)
            }
            return thinkingMode
        }
    }

    // MARK: - Keys
    private enum Keys {
        // Legacy keys (kept for migration if needed, or just overwritten)
        static let aiAPIKey = "aiAPIKey"
        static let aiModelName = "aiModelName"
        static let aiBaseURL = "aiBaseURL"
        
        // New keys
        static let savedAIProviders = "savedAIProviders"
        static let activeAIProviderId = "activeAIProviderId"
        static let secondaryAIProviderId = "secondaryAIProviderId"
        
        static let feishuAppId = "feishuAppId"
        static let feishuAppSecret = "feishuAppSecret"
        static let feishuAppToken = "feishuAppToken"
        static let feishuTableId = "feishuTableId"
        static let fieldConfigs = "fieldConfigs"
        static let debugMode = "debugMode"
    }
    
    // MARK: - AI 模型服务配置
    @Published var savedProviders: [AIProviderConfig] {
        didSet {
            if let data = try? JSONEncoder().encode(savedProviders) {
                defaults.set(data, forKey: Keys.savedAIProviders)
            }
        }
    }
    
    @Published var activeProviderId: UUID? {
        didSet {
            // 当切换 Provider 时，自动更新旧的单字段 API，以兼容 CaptureManager
            if let provider = activeProvider {
                defaults.set(provider.id.uuidString, forKey: Keys.activeAIProviderId)
            }
        }
    }
    
    @Published var secondaryAIProviderId: UUID? {
        didSet {
            if let id = secondaryAIProviderId {
                defaults.set(id.uuidString, forKey: Keys.secondaryAIProviderId)
            } else {
                defaults.removeObject(forKey: Keys.secondaryAIProviderId)
            }
        }
    }
    
    // 计算属性：当前激活的 Provider
    var activeProvider: AIProviderConfig? {
        savedProviders.first { $0.id == activeProviderId }
    }
    
    // 计算属性：辅助AI Provider
    var secondaryProvider: AIProviderConfig? {
        savedProviders.first { $0.id == secondaryAIProviderId }
    }
    
    // Helper to get current config (for API calls)
    var currentAIConfig: AIProviderConfig {
        if let active = activeProvider {
            return active
        }
        // Fallback for safety/migration
        return AIProviderConfig(
            name: "Default",
            baseURL: "https://ark.cn-beijing.volces.com/api/v3",
            apiKey: "",
            model: "doubao-seed-1-6-lite-251015"
        )
    }
    
    // Helper: 辅助AI配置（如果未配置则返回 nil）
    var secondaryAIConfig: AIProviderConfig? {
        return secondaryProvider
    }
    
    // MARK: - 飞书配置（敏感凭据通过 Keychain 存储）
    @Published var feishuAppId: String {
        didSet { Self.keychainSave(key: Keys.feishuAppId, value: feishuAppId) }
    }

    @Published var feishuAppSecret: String {
        didSet { Self.keychainSave(key: Keys.feishuAppSecret, value: feishuAppSecret) }
    }

    @Published var feishuAppToken: String {
        didSet { Self.keychainSave(key: Keys.feishuAppToken, value: feishuAppToken) }
    }

    @Published var feishuTableId: String {
        didSet { Self.keychainSave(key: Keys.feishuTableId, value: feishuTableId) }
    }
    
    // MARK: - 调试模式
    @Published var debugMode: Bool {
        didSet { defaults.set(debugMode, forKey: Keys.debugMode) }
    }
    
    // MARK: - 初始化
    private init() {
        // 飞书凭据：优先从 Keychain 读取，降级到 UserDefaults（兼容迁移）
        self.feishuAppId = Self.keychainLoad(key: Keys.feishuAppId)
            ?? defaults.string(forKey: Keys.feishuAppId) ?? ""
        self.feishuAppSecret = Self.keychainLoad(key: Keys.feishuAppSecret)
            ?? defaults.string(forKey: Keys.feishuAppSecret) ?? ""
        self.feishuAppToken = Self.keychainLoad(key: Keys.feishuAppToken)
            ?? defaults.string(forKey: Keys.feishuAppToken) ?? ""
        self.feishuTableId = Self.keychainLoad(key: Keys.feishuTableId)
            ?? defaults.string(forKey: Keys.feishuTableId) ?? ""

        self.debugMode = defaults.bool(forKey: Keys.debugMode)
        
        // 加载主题设置
        if let themeString = defaults.string(forKey: "themeMode"),
           let theme = ThemeMode(rawValue: themeString) {
            self.themeMode = theme
        } else {
            self.themeMode = .system
        }
        
        // 加载多 Provider 配置（带配置迁移）
        var loadedProviders: [AIProviderConfig] = []
        var needsSaveMigration = false
        
        if let data = defaults.data(forKey: Keys.savedAIProviders) {
            // 尝试直接解码新版本配置
            if let providers = try? JSONDecoder().decode([AIProviderConfig].self, from: data) {
                loadedProviders = providers
            } else {
                // 解码失败，尝试迁移旧版本配置
                Logger.shared.log("⚠️ 检测到旧版本配置，正在迁移...")
                
                // 定义旧版本的配置结构（没有思考模式字段）
                struct LegacyAIProviderConfig: Codable {
                    var id: UUID
                    var name: String
                    var baseURL: String
                    var apiKey: String
                    var model: String
                }
                
                if let legacyProviders = try? JSONDecoder().decode([LegacyAIProviderConfig].self, from: data) {
                    // 迁移：为旧配置添加默认的思考模式字段
                    loadedProviders = legacyProviders.map { legacy in
                        AIProviderConfig(
                            id: legacy.id,
                            name: legacy.name,
                            baseURL: legacy.baseURL,
                            apiKey: legacy.apiKey,
                            model: legacy.model,
                            thinkingMode: .auto,  // 默认自动识别
                            isThinkingEnabled: true,  // 默认启用
                            thinkingLevel: "medium"  // 默认中等程度
                        )
                    }
                    Logger.shared.log("✅ 配置迁移成功，共迁移 \(legacyProviders.count) 个配置")
                    needsSaveMigration = true
                } else {
                    Logger.shared.log("❌ 配置迁移失败，将使用空配置")
                    loadedProviders = []
                }
            }
        }
        
        self.savedProviders = loadedProviders
        
        // 注意：迁移配置的保存将在 @Published 的 didSet 触发时自动完成
        // 不需要在 init 中手动保存
        
        // 加载当前激活 ID
        if let idString = defaults.string(forKey: Keys.activeAIProviderId),
           let uuid = UUID(uuidString: idString) {
            self.activeProviderId = uuid
        }
        
        // 加载辅助AI ID
        if let idString = defaults.string(forKey: Keys.secondaryAIProviderId),
           let uuid = UUID(uuidString: idString) {
            self.secondaryAIProviderId = uuid
        }
        
        // 初始化字段配置 (必须在访问 self 属性前初始化所有存储属性)
        if let data = defaults.data(forKey: Keys.fieldConfigs),
           let configs = try? JSONDecoder().decode([FieldConfig].self, from: data) {
            self.fieldConfigs = configs
        } else {
            // 默认配置
            self.fieldConfigs = [
                FieldConfig(type: .orderId, feishuFieldName: "小红书单号", isEnabled: true),
                FieldConfig(type: .username, feishuFieldName: "用户昵称", isEnabled: true),
                FieldConfig(type: .image, feishuFieldName: "图片", isEnabled: true),
                FieldConfig(type: .time, feishuFieldName: "登记时间", isEnabled: true)
            ]
        }
        
        // 迁移：如果列表为空但有旧配置，创建一个初始配置
        if self.savedProviders.isEmpty {
            let oldKey = defaults.string(forKey: Keys.aiAPIKey) ?? ""
            if !oldKey.isEmpty {
                let oldModel = defaults.string(forKey: Keys.aiModelName) ?? "doubao-seed-1-6-lite-251015"
                let oldBaseURL = defaults.string(forKey: Keys.aiBaseURL) ?? "https://ark.cn-beijing.volces.com/api/v3"
                
                let legacyProvider = AIProviderConfig(
                    name: "默认配置 (旧)",
                    baseURL: oldBaseURL,
                    apiKey: oldKey,
                    model: oldModel
                )
                self.savedProviders = [legacyProvider]
                self.activeProviderId = legacyProvider.id
            }
        }

        // Keychain 迁移完成后清理 UserDefaults 中的敏感旧值
        if Self.keychainLoad(key: Keys.feishuAppSecret) != nil {
            defaults.removeObject(forKey: Keys.feishuAppSecret)
        }
    }
    
    // MARK: - 检查配置是否完整
    var isConfigured: Bool {
        (activeProvider?.apiKey.isEmpty == false) &&
        !feishuAppId.isEmpty &&
        !feishuAppSecret.isEmpty &&
        !feishuAppToken.isEmpty &&
        !feishuTableId.isEmpty
    }
    
    // MARK: - 主题设置
    enum ThemeMode: String, CaseIterable {
        case system = "跟随系统"
        case light = "浅色"
        case dark = "深色"
    }
    
    @Published var themeMode: ThemeMode {
        didSet {
            defaults.set(themeMode.rawValue, forKey: "themeMode")
            applyTheme()
        }
    }
    
    func applyTheme() {
        switch themeMode {
        case .system:
            NSApp.appearance = nil
        case .light:
            NSApp.appearance = NSAppearance(named: .aqua)
        case .dark:
            NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }
    
    // MARK: - 配置导出
    struct ExportConfig: Codable {
        let version: String
        let aiProviders: [AIProviderConfig]
        let activeProviderId: String?
        let secondaryAIProviderId: String?
        let feishuAppId: String
        let feishuAppSecret: String
        let feishuAppToken: String
        let feishuTableId: String
        let fieldConfigs: [FieldConfig]
        let debugMode: Bool
        let themeMode: String
    }
    
    func exportConfig() -> Data? {
        let config = ExportConfig(
            version: "1.0",
            aiProviders: savedProviders,
            activeProviderId: activeProviderId?.uuidString,
            secondaryAIProviderId: secondaryAIProviderId?.uuidString,
            feishuAppId: feishuAppId,
            feishuAppSecret: feishuAppSecret,
            feishuAppToken: feishuAppToken,
            feishuTableId: feishuTableId,
            fieldConfigs: fieldConfigs,
            debugMode: debugMode,
            themeMode: themeMode.rawValue
        )
        
        let encoder = JSONEncoder()
        encoder.outputFormatting = .prettyPrinted
        return try? encoder.encode(config)
    }
    
    func importConfig(from data: Data) throws {
        let decoder = JSONDecoder()
        
        // 首先尝试解码新版本配置
        if let config = try? decoder.decode(ExportConfig.self, from: data) {
            // 新格式配置，直接导入
            self.savedProviders = config.aiProviders
            if let idString = config.activeProviderId, let uuid = UUID(uuidString: idString) {
                self.activeProviderId = uuid
            }
            if let idString = config.secondaryAIProviderId, let uuid = UUID(uuidString: idString) {
                self.secondaryAIProviderId = uuid
            }
            self.feishuAppId = config.feishuAppId
            self.feishuAppSecret = config.feishuAppSecret
            self.feishuAppToken = config.feishuAppToken
            self.feishuTableId = config.feishuTableId
            self.fieldConfigs = config.fieldConfigs
            self.debugMode = config.debugMode
            if let theme = ThemeMode(rawValue: config.themeMode) {
                self.themeMode = theme
            }
            
            Logger.shared.log("✅ 配置导入成功（新格式）")
        } else {
            // 解码失败，尝试旧格式配置（没有思考模式字段）
            Logger.shared.log("⚠️ 检测到旧格式配置，正在迁移...")
            
            // 定义旧版本的配置结构
            struct LegacyAIProviderConfig: Codable {
                var id: UUID
                var name: String
                var baseURL: String
                var apiKey: String
                var model: String
            }
            
            struct LegacyExportConfig: Codable {
                var version: String
                var aiProviders: [LegacyAIProviderConfig]
                var activeProviderId: String?
                var secondaryAIProviderId: String?
                var feishuAppId: String
                var feishuAppSecret: String
                var feishuAppToken: String
                var feishuTableId: String
                var fieldConfigs: [FieldConfig]
                var debugMode: Bool
                var themeMode: String
            }
            
            guard let legacyConfig = try? decoder.decode(LegacyExportConfig.self, from: data) else {
                throw NSError(domain: "AppSettings", code: -1, userInfo: [NSLocalizedDescriptionKey: "无法解析配置文件（新旧格式都不匹配）"])
            }
            
            // 迁移 AI Providers：添加思考模式字段
            self.savedProviders = legacyConfig.aiProviders.map { legacy in
                AIProviderConfig(
                    id: legacy.id,
                    name: legacy.name,
                    baseURL: legacy.baseURL,
                    apiKey: legacy.apiKey,
                    model: legacy.model,
                    thinkingMode: .auto,  // 默认自动识别
                    isThinkingEnabled: true,  // 默认启用
                    thinkingLevel: "medium"  // 默认中等程度
                )
            }
            
            // 导入其他配置
            if let idString = legacyConfig.activeProviderId, let uuid = UUID(uuidString: idString) {
                self.activeProviderId = uuid
            }
            if let idString = legacyConfig.secondaryAIProviderId, let uuid = UUID(uuidString: idString) {
                self.secondaryAIProviderId = uuid
            }
            self.feishuAppId = legacyConfig.feishuAppId
            self.feishuAppSecret = legacyConfig.feishuAppSecret
            self.feishuAppToken = legacyConfig.feishuAppToken
            self.feishuTableId = legacyConfig.feishuTableId
            self.fieldConfigs = legacyConfig.fieldConfigs
            self.debugMode = legacyConfig.debugMode
            if let theme = ThemeMode(rawValue: legacyConfig.themeMode) {
                self.themeMode = theme
            }
            
            Logger.shared.log("✅ 配置导入成功（旧格式已迁移，共 \(legacyConfig.aiProviders.count) 个AI配置）")
        }
    }
}
