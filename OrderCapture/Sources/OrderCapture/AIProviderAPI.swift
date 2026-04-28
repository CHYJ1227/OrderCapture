import Foundation
import AppKit

struct AIProviderAPI {
    
    struct AnalysisResult {
        let username: String?
        let orderId: String?
        let rawOrderId: String?  // AI 原始返回，用于调试
        let imageBBox: [Int]?
    }
    
    /// 分析截图，提取用户名、订单号和图片位置
    static func analyzeScreenshot(imagePath: String) async throws -> AnalysisResult {
        // 使用当前激活的配置
        let config = AppSettings.shared.currentAIConfig
        
        // 读取图片并获取尺寸
        guard let image = NSImage(contentsOfFile: imagePath) else {
            throw APIError.parseError
        }
        // 获取图片的实际像素尺寸
        guard let _ = image.representations.first else {
            throw APIError.parseError
        }
        
        // 编码为 Base64
        let imageData = try Data(contentsOf: URL(fileURLWithPath: imagePath))
        let base64Image = imageData.base64EncodedString()
        
        // 构建请求
        var urlString = config.baseURL
        if urlString.hasSuffix("/") { urlString.removeLast() }
        if !urlString.hasSuffix("/chat/completions") {
            urlString += "/chat/completions"
        }
        
        guard let url = URL(string: urlString) else {
            throw APIError.invalidConfig
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(config.apiKey)", forHTTPHeaderField: "Authorization")
        
        // 使用 0-1000 归一化坐标系，这是 VLM 模型最擅长的
        let prompt = """
        这是一张电商客服工作台截图。请提取以下信息：
        
        ## 任务1: 用户昵称
        
        **位置**: 截图最左上角第一行（Y坐标最小的那一行）
        **提取规则**: 读取第一行完整文本，提取"点击添加备注"前面的部分
        
        重要提示：
        - 如果第一行是"AAA 点击添加备注" → 昵称是"AAA"
        - 如果第一行是"🫧 点击添加备注" → 昵称是"🫧"（只有emoji也可以）
        - 如果第一行只有"点击添加备注" → 昵称是空字符串""
        - 昵称可能包含emoji，也可能只是单个emoji，需完整保留
        - **绝对不要把"点击添加备注"当成昵称**
        - **绝对不要把第二行的"老客"、"30天内复购"等标签当成昵称**
        - **只看第一行！忽略第二行及以下的所有文字！**
        
        ## 任务2: 订单号
        
        **位置**: 截图右上角
        **格式**: P开头 + 18位数字（例如P781933817835448301）
        **提示**: 仔细区分相似数字 0/6/8/9, 1/7, 3/8, 5/6
        
        ## 任务3: 用户发送的商品图片位置
        
        **目标**: 找到聊天消息中用户发送的那张大商品图片
        
        **视觉特征** (非常重要):
        - 是聊天区域中**面积最大**的矩形图片
        - 通常有**圆角**边框
        - 图片内容是**商品照片**（如收纳盒、衣服、鞋子等实物）
        - 通常在聊天消息的**左侧或中间**位置
        - 图片下方可能有文字消息
        
        **排除规则** (绝对不要选):
        - ❌ 左上角的圆形用户头像（很小）
        - ❌ 右上角商品信息区的小缩略图
        - ❌ 底部的小图标或按钮
        - ❌ 任何小于100x100像素的图标
        
        **坐标要求**:
        - 格式: [xmin, ymin, xmax, ymax]
        - 范围: 0-1000 (归一化坐标)
        - 必须**紧贴图片边缘**，不要包含外围的白色背景
        
        **识别步骤**:
        1. 在聊天消息区域找到最大的矩形图片
        2. 确认这是商品照片，不是头像或图标
        3. 精确定位图片的四个边界
        4. 返回归一化坐标
        
        ## 输出格式
        
        返回JSON（不要markdown代码块）:
        ```json
        {
            "username": "用户昵称或空字符串",
            "order_id": "P开头的订单号",
            "box_2d": [xmin, ymin, xmax, ymax]
        }
        ```
        """
        
        // 构建请求体
        var body: [String: Any] = [
            "model": config.model,
            "messages": [
                [
                    "role": "user",
                    "content": [
                        ["type": "text", "text": prompt],
                        ["type": "image_url", "image_url": ["url": "data:image/png;base64,\(base64Image)"]]
                    ]
                ]
            ],
            "max_tokens": 2000
        ]
        
        // 根据配置添加思考模式参数
        if config.isThinkingEnabled {
            let mode = config.resolvedThinkingMode()
            
            switch mode {
            case .alibaba:
                // 阿里：使用 extra_body 中的 enable_thinking
                body["extra_body"] = ["enable_thinking": true]
                Logger.shared.log("🧠 思考模式: 阿里 (enable_thinking)")
                
            case .doubao:
                // 豆包：使用 reasoning_effort
                let level = config.thinkingLevel ?? "medium"
                body["reasoning_effort"] = level
                Logger.shared.log("🧠 思考模式: 豆包 (reasoning_effort: \(level))")
                
            case .zhipu:
                // 智谱：使用 thinking 对象
                body["thinking"] = ["type": "enabled"]
                Logger.shared.log("🧠 思考模式: 智谱 (thinking.type: enabled)")
                
            case .auto, .none:
                Logger.shared.log("ℹ️ 思考模式: 未启用")
            }
        } else {
            Logger.shared.log("ℹ️ 思考模式: 已禁用")
        }
        
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        
        Logger.shared.log("🤖 主AI: \(config.name) | 模型: \(config.model)")
        
        // 配置超时 - 根据思考模式动态调整
        let timeoutInterval = getTimeout(for: config)
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = timeoutInterval
        configuration.timeoutIntervalForResource = timeoutInterval * 2
        let session = URLSession(configuration: configuration)
        
        Logger.shared.log("⏱️ 超时设置: \(Int(timeoutInterval))秒")
        
        let startTime = Date()
        let (data, response) = try await session.data(for: request)
        let elapsed = Date().timeIntervalSince(startTime)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }
        
        if httpResponse.statusCode != 200 {
            let errorMessage = String(data: data, encoding: .utf8) ?? "Unknown error"
            Logger.shared.log("❌ AI请求失败 (HTTP \(httpResponse.statusCode)): \(errorMessage)")
            throw APIError.requestFailed(statusCode: httpResponse.statusCode, message: errorMessage)
        }
        
        
        // 解析响应
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            Logger.shared.log("❌ 无法解析JSON响应")
            throw APIError.parseError
        }
        
        // ✅ 记录完整 AI 响应（格式化）
        if let prettyData = try? JSONSerialization.data(withJSONObject: json, options: .prettyPrinted),
           let prettyString = String(data: prettyData, encoding: .utf8) {
            Logger.shared.log("📥 AI完整响应:\n\(prettyString)")
        }
        
        guard let choices = json["choices"] as? [[String: Any]] else {
            Logger.shared.log("❌ 响应中没有choices字段，JSON keys: \(json.keys)")
            throw APIError.parseError
        }
        
        guard let firstChoice = choices.first else {
            Logger.shared.log("❌ choices数组为空")
            throw APIError.parseError
        }
        
        guard let message = firstChoice["message"] as? [String: Any] else {
            Logger.shared.log("❌ choice中没有message字段，choice keys: \(firstChoice.keys)")
            throw APIError.parseError
        }
        
        guard let content = message["content"] as? String else {
            Logger.shared.log("❌ message中没有content字段，message keys: \(message.keys)")
            throw APIError.parseError
        }
        
        // 记录思考过程（如果有）
        if let reasoningContent = message["reasoning_content"] as? String, !reasoningContent.isEmpty {
            Logger.shared.log("🧠 思考过程:\n\(reasoningContent)")
        }
        
        // 记录最终回复
        if !content.isEmpty {
            Logger.shared.log("💬 AI最终回复:\n\(content)")
        }
        
        // 智普AI在thinking模式下，实际内容在reasoning_content字段
        var actualContent = content
        if content.isEmpty, let reasoningContent = message["reasoning_content"] as? String {
            actualContent = reasoningContent
        }
        
        if actualContent.isEmpty {
            Logger.shared.log("❌ content和reasoning_content都为空")
            throw APIError.parseError
        }
        
        // 提取 JSON
        let resultText = extractJSON(from: actualContent)
        
        guard let resultData = resultText.data(using: .utf8),
              let result = try JSONSerialization.jsonObject(with: resultData) as? [String: Any] else {
            throw APIError.parseError
        }
        
        let username = result["username"] as? String
        let rawOrderId = result["order_id"] as? String
        
        // 验证订单号格式：P + 18位数字
        let orderId = validateOrderId(rawOrderId)
        if rawOrderId != nil && orderId == nil {
            Logger.shared.log("⚠️ 订单号格式校验失败，AI返回: \(rawOrderId ?? "nil")，已忽略")
        }
        
        // 提取box_2d坐标
        // AI返回格式: [xmin, ymin, xmax, ymax]，归一化坐标 0-1000
        var finalBBox: [Int]? = nil
        
        if let box2d = result["box_2d"] as? [Int], box2d.count == 4 {
            Logger.shared.log("📦 AI返回的box_2d: \(box2d)")
            
            // 直接传递归一化坐标，裁剪函数会处理转换
            finalBBox = box2d
        }
        
        Logger.shared.log("⏱️ 主AI处理耗时: \(String(format: "%.2f", elapsed))秒")
        
        return AnalysisResult(username: username, orderId: orderId, rawOrderId: rawOrderId, imageBBox: finalBBox)
    }
    
    /// 辅助AI验证订单号（使用辅助AI配置）
    static func verifyOrderId(imagePath: String) async throws -> String? {
        // 如果未配置辅助AI，跳过验证
        guard let config = AppSettings.shared.secondaryAIConfig else {
            return nil
        }
        
        let imageData = try Data(contentsOf: URL(fileURLWithPath: imagePath))
        let base64Image = imageData.base64EncodedString()
        
        var urlString = config.baseURL
        if urlString.hasSuffix("/") { urlString.removeLast() }
        if !urlString.hasSuffix("/chat/completions") {
            urlString += "/chat/completions"
        }
        
        guard let url = URL(string: urlString) else {
            throw APIError.invalidConfig
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(config.apiKey)", forHTTPHeaderField: "Authorization")
        
        // 辅助AI的精简提示词 - 只验证订单号
        let verifyPrompt = """
        在截图右上角找到订单号并返回。
        
        订单号格式：P + 18位数字（例如：P781933817835448301）
        
        请仔细识别每个数字，注意区分 7/1、6/8、3/8、5/6
        
        只返回订单号，找不到则返回：NOT_FOUND
        """
        
        // 构建请求体
        var body: [String: Any] = [
            "model": config.model,
            "messages": [
                [
                    "role": "user",
                    "content": [
                        ["type": "text", "text": verifyPrompt],
                        ["type": "image_url", "image_url": ["url": "data:image/png;base64,\(base64Image)"]]
                    ]
                ]
            ],
            "max_tokens": 200
        ]

        // 根据辅助 AI 的思考模式配置添加参数
        if config.isThinkingEnabled {
            let mode = config.resolvedThinkingMode()
            switch mode {
            case .zhipu:
                body["thinking"] = ["type": "enabled"]
            case .doubao:
                body["reasoning_effort"] = config.thinkingLevel ?? "low"
            case .alibaba:
                body["extra_body"] = ["enable_thinking": true]
            case .auto, .none:
                break
            }
        }
        
        
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        
        Logger.shared.log("🔄 辅助AI: \(config.name) | 模型: \(config.model)")
        
        // 配置超时
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 60
        let session = URLSession(configuration: configuration)
        
        let startTime = Date()
        let (data, response) = try await session.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            Logger.shared.log("⚠️ 辅助AI: 无效的HTTP响应")
            return nil
        }
        
        if httpResponse.statusCode != 200 {
            let errorMsg = String(data: data, encoding: .utf8) ?? "Unknown error"
            Logger.shared.log("⚠️ 辅助AI: HTTP \(httpResponse.statusCode) - \(errorMsg)")
            return nil
        }
        
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = json["choices"] as? [[String: Any]],
              let firstChoice = choices.first,
              let message = firstChoice["message"] as? [String: Any],
              let content = message["content"] as? String else {
            Logger.shared.log("⚠️ 辅助AI: 解析响应失败")
            if let responseText = String(data: data, encoding: .utf8) {
                Logger.shared.log("响应内容: \(responseText.prefix(500))")
            }
            return nil
        }
        
        let result = content.trimmingCharacters(in: .whitespacesAndNewlines)
        let elapsed = Date().timeIntervalSince(startTime)
        Logger.shared.log("辅助AI原始返回: \(result)")
        Logger.shared.log("⏱️ 辅助AI处理耗时: \(String(format: "%.2f", elapsed))秒")
        
        // 验证格式
        if result == "NOT_FOUND" {
            Logger.shared.log("辅助AI未找到订单号")
            return nil
        }
        
        let validated = validateOrderId(result)
        if validated == nil {
            Logger.shared.log("⚠️ 辅助AI返回的订单号格式无效: \(result)")
        }
        
        return validated
    }
    
    /// 获取模型列表
    static func fetchModels(baseURL: String, apiKey: String) async throws -> [String] {
        var urlString = baseURL
        if urlString.hasSuffix("/") { urlString.removeLast() }
        // 尝试 /models 节点
        // 如果是某些特定服务，可能路径不同，但 standard OpenAI 是 /v1/models (通常 Base URL 带了 /v1)
        // 假设 baseURL 如 https://api.openai.com/v1
        
        // 兼容性处理：如果 baseURL 包含 /chat/completions，去掉它
        if let range = urlString.range(of: "/chat/completions") {
             urlString.removeSubrange(range)
        }
        
        guard let url = URL(string: "\(urlString)/models") else {
             throw APIError.invalidConfig
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }
        
        if httpResponse.statusCode != 200 {
            throw APIError.requestFailed(statusCode: httpResponse.statusCode, message: "Fetch models failed")
        }
        
        // 解析
        struct ModelListResponse: Decodable {
            struct Model: Decodable {
                let id: String
            }
            let data: [Model]
        }
        
        do {
            let responseObj = try JSONDecoder().decode(ModelListResponse.self, from: data)
            return responseObj.data.map { $0.id }
        } catch {
            throw APIError.parseError
        }
    }
    
    /// 测试连接 (发送测试消息)
    /// - Parameter config: 可选配置，如果不传则使用当前激活的配置
    static func testConnection(config: AppSettings.AIProviderConfig? = nil) async throws -> Bool {
        let config = config ?? AppSettings.shared.currentAIConfig
        
        // 构建测试请求
        var urlString = config.baseURL
        if urlString.hasSuffix("/") { urlString.removeLast() }
        if !urlString.hasSuffix("/chat/completions") {
            urlString += "/chat/completions"
        }
        
        guard let url = URL(string: urlString) else {
            throw APIError.invalidConfig
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(config.apiKey)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 10 // 10秒超时
        
        // 构建简单的测试消息
        var body: [String: Any] = [
            "model": config.model,
            "messages": [
                [
                    "role": "user",
                    "content": "hi"
                ]
            ],
            "max_tokens": 10
        ]
        
        // 智普AI需要thinking参数
        if config.model.contains("glm-4") {
            body["thinking"] = ["type": "enabled"]
        }
        
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        
        // 发送请求
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }
        
        // 检查状态码
        if httpResponse.statusCode != 200 {
            let errorMessage = String(data: data, encoding: .utf8) ?? "Unknown error"
            throw APIError.requestFailed(statusCode: httpResponse.statusCode, message: errorMessage)
        }
        
        // 尝试解析响应,确保格式正确
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let _ = json["choices"] as? [[String: Any]] else {
            throw APIError.parseError
        }
        
        return true
    }
    
    /// 从文本中提取 JSON
    private static func extractJSON(from text: String) -> String {
        var result = text.trimmingCharacters(in: .whitespacesAndNewlines)
        
        if result.contains("```json") {
            if let startRange = result.range(of: "```json"),
               let endRange = result.range(of: "```", range: startRange.upperBound..<result.endIndex) {
                result = String(result[startRange.upperBound..<endRange.lowerBound])
            }
        } else if result.contains("```") {
            if let startRange = result.range(of: "```"),
               let endRange = result.range(of: "```", range: startRange.upperBound..<result.endIndex) {
                result = String(result[startRange.upperBound..<endRange.lowerBound])
            }
        }
        
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    
    /// 验证订单号格式：P + 18位数字
    private static func validateOrderId(_ orderId: String?) -> String? {
        guard let orderId = orderId else { return nil }
        
        // 正则：P 开头，后跟 18 位数字
        let pattern = "^P\\d{18}$"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        
        let range = NSRange(orderId.startIndex..., in: orderId)
        if regex.firstMatch(in: orderId, range: range) != nil {
            return orderId
        }
        
        // 尝试从字符串中提取符合格式的订单号（容错）
        let extractPattern = "P\\d{18}"
        if let extractRegex = try? NSRegularExpression(pattern: extractPattern),
           let match = extractRegex.firstMatch(in: orderId, range: NSRange(orderId.startIndex..., in: orderId)),
           let matchRange = Range(match.range, in: orderId) {
            return String(orderId[matchRange])
        }
        
        return nil
    }
    
    /// 根据思考模式配置返回超时时间
    private static func getTimeout(for config: AppSettings.AIProviderConfig) -> TimeInterval {
        guard config.isThinkingEnabled else {
            return 30  // 不思考：30秒
        }
        
        let mode = config.resolvedThinkingMode()
        
        switch mode {
        case .doubao:
            // 豆包根据思考程度调整超时
            switch config.thinkingLevel {
            case "minimal", "low":
                return 60    // 1分钟
            case "medium":
                return 120   // 2分钟
            case "high":
                return 180   // 3分钟
            default:
                return 120
            }
        
        case .alibaba, .zhipu:
            return 60  // 阿里/智谱：1分钟
            
        case .auto, .none:
            return 30
        }
    }
    
    enum APIError: LocalizedError {
        case invalidConfig
        case invalidResponse
        case requestFailed(statusCode: Int, message: String)
        case parseError
        
        var errorDescription: String? {
            switch self {
            case .invalidConfig: return "API 配置无效"
            case .invalidResponse: return "无效的响应"
            case .requestFailed(let code, let msg):
                if code == 404 {
                    return "接口 404，请检查 Base URL 是否正确。它应该看起来像 https://api.openai.com/v1"
                }
                if code == 401 {
                    return "鉴权失败 (401)，请检查 API Key。"
                }
                return "请求失败 (\(code)): \(msg)"
            case .parseError: return "解析响应失败，AI 返回格式异常"
            }
        }
    }
}
