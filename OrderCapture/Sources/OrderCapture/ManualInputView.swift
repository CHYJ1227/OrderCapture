import SwiftUI

struct ManualInputView: View {
    let imagePath: String
    let recordID: UUID?
    let initialUsername: String?
    let initialRawOrderId: String?
    
    @State private var username: String = ""
    @State private var orderId: String = ""
    @State private var isSubmitting = false
    @State private var errorMessage: String?
    
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        VStack(spacing: 20) {
            // 标题
            HStack {
                Image(systemName: "pencil.and.list.clipboard")
                    .font(.title2)
                    .foregroundColor(.orange)
                Text("手动填写订单信息")
                    .font(.headline)
            }
            
            // 提示信息
            if let rawOrderId = initialRawOrderId, !rawOrderId.isEmpty {
                Text("AI识别结果: \(rawOrderId)")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .padding(.horizontal)
                    .padding(.vertical, 4)
                    .background(Color.yellow.opacity(0.2))
                    .cornerRadius(4)
            }
            
            // 图片预览
            if let nsImage = NSImage(contentsOfFile: imagePath) {
                Image(nsImage: nsImage)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 150)
                    .cornerRadius(8)
                    .shadow(radius: 2)
            }
            
            // 输入表单
            Form {
                TextField("用户昵称", text: $username)
                    .textFieldStyle(.roundedBorder)
                
                TextField("订单号 (P + 18位数字)", text: $orderId)
                    .textFieldStyle(.roundedBorder)
                    .onChange(of: orderId) { _ in
                        // 自动格式化：去除空格
                        orderId = orderId.trimmingCharacters(in: .whitespaces)
                    }
            }
            .padding(.horizontal)
            
            // 订单号格式提示
            if !orderId.isEmpty && !isValidOrderId(orderId) {
                Text("⚠️ 订单号格式不正确，需要 P + 18位数字")
                    .font(.caption)
                    .foregroundColor(.orange)
            }
            
            // 错误信息
            if let error = errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundColor(.red)
            }
            
            // 按钮
            HStack(spacing: 20) {
                Button("取消") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                
                Button("保存到飞书") {
                    submitManualInput()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(orderId.isEmpty || !isValidOrderId(orderId) || isSubmitting)
            }
            .padding(.top, 10)
        }
        .padding(20)
        .frame(width: 400, height: 450)
        .onAppear {
            username = initialUsername ?? ""
            // 如果 AI 返回的包含有效部分，尝试提取
            if let raw = initialRawOrderId {
                orderId = extractOrderId(from: raw) ?? raw
            }
        }
    }
    
    private func isValidOrderId(_ id: String) -> Bool {
        let pattern = "^P\\d{18}$"
        return id.range(of: pattern, options: .regularExpression) != nil
    }
    
    private func extractOrderId(from text: String) -> String? {
        let pattern = "P\\d{18}"
        if let range = text.range(of: pattern, options: .regularExpression) {
            return String(text[range])
        }
        return nil
    }
    
    private func submitManualInput() {
        guard isValidOrderId(orderId) else {
            errorMessage = "订单号格式不正确"
            return
        }
        
        // 检查重复
        if HistoryManager.shared.containsOrderId(orderId) {
            errorMessage = "该订单号已存在，请勿重复提交"
            return
        }
        
        isSubmitting = true
        errorMessage = nil
        
        Task {
            do {
                // 上传图片（如果有）
                var fileToken: String? = nil
                if FileManager.default.fileExists(atPath: imagePath) {
                    fileToken = try await FeishuAPI.uploadImage(imagePath: imagePath)
                }
                
                // 创建记录
                try await FeishuAPI.createRecord(
                    username: username.isEmpty ? "手动填写" : username,
                    orderId: orderId,
                    fileToken: fileToken
                )
                
                // 更新历史记录状态
                let resultText = "用户: \(username.isEmpty ? "-" : username) | 订单: \(orderId)"
                if let id = recordID {
                    HistoryManager.shared.updateStatus(id: id, status: .success, resultText: resultText)
                }
                
                Logger.shared.log("Manual input saved successfully: \(orderId)")
                
                await MainActor.run {
                    isSubmitting = false
                    dismiss()
                }
                
            } catch {
                await MainActor.run {
                    isSubmitting = false
                    errorMessage = error.localizedDescription
                }
            }
        }
    }
}
