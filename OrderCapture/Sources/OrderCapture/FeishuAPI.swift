import Foundation

struct FeishuAPI {

    private static func utf8Data(_ string: String) -> Data {
        Data(string.utf8)
    }

    private static var cachedAccessToken: String?
    private static var tokenExpireTime: Date?
    private static var tokenRefreshTask: Task<String, Error>?

    /// 获取 tenant_access_token（使用 Task 去重代替 NSLock，避免 async/await 死锁）
    static func getAccessToken() async throws -> String {
        // 检查缓存的 token 是否有效
        if let token = cachedAccessToken,
           let expireTime = tokenExpireTime,
           Date() < expireTime {
            return token
        }

        // 如果已有刷新任务在进行，等待它完成（避免并发重复请求）
        if let existingTask = tokenRefreshTask {
            return try await existingTask.value
        }

        // 启动新的刷新任务
        let task = Task<String, Error> {
            // 再次检查缓存（等待期间可能已被其他任务刷新）
            if let token = cachedAccessToken,
               let expireTime = tokenExpireTime,
               Date() < expireTime {
                return token
            }

            defer { tokenRefreshTask = nil }

            let settings = AppSettings.shared

            let cleanedAppId = settings.feishuAppId.trimmingCharacters(in: .whitespacesAndNewlines)
            let cleanedAppSecret = settings.feishuAppSecret.trimmingCharacters(in: .whitespacesAndNewlines)

            guard !cleanedAppId.isEmpty, !cleanedAppSecret.isEmpty else {
                throw APIError.requestFailed(message: "App ID 或 App Secret 为空")
            }

            guard let url = URL(string: "https://open.feishu.cn/open-apis/auth/v3/tenant_access_token/internal") else {
                throw APIError.requestFailed(message: "无效的 API URL")
            }
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")

            let body: [String: String] = [
                "app_id": cleanedAppId,
                "app_secret": cleanedAppSecret
            ]

            request.httpBody = try JSONSerialization.data(withJSONObject: body)

            let configuration = URLSessionConfiguration.default
            configuration.timeoutIntervalForRequest = 30
            configuration.timeoutIntervalForResource = 60
            let session = URLSession(configuration: configuration)

            let (data, _) = try await session.data(for: request)

            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let code = json["code"] as? Int else {
                throw APIError.parseError
            }

            if code != 0 {
                let msg = json["msg"] as? String ?? "Unknown error"
                throw APIError.requestFailed(message: "\(msg) (code: \(code))")
            }

            guard let token = json["tenant_access_token"] as? String,
                  let expire = json["expire"] as? Int else {
                throw APIError.parseError
            }

            cachedAccessToken = token
            tokenExpireTime = Date().addingTimeInterval(TimeInterval(expire - 60))

            return token
        }

        tokenRefreshTask = task
        return try await task.value
    }
    
    /// 上传图片到飞书
    static func uploadImage(imagePath: String) async throws -> String {
        let settings = AppSettings.shared
        let token = try await getAccessToken()
        
        guard let url = URL(string: "https://open.feishu.cn/open-apis/drive/v1/medias/upload_all") else {
            throw APIError.requestFailed(message: "无效的上传 URL")
        }
        
        let boundary = UUID().uuidString
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        
        let imageData = try Data(contentsOf: URL(fileURLWithPath: imagePath))
        let fileName = URL(fileURLWithPath: imagePath).lastPathComponent
        
        // 文件大小检查（20MB限制）
        guard imageData.count < 20 * 1024 * 1024 else {
            throw APIError.requestFailed(message: "图片文件过大，必须小于20MB")
        }
        
        var body = Data()

        // file_name
        body.append(utf8Data("--\(boundary)\r\n"))
        body.append(utf8Data("Content-Disposition: form-data; name=\"file_name\"\r\n\r\n"))
        body.append(utf8Data("\(fileName)\r\n"))

        // parent_type
        body.append(utf8Data("--\(boundary)\r\n"))
        body.append(utf8Data("Content-Disposition: form-data; name=\"parent_type\"\r\n\r\n"))
        body.append(utf8Data("bitable_image\r\n"))

        // parent_node
        body.append(utf8Data("--\(boundary)\r\n"))
        body.append(utf8Data("Content-Disposition: form-data; name=\"parent_node\"\r\n\r\n"))
        body.append(utf8Data("\(settings.feishuAppToken)\r\n"))

        // size
        body.append(utf8Data("--\(boundary)\r\n"))
        body.append(utf8Data("Content-Disposition: form-data; name=\"size\"\r\n\r\n"))
        body.append(utf8Data("\(imageData.count)\r\n"))

        // file
        body.append(utf8Data("--\(boundary)\r\n"))
        body.append(utf8Data("Content-Disposition: form-data; name=\"file\"; filename=\"\(fileName)\"\r\n"))
        body.append(utf8Data("Content-Type: image/png\r\n\r\n"))
        body.append(imageData)
        body.append(utf8Data("\r\n"))

        body.append(utf8Data("--\(boundary)--\r\n"))
        
        request.httpBody = body
        
        // 配置超时（上传可能较慢）
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 60  // 上传60秒超时
        configuration.timeoutIntervalForResource = 120
        let session = URLSession(configuration: configuration)
        
        let (data, _) = try await session.data(for: request)
        
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let code = json["code"] as? Int else {
            throw APIError.parseError
        }
        
        if code != 0 {
            let msg = json["msg"] as? String ?? "Unknown error"
            throw APIError.requestFailed(message: msg)
        }
        
        guard let dataDict = json["data"] as? [String: Any],
              let fileToken = dataDict["file_token"] as? String else {
            throw APIError.parseError
        }
        
        return fileToken
    }
    
    /// 创建多维表格记录
    static func createRecord(username: String, orderId: String, fileToken: String?) async throws {
        let settings = AppSettings.shared
        let token = try await getAccessToken()
        
        let urlString = "https://open.feishu.cn/open-apis/bitable/v1/apps/\(settings.feishuAppToken)/tables/\(settings.feishuTableId)/records"
        guard let url = URL(string: urlString.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? urlString) else {
            throw APIError.requestFailed(message: "无效的飞书 URL，请检查 App Token 和 Table ID")
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        var fields: [String: Any] = [:]
        
        for config in settings.fieldConfigs where config.isEnabled {
            switch config.type {
            case .orderId:
                fields[config.feishuFieldName] = orderId
            case .username:
                fields[config.feishuFieldName] = username
            case .time:
                fields[config.feishuFieldName] = Int(Date().timeIntervalSince1970 * 1000)
            case .image:
                if let fileToken = fileToken {
                    fields[config.feishuFieldName] = [["file_token": fileToken]]
                }
            }
        }
        
        let body: [String: Any] = ["fields": fields]
        
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        
        let (data, _) = try await URLSession.shared.data(for: request)
        
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let code = json["code"] as? Int else {
            throw APIError.parseError
        }
        
        if code != 0 {
            let msg = json["msg"] as? String ?? "Unknown error"
            throw APIError.requestFailed(message: msg)
        }
    }
    
    /// 测试连接（验证所有配置）
    static func testConnection() async throws {
        let settings = AppSettings.shared
        let token = try await getAccessToken()
        
        // 尝试获取多维表格元数据，验证 App Token 和 Table ID 是否正确
        // 使用列举字段接口作为轻量级测试
        let testUrlString = "https://open.feishu.cn/open-apis/bitable/v1/apps/\(settings.feishuAppToken)/tables/\(settings.feishuTableId)/fields?page_size=1"
        guard let url = URL(string: testUrlString.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? testUrlString) else {
            throw APIError.requestFailed(message: "无效的飞书 URL，请检查 App Token 和 Table ID")
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        
        let (data, _) = try await URLSession.shared.data(for: request)
        
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let code = json["code"] as? Int else {
            throw APIError.parseError
        }
        
        if code != 0 {
            let msg = json["msg"] as? String ?? "Unknown error"
            // 复用错误处理逻辑，提供友好的报错
            throw APIError.requestFailed(message: "\(msg) (code: \(code))")
        }
    }
    
    enum APIError: LocalizedError {
        case parseError
        case requestFailed(message: String)
        
        var errorDescription: String? {
            switch self {
            case .parseError: return "解析响应失败"
            case .requestFailed(let msg):
                // 优化常见错误提示
                if msg.contains("1254035") {
                    return "保存失败：找不到指定列名。请检查「设置-字段映射」中的列名是否与飞书表格表头完全一致（注意空格）。"
                } else if msg.contains("1254001") {
                    return "保存失败：缺少必填字段。请检查飞书表格是否有必须填写的列，但我们在设置中未启用。"
                } else if msg.contains("1254603") || msg.contains("permission denied") || msg.contains("forbidden") {
                    return "保存失败：无权限。请点击多维表格右上角「...」->「添加文档应用」，添加你的机器人并设为【可编辑】。"
                } else if msg.contains("parent node not exist") {
                    return "上传失败：App Token 不存在或错误。请检查设置中的「App Token」是否填对（应为 bas 开头）。注意：不是 Table ID。"
                }
                return "请求失败: \(msg)"
            }
        }
    }
}
