import Foundation
import SwiftUI

// MARK: - History Record Model
struct HistoryRecord: Identifiable, Codable, Equatable {
    var id: UUID
    var timestamp: Date
    var localImagePath: String // 保存相对路径或绝对路径，建议存文件名，运行时拼接受沙盒影响
    var status: Status
    var resultText: String? // USERNAME | ORDER_ID
    var errorMessage: String?
    
    enum Status: String, Codable {
        case processing
        case success
        case failure
    }
    
    // 方便获取完整路径
    var fullImageURL: URL? {
        let fileManager = FileManager.default
        // 使用 Application Support 目录，避免触发文档访问权限
        guard let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
        return appSupport.appendingPathComponent("OrderCapture").appendingPathComponent("HistoryImages").appendingPathComponent(localImagePath)
    }
}

// MARK: - History Manager
class HistoryManager: ObservableObject {
    static let shared = HistoryManager()
    
    @Published var records: [HistoryRecord] = [] {
        didSet {
            saveRecords()
        }
    }
    
    private let defaults = UserDefaults.standard
    private let kHistoryRecords = "history_records_v1"
    private let imageDirectoryName = "HistoryImages"
    
    private init() {
        loadRecords()
        createImageDirectory()
    }
    
    // MARK: - Data Management
    
    /// 添加新记录（将临时图片移动到持久化目录）
    func addRecord(tempImagePath: String) -> HistoryRecord? {
        let id = UUID()
        let fileName = "\(id.uuidString).png"
        
        do {
            let fileManager = FileManager.default
            // 使用 Application Support 目录，避免触发文档访问权限
            guard let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
                Logger.shared.log("Failed to get Application Support directory")
                return nil
            }
            
            let appFolder = appSupport.appendingPathComponent("OrderCapture")
            let historyDir = appFolder.appendingPathComponent(imageDirectoryName)
            let destinationURL = historyDir.appendingPathComponent(fileName)
            
            // 移动文件 (如果移动失败尝试复制)
            if fileManager.fileExists(atPath: tempImagePath) {
                try fileManager.moveItem(atPath: tempImagePath, toPath: destinationURL.path)
            }
            
            let newRecord = HistoryRecord(
                id: id,
                timestamp: Date(),
                localImagePath: fileName, // 只存文件名
                status: .processing,
                resultText: nil,
                errorMessage: nil
            )
            
            DispatchQueue.main.async {
                self.records.insert(newRecord, at: 0)
                self.cleanOldRecords() // 触发清理
            }
            
            Logger.shared.log("History record added: \(id)")
            return newRecord
            
        } catch {
            Logger.shared.log("Failed to save history image: \(error)")
            return nil
        }
    }
    
    /// 更新记录状态
    func updateStatus(id: UUID, status: HistoryRecord.Status, resultText: String? = nil, errorMessage: String? = nil) {
        DispatchQueue.main.async {
            if let index = self.records.firstIndex(where: { $0.id == id }) {
                var record = self.records[index]
                record.status = status
                if let resultText = resultText { record.resultText = resultText }
                if let errorMessage = errorMessage { record.errorMessage = errorMessage }
                self.records[index] = record
            }
        }
    }
    
    /// 删除记录
    func deleteRecord(_ record: HistoryRecord) {
        // 删除文件
        if let url = record.fullImageURL {
            try? FileManager.default.removeItem(at: url)
        }
        // 删除数据
        if let index = records.firstIndex(where: { $0.id == record.id }) {
            records.remove(at: index)
        }
    }
    
    /// 清空所有
    func clearAll() {
        for record in records {
            if let url = record.fullImageURL {
                try? FileManager.default.removeItem(at: url)
            }
        }
        records.removeAll()
    }
    
    /// 检查订单号是否已存在（重复检测）
    func containsOrderId(_ orderId: String) -> Bool {
        return records.contains { record in
            guard record.status == .success, let resultText = record.resultText else { return false }
            return resultText.contains(orderId)
        }
    }
    
    // MARK: - Persistence
    
    private func loadRecords() {
        if let data = defaults.data(forKey: kHistoryRecords),
           let savedRecords = try? JSONDecoder().decode([HistoryRecord].self, from: data) {
            self.records = savedRecords
        }
    }
    
    private func saveRecords() {
        if let data = try? JSONEncoder().encode(records) {
            defaults.set(data, forKey: kHistoryRecords)
        }
    }
    
    private func createImageDirectory() {
        let fileManager = FileManager.default
        // 使用 Application Support 目录，避免触发文档访问权限
        if let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            let appFolder = appSupport.appendingPathComponent("OrderCapture")
            let historyDir = appFolder.appendingPathComponent(imageDirectoryName)
            if !fileManager.fileExists(atPath: historyDir.path) {
                try? fileManager.createDirectory(at: historyDir, withIntermediateDirectories: true)
            }
        }
    }
    
    // MARK: - Cleanup
    
    private func cleanOldRecords() {
        // 规则：保留最近 100 条
        let maxCount = 100
        if records.count > maxCount {
            let recordsToDelete = records.suffix(from: maxCount)
            for record in recordsToDelete {
                if let url = record.fullImageURL {
                    try? FileManager.default.removeItem(at: url)
                }
            }
            records = Array(records.prefix(maxCount))
        }
        
        // 规则：清理超过 7 天的成功记录
        let sevenDaysAgo = Date().addingTimeInterval(-7 * 24 * 3600)
        let expireRecords = records.filter { $0.timestamp < sevenDaysAgo && $0.status == .success }
        for record in expireRecords {
            deleteRecord(record)
        }
    }
}
