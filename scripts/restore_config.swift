#!/usr/bin/swift

import Foundation

// 定义新的 AIProviderConfig 结构（包含思考模式字段）
struct AIProviderConfig: Codable {
    var id: UUID
    var name: String
    var baseURL: String
    var apiKey: String
    var model: String
    var thinkingMode: String = "自动识别"
    var isThinkingEnabled: Bool = true
    var thinkingLevel: String? = "medium"
}

// 读取备份配置
let configPath = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Desktop/OrderCapture_Config.json").path
guard let configData = try? Data(contentsOf: URL(fileURLWithPath: configPath)) else {
    print("❌ 无法读取配置文件")
    exit(1)
}

guard let configJSON = try? JSONSerialization.jsonObject(with: configData) as? [String: Any] else {
    print("❌ 无法解析配置文件")
    exit(1)
}

// 提取旧的 AI Providers
guard let oldProviders = configJSON["aiProviders"] as? [[String: Any]] else {
    print("❌ 配置文件中没有 aiProviders")
    exit(1)
}

// 转换为新格式
var newProviders: [AIProviderConfig] = []

for oldProvider in oldProviders {
    guard let idString = oldProvider["id"] as? String,
          let id = UUID(uuidString: idString),
          let name = oldProvider["name"] as? String,
          let baseURL = oldProvider["baseURL"] as? String,
          let apiKey = oldProvider["apiKey"] as? String,
          let model = oldProvider["model"] as? String else {
        print("⚠️ 跳过无效的配置项")
        continue
    }
    
    let newProvider = AIProviderConfig(
        id: id,
        name: name,
        baseURL: baseURL,
        apiKey: apiKey,
        model: model,
        thinkingMode: "自动识别",
        isThinkingEnabled: true,
        thinkingLevel: "medium"
    )
    
    newProviders.append(newProvider)
}

print("✅ 成功转换 \(newProviders.count) 个配置:")
for provider in newProviders {
    print("  - \(provider.name): \(provider.model)")
}

// 保存到 UserDefaults
let encoder = JSONEncoder()
guard let newData = try? encoder.encode(newProviders) else {
    print("❌ 无法编码新配置")
    exit(1)
}

let defaults = UserDefaults.standard
defaults.set(newData, forKey: "savedAIProviders")

// 恢复其他配置
if let activeProviderId = configJSON["activeProviderId"] as? String {
    defaults.set(activeProviderId, forKey: "activeAIProviderId")
}

if let secondaryAIProviderId = configJSON["secondaryAIProviderId"] as? String {
    defaults.set(secondaryAIProviderId, forKey: "secondaryAIProviderId")
}

defaults.synchronize()

print("\n✅ 配置已成功恢复到系统！")
print("请重启 OrderCapture 应用查看。")
