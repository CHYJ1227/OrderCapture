import SwiftUI
import KeyboardShortcuts

struct SettingsView: View {
    var body: some View {
        NavigationSplitView {
            List(selection: $selectedTab) {
                Section {
                    Label("通用", systemImage: "gearshape")
                        .tag(0)
                    Label("AI配置", systemImage: "brain")
                        .tag(1)
                    Label("飞书配置", systemImage: "doc.text")
                        .tag(2)
                    Label("字段映射", systemImage: "list.bullet")
                        .tag(3)
                    Label("快捷键", systemImage: "keyboard")
                        .tag(4)
                } header: {
                    Text("设置")
                }

                Section {
                    Label("调试模式", systemImage: "ladybug")
                        .tag(5)
                    Label("日志管理", systemImage: "doc.plaintext")
                        .tag(6)
                } header: {
                    Text("高级")
                }
            }
            .listStyle(.sidebar)
            .frame(minWidth: 180, maxWidth: 220)
        } detail: {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    switch selectedTab {
                    case 0: GeneralSettingsTab()
                    case 1: AISettingsTab()
                    case 2: FeishuSettingsTab()
                    case 3: FieldSettingsTab()
                    case 4: ShortcutSettingsTab()
                    case 5: DebugSettingsTab()
                    case 6: LogManagementTab()
                    default: GeneralSettingsTab()
                    }

                    Spacer()
                }
                .padding()
                .frame(maxWidth: 650, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .frame(width: 800, height: 600)
    }

    @State private var selectedTab: Int? = 0
}

// MARK: - AI 模型服务设置 (OpenAI 兼容)
struct AISettingsTab: View {
    @ObservedObject private var settings = AppSettings.shared
    
    // State for managing list
    @State private var showingAddSheet = false
    @State private var editingProviderId: UUID? = nil
    
    // Temp state for editing
    @State private var tempName = ""
    @State private var tempBaseURL = "https://ark.cn-beijing.volces.com/api/v3"
    @State private var tempAPIKey = ""
    @State private var tempModel = ""
    
    @State private var availableModels: [String] = []
    @State private var isFetchingModels = false
    @State private var fetchError: String? = nil
    
    // AI 测试连接状态
    @State private var activeTestResult: String? = nil
    @State private var isTestingPrimary = false
    
    @State private var secondaryTestResult: String? = nil
    @State private var isTestingSecondary = false
    
    // 临时测试状态 (用于编辑页)
    @State private var tempTestResult: String? = nil
    @State private var isTempTesting = false
    
    // API Key 显示切换
    @State private var showAPIKey = false
    
    // 思考模式配置状态
    @State private var tempThinkingMode: AppSettings.AIProviderConfig.ThinkingMode = .auto
    @State private var tempIsThinkingEnabled: Bool = true
    @State private var tempThinkingLevel: String = "medium"
    
    var body: some View {
        VStack(spacing: 20) {
            // Header: Active Provider Selection
            GroupBox {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("主AI配置 (全量识别):")
                            .fontWeight(.medium)
                        Spacer()
                        
                        if settings.savedProviders.isEmpty {
                            Text("暂无配置，请添加")
                                .foregroundColor(.secondary)
                        } else {
                            Picker("", selection: $settings.activeProviderId) {
                                ForEach(settings.savedProviders) { provider in
                                    Text(provider.name).tag(Optional(provider.id))
                                }
                            }
                            .labelsHidden()
                            .frame(width: 180)
                        }
                    }
                    
                    Divider()
                    
                    HStack {
                        Text("辅助AI (验证订单号):")
                            .fontWeight(.medium)
                        Spacer()
                        
                        if settings.savedProviders.isEmpty {
                            Text("-")
                                .foregroundColor(.secondary)
                        } else {
                            Picker("", selection: $settings.secondaryAIProviderId) {
                                Text("不使用").tag(nil as UUID?)
                                ForEach(settings.savedProviders) { provider in
                                    Text(provider.name).tag(Optional(provider.id))
                                }
                            }
                            .labelsHidden()
                            .frame(width: 180)
                        }
                    }
                    
                    Text("辅助AI会二次验证订单号，两次结果不一致则需手动确认")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .padding(5)
            }
            
            // List of Saved Providers
            GroupBox(label: Label("配置列表", systemImage: "list.bullet")) {
                List {
                    ForEach(settings.savedProviders) { provider in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(provider.name)
                                    .fontWeight(.medium)
                                Text("\(provider.model) @ \(host(of: provider.baseURL))")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                            
                            // 复制按钮
                            Button(action: { duplicateProvider(provider) }) {
                                Image(systemName: "doc.on.doc")
                            }
                            .buttonStyle(.plain)
                            .help("复制此配置")
                            
                            // 编辑按钮
                            Button(action: { startEditing(provider) }) {
                                Image(systemName: "pencil")
                            }
                            .buttonStyle(.plain)
                            .help("编辑配置")
                            
                            // 删除按钮
                            Button(action: { deleteProvider(provider) }) {
                                Image(systemName: "trash")
                                    .foregroundColor(.red)
                            }
                            .buttonStyle(.plain)
                            .padding(.leading, 5)
                            .help("删除配置")
                        }
                        .padding(.vertical, 4)
                    }
                }
                .frame(height: 150)
                
                HStack {
                    Spacer()
                    Button("添加新配置") {
                        startAdding()
                    }
                }
                .padding(.top, 5)
            }
            
            // AI 测试连接 (主页测试)
            VStack(alignment: .leading, spacing: 10) {
                // 主AI 测试
                HStack {
                    Button(action: testPrimaryAIConnection) {
                        HStack {
                            if isTestingPrimary {
                                ProgressView()
                                    .scaleEffect(0.5)
                                    .frame(width: 16, height: 16)
                            }
                            Text("测试主AI连接")
                        }
                        .frame(minWidth: 100)
                    }
                    .disabled(isTestingPrimary || settings.activeProvider == nil)
                    
                    if let result = activeTestResult {
                        Text(result)
                            .foregroundColor(result.contains("成功") ? .green : .red)
                            .font(.caption)
                            .transition(.opacity)
                    }
                    
                    Spacer()
                }
                
                // 辅助AI 测试
                if settings.secondaryAIProviderId != nil {
                    HStack {
                        Button(action: testSecondaryAIConnection) {
                            HStack {
                                if isTestingSecondary {
                                    ProgressView()
                                        .scaleEffect(0.5)
                                        .frame(width: 16, height: 16)
                                }
                                Text("测试辅助AI连接")
                            }
                            .frame(minWidth: 100)
                        }
                        .disabled(isTestingSecondary)
                        
                        if let result = secondaryTestResult {
                            Text(result)
                                .foregroundColor(result.contains("成功") ? .green : .red)
                                .font(.caption)
                                .transition(.opacity)
                        }
                        
                        Spacer()
                    }
                }
            }
            
            Spacer()
        }
        .padding(.trailing, 20)
        .sheet(isPresented: $showingAddSheet) {
            editorSheet
        }
    }
    
    // MARK: - Editor Sheet
    var editorSheet: some View {
        VStack(spacing: 20) {
            Text(editingProviderId == nil ? "添加配置" : "编辑配置")
                .font(.headline)
            
            Form {
                TextField("配置名称", text: $tempName)
                TextField("Base URL", text: $tempBaseURL)
                
                // API Key 带显示切换
                HStack {
                    if showAPIKey {
                        TextField("API Key", text: $tempAPIKey)
                    } else {
                        SecureField("API Key", text: $tempAPIKey)
                    }
                    
                    Button(action: { showAPIKey.toggle() }) {
                        Image(systemName: showAPIKey ? "eye.slash" : "eye")
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help(showAPIKey ? "隐藏 API Key" : "显示 API Key")
                }
                
                VStack(alignment: .center, spacing: 5) {
                    HStack {
                        TextField("模型名称", text: $tempModel)
                        
                        Button(action: fetchModels) {
                            if isFetchingModels {
                                ProgressView().scaleEffect(0.5)
                            } else {
                                Image(systemName: "arrow.triangle.2.circlepath")
                            }
                        }
                        .disabled(tempBaseURL.isEmpty || tempAPIKey.isEmpty || isFetchingModels)
                        .help("从服务器拉取可用模型列表")
                    }
                    
                    if tempModel.isEmpty {
                        HStack {
                            Spacer()
                            Text("请填写模型名称，或点击右侧按钮自动拉取")
                                .font(.caption2)
                                .foregroundColor(.orange)
                            Spacer()
                        }
                    }
                }
                
                if !availableModels.isEmpty {
                    Picker("选择模型", selection: $tempModel) {
                        ForEach(availableModels, id: \.self) { model in
                            Text(model).tag(model)
                        }
                    }
                }
                
                if let error = fetchError {
                    Text(error)
                        .foregroundColor(.red)
                        .font(.caption)
                }
                
                // 思考模式配置
                GroupBox(label: Label("思考模式配置", systemImage: "brain")) {
                    VStack(alignment: .leading, spacing: 12) {
                        // 1. 启用开关
                        Toggle("启用深度思考", isOn: $tempIsThinkingEnabled)
                        
                        if tempIsThinkingEnabled {
                            Divider()
                            
                            // 2. 模式类型选择
                            VStack(alignment: .leading, spacing: 8) {
                                Text("思考模式类型:")
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                                
                                Picker("", selection: $tempThinkingMode) {
                                    ForEach(AppSettings.AIProviderConfig.ThinkingMode.allCases, id: \.self) { mode in
                                        Text(mode.displayName).tag(mode)
                                    }
                                }
                                .pickerStyle(.radioGroup)
                                
                                // 自动推荐提示
                                if tempThinkingMode == .auto && !tempModel.isEmpty {
                                    let detected = AppSettings.AIProviderConfig.detectThinkingMode(from: tempModel)
                                    Text("💡 检测到模型类型：\(detected.displayName)")
                                        .font(.caption)
                                        .foregroundColor(.orange)
                                }
                            }
                            
                            // 3. 豆包专用：思考程度
                            let resolvedMode = tempThinkingMode == .auto 
                                ? AppSettings.AIProviderConfig.detectThinkingMode(from: tempModel)
                                : tempThinkingMode
                            
                            if resolvedMode == .doubao {
                                Divider()
                                
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("思考程度:")
                                        .font(.subheadline)
                                        .foregroundColor(.secondary)
                                    
                                    Picker("", selection: $tempThinkingLevel) {
                                        Text("minimal（最快，不思考）").tag("minimal")
                                        Text("low（快速）💡 推荐").tag("low")
                                        Text("medium（平衡）").tag("medium")
                                        Text("high（最慢，最准）").tag("high")
                                    }
                                    .pickerStyle(.radioGroup)
                                    
                                    Text("💡 推荐使用 low 以平衡速度和精度")
                                        .font(.caption)
                                        .foregroundColor(.blue)
                                }
                            }
                        }
                    }
                    .padding(8)
                }
            }
            .padding()
            
            // 临时连接测试 (移出 Form 以便精确居中)
            VStack(spacing: 8) {
                Button(action: testTempConnection) {
                    HStack {
                        if isTempTesting {
                            ProgressView().scaleEffect(0.5).frame(width: 10, height: 10)
                        }
                        Text("测试连接")
                    }
                }
                // 仅在测试中禁用，允许点击后报错提示缺字段
                .disabled(isTempTesting)
                
                if let result = tempTestResult {
                    Text(result)
                        .foregroundColor(result.contains("成功") ? .green : .red)
                        .font(.caption)
                }
            }
            
            HStack {
                Button("取消") { showingAddSheet = false }
                Button("保存") { saveProvider() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(tempName.isEmpty || tempBaseURL.isEmpty || tempAPIKey.isEmpty || tempModel.isEmpty)
            }
        }
        .frame(width: 500, height: 650) // 调整高度以容纳思考模式配置
        .padding()
    }
    
    // MARK: - Logic
    
    private func host(of url: String) -> String {
        URL(string: url)?.host ?? url
    }
    
    private func startAdding() {
        tempName = ""
        tempBaseURL = ""
        tempAPIKey = ""
        tempModel = ""
        availableModels = []
        fetchError = nil
        editingProviderId = nil
        showAPIKey = false
        tempTestResult = nil // 重置测试结果
        
        // 思考模式默认值
        tempThinkingMode = .auto
        tempIsThinkingEnabled = true
        tempThinkingLevel = "medium"
        
        showingAddSheet = true
    }
    
    private func startEditing(_ provider: AppSettings.AIProviderConfig) {
        tempName = provider.name
        tempBaseURL = provider.baseURL
        tempAPIKey = provider.apiKey
        tempModel = provider.model
        availableModels = []
        
        // 加载思考模式配置
        tempThinkingMode = provider.thinkingMode
        tempIsThinkingEnabled = provider.isThinkingEnabled
        tempThinkingLevel = provider.thinkingLevel ?? "medium"
        fetchError = nil
        editingProviderId = provider.id
        showAPIKey = false
        tempTestResult = nil // 重置测试结果
        showingAddSheet = true
    }
    
    /// 复制配置
    private func duplicateProvider(_ provider: AppSettings.AIProviderConfig) {
        let newProvider = AppSettings.AIProviderConfig(
            name: "\(provider.name) (副本)",
            baseURL: provider.baseURL,
            apiKey: provider.apiKey,
            model: provider.model,
            thinkingMode: provider.thinkingMode,
            isThinkingEnabled: provider.isThinkingEnabled,
            thinkingLevel: provider.thinkingLevel
        )
        settings.savedProviders.append(newProvider)
    }
    
    private func saveProvider() {
        // 强制重新赋值数组以触发更新
        var currentProviders = settings.savedProviders
        
        if let id = editingProviderId {
            // Update
            if let index = currentProviders.firstIndex(where: { $0.id == id }) {
                currentProviders[index].name = tempName
                currentProviders[index].baseURL = tempBaseURL
                currentProviders[index].apiKey = tempAPIKey
                currentProviders[index].model = tempModel
                
                // 保存思考模式配置
                currentProviders[index].thinkingMode = tempThinkingMode
                currentProviders[index].isThinkingEnabled = tempIsThinkingEnabled
                currentProviders[index].thinkingLevel = tempThinkingLevel
            }
        } else {
            // Create
            let newProvider = AppSettings.AIProviderConfig(
                name: tempName,
                baseURL: tempBaseURL,
                apiKey: tempAPIKey,
                model: tempModel,
                thinkingMode: tempThinkingMode,
                isThinkingEnabled: tempIsThinkingEnabled,
                thinkingLevel: tempThinkingLevel
            )
            currentProviders.append(newProvider)
            
            // Auto select if first
            if currentProviders.count == 1 {
                settings.activeProviderId = newProvider.id
            }
        }
        
        // 写回
        settings.savedProviders = currentProviders
        showingAddSheet = false
    }
    
    private func deleteProvider(_ provider: AppSettings.AIProviderConfig) {
        settings.savedProviders.removeAll { $0.id == provider.id }
        if settings.activeProviderId == provider.id {
            settings.activeProviderId = settings.savedProviders.first?.id
        }
    }
    
    private func fetchModels() {
        isFetchingModels = true
        fetchError = nil
        
        Task {
            do {
                let models = try await AIProviderAPI.fetchModels(baseURL: tempBaseURL, apiKey: tempAPIKey)
                await MainActor.run {
                    self.availableModels = models.sorted()
                    if !models.isEmpty && tempModel.isEmpty, let first = models.first {
                        tempModel = first
                    }
                    isFetchingModels = false
                }
            } catch {
                await MainActor.run {
                    self.fetchError = "拉取失败: \(error.localizedDescription)"
                    isFetchingModels = false
                }
            }
        }
    }
    
    private func testPrimaryAIConnection() {
        isTestingPrimary = true
        activeTestResult = nil
        
        Task {
            do {
                _ = try await AIProviderAPI.testConnection()
                await MainActor.run {
                    activeTestResult = "✓ 主AI连接成功"
                    isTestingPrimary = false
                }
            } catch {
                await MainActor.run {
                    activeTestResult = "✗ \(error.localizedDescription)"
                    isTestingPrimary = false
                }
            }
        }
    }
    
    private func testSecondaryAIConnection() {
        guard let config = settings.secondaryAIConfig else { return }
        
        isTestingSecondary = true
        secondaryTestResult = nil
        
        Task {
            do {
                _ = try await AIProviderAPI.testConnection(config: config)
                await MainActor.run {
                    secondaryTestResult = "✓ 辅助AI连接成功"
                    isTestingSecondary = false
                }
            } catch {
                await MainActor.run {
                    secondaryTestResult = "✗ \(error.localizedDescription)"
                    isTestingSecondary = false
                }
            }
        }
    }
    
    private func testTempConnection() {
        isTempTesting = true
        tempTestResult = nil
        
        let config = AppSettings.AIProviderConfig(
            name: "Temp",
            baseURL: tempBaseURL,
            apiKey: tempAPIKey,
            model: tempModel
        )
        
        Task {
            do {
                _ = try await AIProviderAPI.testConnection(config: config)
                await MainActor.run {
                    self.tempTestResult = "✓ 连接成功"
                    self.isTempTesting = false
                }
            } catch {
                await MainActor.run {
                    self.tempTestResult = "✗ \(error.localizedDescription)"
                    self.isTempTesting = false
                }
            }
        }
    }
}

// MARK: - 飞书设置
struct FeishuSettingsTab: View {
    @ObservedObject private var settings = AppSettings.shared
    @State private var showAppSecret = false
    @State private var testResult: String?
    @State private var isTesting = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                GroupBox(label: Label("应用凭证", systemImage: "key")) {
                    VStack(alignment: .leading, spacing: 15) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("App ID")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            TextField("cli_...", text: $settings.feishuAppId)
                                .textFieldStyle(.roundedBorder)
                        }

                        VStack(alignment: .leading, spacing: 5) {
                            Text("App Secret")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            HStack {
                                if showAppSecret {
                                    TextField("应用密钥", text: $settings.feishuAppSecret)
                                } else {
                                    SecureField("应用密钥", text: $settings.feishuAppSecret)
                                }
                                Button(action: { showAppSecret.toggle() }) {
                                    Image(systemName: showAppSecret ? "eye.slash" : "eye")
                                        .foregroundColor(.secondary)
                                }
                                .buttonStyle(.plain)
                                .help(showAppSecret ? "隐藏 App Secret" : "显示 App Secret")
                            }
                        }
                    }
                    .padding()
                }

                GroupBox(label: Label("多维表格", systemImage: "tablecells")) {
                    VStack(alignment: .leading, spacing: 15) {
                        VStack(alignment: .leading) {
                            Text("App Token (表格标识)")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            TextField("bas...", text: $settings.feishuAppToken)
                                .textFieldStyle(.roundedBorder)
                        }

                        VStack(alignment: .leading, spacing: 5) {
                            Text("Table ID (数据表ID)")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            TextField("通常是 tbl 开头的字符串", text: $settings.feishuTableId)
                                .textFieldStyle(.roundedBorder)
                        }
                    }
                    .padding()
                }

                HStack {
                    Button(action: testConnection) {
                        HStack {
                            if isTesting {
                                ProgressView()
                                    .scaleEffect(0.5)
                                    .frame(width: 16, height: 16)
                            }
                            Text("测试连接")
                        }
                        .frame(minWidth: 100)
                    }
                    .disabled(isTesting || settings.feishuAppId.isEmpty || settings.feishuAppSecret.isEmpty)

                    if let result = testResult {
                        Text(result)
                            .foregroundColor(result.contains("成功") ? .green : .red)
                            .font(.caption)
                            .transition(.opacity)
                    }

                    Spacer()
                }
            }
            .padding(.trailing, 20)
        }
    }

    private func testConnection() {
        isTesting = true
        testResult = nil

        Task {
            do {
                try await FeishuAPI.testConnection()
                await MainActor.run {
                    testResult = "✓ 连接成功"
                    isTesting = false
                }
            } catch {
                await MainActor.run {
                    testResult = "✗ \(error.localizedDescription)"
                    isTesting = false
                }
            }
        }
    }
}

// MARK: - 字段映射设置
struct FieldSettingsTab: View {
    @ObservedObject private var settings = AppSettings.shared
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                GroupBox(label: Label("字段映射配置", systemImage: "list.bullet")) {
                    VStack(alignment: .leading, spacing: 0) { // 调整间距为0，因为 List 自带分割线
                        ForEach($settings.fieldConfigs) { $config in
                            VStack(alignment: .leading, spacing: 5) {
                                HStack {
                                    Toggle("", isOn: $config.isEnabled)
                                        .labelsHidden()
                                        .toggleStyle(.checkbox)
                                    
                                    Text(config.type.rawValue)
                                        .font(.subheadline)
                                        .bold()
                                        .foregroundColor(config.isEnabled ? .primary : .secondary)
                                    
                                    Spacer()
                                    
                                    if config.isEnabled {
                                        TextField("飞书列名", text: $config.feishuFieldName)
                                            .textFieldStyle(.roundedBorder)
                                            .frame(maxWidth: 200)
                                    } else {
                                        Text("已禁用")
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                    }
                                }
                                .padding(.vertical, 8)
                                
                                Divider()
                            }
                        }
                    }
                    .padding()
                }
                
                VStack(alignment: .leading, spacing: 5) {
                    Text("说明：")
                        .font(.caption)
                        .bold()
                    Text("1. 勾选需要同步的字段。")
                        .font(.caption)
                    Text("2. 在右侧输入框中填写飞书多维表格中对应的**列名称**。")
                        .font(.caption)
                    Text("3. 如果您不需要某个字段（例如不需要同步时间），请取消勾选。")
                        .font(.caption)
                }
                .foregroundColor(.secondary)
                .padding(.horizontal)
            }
            .padding(.trailing, 20)
        }
    }
}

// MARK: - 快捷键设置
struct ShortcutSettingsTab: View {
    @State private var currentShortcut: String = ""
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                GroupBox(label: Label("快捷键配置", systemImage: "command")) {
                    VStack(alignment: .leading, spacing: 15) {
                        HStack {
                            Text("截图快捷键")
                            Spacer()
                            
                            // 显示当前快捷键
                            Text(currentShortcut.isEmpty ? "⌘⇧S (默认)" : currentShortcut)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Color(NSColor.controlBackgroundColor))
                                .cornerRadius(6)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6)
                                        .stroke(Color.gray.opacity(0.3), lineWidth: 1)
                                )
                            
                            Button("重置") {
                                KeyboardShortcuts.setShortcut(.init(.s, modifiers: [.command, .shift]), for: .captureScreen)
                                updateCurrentShortcut()
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }
                    .padding()
                }
                
                VStack(alignment: .leading, spacing: 8) {
                    Text("说明：")
                        .font(.caption)
                        .fontWeight(.semibold)
                    Text("• 默认快捷键为 ⌘⇧S (Command+Shift+S)")
                        .font(.caption)
                    Text("• 如需修改快捷键，请在系统设置 → 键盘 → 快捷键中配置")
                        .font(.caption)
                }
                .foregroundColor(.secondary)
                .padding(.leading, 5)
            }
            .padding(.trailing, 20)
        }
        .onAppear {
            updateCurrentShortcut()
        }
    }
    
    private func updateCurrentShortcut() {
        if let shortcut = KeyboardShortcuts.getShortcut(for: .captureScreen) {
            currentShortcut = shortcut.description
        } else {
            currentShortcut = ""
        }
    }
}

// MARK: - 调试模式设置
struct DebugSettingsTab: View {
    @ObservedObject private var settings = AppSettings.shared
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                GroupBox(label: Label("调试模式", systemImage: "ladybug")) {
                    VStack(alignment: .leading, spacing: 15) {
                        Toggle("启用调试模式", isOn: $settings.debugMode)
                            .toggleStyle(.switch)
                        
                        Divider()
                        
                        VStack(alignment: .leading, spacing: 8) {
                            Text("调试模式功能：")
                                .font(.headline)
                            
                            HStack(alignment: .top) {
                                Text("•")
                                Text("跳过重复订单检测 - 可以用同一个截图反复测试")
                            }
                            .font(.caption)
                            
                            HStack(alignment: .top) {
                                Text("•")
                                Text("正常上传飞书 - 可以查看图片裁剪效果")
                            }
                            .font(.caption)
                            
                            HStack(alignment: .top) {
                                Text("•")
                                Text("显示Debug标记 - 通知会显示🔧图标")
                            }
                            .font(.caption)
                        }
                        .foregroundColor(.secondary)
                        
                        Divider()
                        
                        HStack {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundColor(.orange)
                            Text("测试完成后请记得关闭调试模式")
                                .font(.caption)
                                .foregroundColor(.orange)
                        }
                    }
                    .padding()
                }
            }
            .padding(.trailing, 20)
        }
    }
}

#Preview {
    SettingsView()
}
