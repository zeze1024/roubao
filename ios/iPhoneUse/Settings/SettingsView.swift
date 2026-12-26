//
//  SettingsView.swift
//  iPhoneUse
//
//  A setup checklist first (what the agent needs to run), then agent options.
//  Each checklist row opens the screen that fixes it.
//

import CoreLocation
import SwiftUI
import WebKit

private enum Links {
    static let repo = URL(string: "https://github.com/Turbo1123/roubao")!
    static let pairingFileGuide = URL(string: "https://github.com/Turbo1123/roubao/blob/main/ios/docs/INSTALL.md")!
    static let openRouterKeys = URL(string: "https://openrouter.ai/settings/keys")!
}

struct SettingsView: View {
    @ObservedObject private var asr = ASRSettings.shared
    @ObservedObject private var llm = LLMSettings.shared
    @ObservedObject private var connection = Connection.shared
    @ObservedObject private var location = BackgroundLocationManager.shared
    @AppStorage("keepAliveLocation") private var keepAliveLocation = true
    @Environment(\.scenePhase) private var scenePhase

    @State private var hasPairingFile = Connection.shared.hasPairingFile
    @State private var isShowingPairingFilePicker = false
    @State private var pairingMessage: (text: String, isError: Bool)?
    @State private var showClearHistoryConfirmation = false
    @State private var showDoubaoLogin = false
    @ObservedObject private var doubao = DoubaoMemberSession.shared

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    NavigationLink { LLMSettingsView(settings: llm) } label: {
                        CheckRow("模型配置", detail: llm.problem ?? "\(llm.provider.title) · \(llm.model)",
                                 state: llm.problem == nil ? .done : .error)
                    }
                    Button { isShowingPairingFilePicker = true } label: {
                        CheckRow("配对文件", detail: hasPairingFile ? "已导入，点击替换" : "点击导入",
                                 state: hasPairingFile ? .done : .error)
                    }
                    .buttonStyle(.haptic(.plain))
                    if let pairingMessage {
                        Text(pairingMessage.text)
                            .font(.caption)
                            .foregroundStyle(pairingMessage.isError ? .red : .secondary)
                    }
                    NavigationLink { ConnectionSettingsView(connection: connection) } label: {
                        CheckRow("手机连接", detail: connection.step.summary, state: connection.step.checkState)
                    }
                    NavigationLink { BackgroundSettingsView(location: location) } label: {
                        CheckRow("后台运行", detail: backgroundDetail, state: backgroundState)
                    }
                } header: {
                    Text("首次设置")
                } footer: {
                    Link("如何获取配对文件", destination: Links.pairingFileGuide)
                }

                Section("豆包会员扫码（仅聊天副槽）") {
                    Button { showDoubaoLogin = true } label: {
                        CheckRow("豆包会员", detail: doubao.isLoggedIn ? "已登录，点此测试或退出" : "扫码登录一次",
                                 state: doubao.isLoggedIn ? .done : .warning)
                    }
                    .buttonStyle(.haptic(.plain))
                    Text("用你的豆包会员额度做纯文字问答。豆包网页接口不支持图片输入与工具调用，不能作为驱动屏幕的主模型；主模型请在上方选「① 豆包·火山方舟」。该通道为非官方接口，可能触发风控。")
                        .font(.caption).foregroundStyle(.secondary)
                }

                Section("语音识别") {
                    Picker("服务", selection: $asr.provider) {
                        Text("豆包 / 火山引擎").tag("volc")
                        Text("OpenRouter").tag("openrouter")
                    }
                    if asr.provider == "volc" {
                        SecureField("ASR API Key", text: $asr.apiKey)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                        Text("独立于主模型配置。录音在手机内转换为 16kHz 单声道 PCM，直接发送火山引擎识别；Key 保存在本机钥匙串。")
                            .font(.caption).foregroundStyle(.secondary)
                    } else {
                        Picker("模型", selection: $llm.voiceModel) {
                            ForEach(Set(LLMSettings.voiceModels + [llm.voiceModel]).sorted(), id: \.self) { Text($0).tag($0) }
                        }
                        Picker("语言", selection: $llm.voiceLanguage) {
                            Text("自动检测").tag("")
                            ForEach(LLMSettings.voiceLanguages, id: \.self) { Text($0).tag($0) }
                        }
                        Text("需要主模型配置选择 OpenRouter 并填写其 Key。")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }

                Section("任务执行") {
                    NavigationLink("JEV 视觉定位") { JevSettingsView() }
                    Stepper("初始步数：\(llm.maxSteps)", value: $llm.maxSteps, in: 5...200, step: 5)
                    Text("到达步数后通知并询问你；选择继续可增加50步，已有进度和截图会保留。").font(.caption).foregroundStyle(.secondary)
                    Button("恢复上次中断任务") { PhoneAgent.shared.resumeLastTask() }
                    NavigationLink("系统提示词") { SystemPromptEditor(settings: llm) }
                    NavigationLink("快捷指令与链接") { ShortcutsGuideView() }
                    Button("清空记录", role: .destructive) { showClearHistoryConfirmation = true }
                        .confirmationDialog("Delete all sessions?", isPresented: $showClearHistoryConfirmation, titleVisibility: .visible) {
                            Button("清空记录", role: .destructive) { PhoneAgent.shared.clearHistory() }
                        }
                }

                Section("关于") {
                    Link("GitHub", destination: Links.repo)
                    NavigationLink("开源致谢") { CreditsView() }
                    LabeledContent("版本", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")
                }
            }
            .navigationTitle("设置")
            .scrollDismissesKeyboard(.interactively)
        }
        .task { await connection.connect() } // no-op when connected; retries after a failure
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { hasPairingFile = connection.hasPairingFile }
        }
        .sheet(isPresented: $showDoubaoLogin) {
            NavigationStack { DoubaoMemberView(session: doubao) }
        }
        .fileImporter(
            isPresented: $isShowingPairingFilePicker,
            allowedContentTypes: PairingFileStore.supportedContentTypes
        ) { result in
            do {
                try PairingFileStore.importFromPicker(result.get())
                hasPairingFile = true
                pairingMessage = ("Imported. Connecting…", false)
                Task { await connection.connect(force: true) }
            } catch {
                pairingMessage = ("Import failed: \(error.localizedDescription)", true)
            }
        }
    }

    // Amber, not red: silent audio still keeps most runs alive.
    private var backgroundState: CheckState {
        if !keepAliveLocation && location.authorization != .denied { return .done } // audio only, chosen
        return location.authorization == .authorizedAlways ? .done : .warning
    }

    private var backgroundDetail: String {
        if !keepAliveLocation && location.authorization != .denied { return "Silent audio" }
        switch location.authorization {
        case .authorizedAlways: return "Silent audio + location"
        case .notDetermined: return "Allow location access for reliability"
        case .authorizedWhenInUse: return "Set location access to Always"
        default: return "Location refused: silent audio only"
        }
    }
}

enum CheckState { case done, warning, error, working }

private struct CheckRow: View {
    let title: String
    let detail: String
    let state: CheckState

    init(_ title: String, detail: String, state: CheckState) {
        self.title = title
        self.detail = detail
        self.state = state
    }

    var body: some View {
        HStack(spacing: 12) {
            Group {
                switch state {
                case .done: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                case .warning: Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.orange)
                case .error: Image(systemName: "xmark.circle.fill").foregroundStyle(.red)
                case .working: ProgressView()
                }
            }
            .font(.title3)
            .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).foregroundStyle(.primary)
                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(3)
            }
            Spacer(minLength: 0)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

private extension Connection.Step {
    var summary: String {
        switch self {
        case .idle: "尚未连接"
        case .working(let message): message
        case .ready: VPNMode.current == .localDevVPN ? "Connected through LocalDevVPN" : "已连接此 iPhone"
        case .failed(let message): message
        }
    }

    var checkState: CheckState {
        switch self {
        case .idle: .warning
        case .working: .working
        case .ready: .done
        case .failed: .error
        }
    }
}

private struct LLMSettingsView: View {
    @ObservedObject var settings: LLMSettings
    @State private var isTesting = false
    @State private var testMessage: (text: String, isError: Bool)?

    var body: some View {
        Form {
            Section {
                Picker("服务商", selection: $settings.provider) {
                    ForEach(LLMProvider.allCases) { Text($0.title).tag($0) }
                }
                if settings.provider == .custom {
                    TextField("接口地址", text: $settings.customURL, prompt: Text(verbatim: "https://…/v1"))
                        .keyboardType(.URL)
                }
                SecureField("API Key", text: $settings.apiKey,
                            prompt: Text(settings.provider.keyHint))
                ModelPicker(settings: settings)
            } footer: {
                if settings.provider == .openRouter {
                    Link("Get an OpenRouter key", destination: Links.openRouterKeys)
                } else {
                    Text("主模型必须同时支持图片输入与工具调用。① 与 ② 共用火山方舟 Key（新用户有免费额度），③ 可用硅基流动免费额度。Key 仅存本机钥匙串。")
                }
            }
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()

            Section {
                Button(settings.provider == .openRouter ? "测试 OpenRouter 连接" : "测试连接") {
                    isTesting = true
                    testMessage = nil
                    Task {
                        testMessage = await settings.testConnection()
                        isTesting = false
                    }
                }
                .disabled(isTesting)
                if isTesting {
                    ProgressView()
                } else if let testMessage {
                    Text(testMessage.text)
                        .font(.caption)
                        .foregroundStyle(testMessage.isError ? .red : .green)
                }
            }
        }
        .navigationTitle("模型配置")
        .scrollDismissesKeyboard(.interactively)
    }
}

private struct ConnectionSettingsView: View {
    @ObservedObject var connection: Connection
    @AppStorage(VPNMode.key) private var vpnMode = VPNMode.builtIn
    @State private var showDDIConfirmation = false
    @State private var isRedownloadingDDI = false
    @State private var ddiProgress = 0.0
    @State private var ddiMessage: (text: String, isError: Bool)?

    var body: some View {
        Form {
            Section {
                CheckRow("Status", detail: connection.step.summary, state: connection.step.checkState)
                Picker("VPN", selection: $vpnMode) {
                    Text("Built-in").tag(VPNMode.builtIn)
                    Text("LocalDevVPN").tag(VPNMode.localDevVPN)
                }
                Button("重新连接") { Task { await connection.connect(force: true, userInitiated: true) } }
                    .disabled(connection.step.checkState == .working || !connection.hasPairingFile)
                if connection.blockedByCellular {
                    Link("添加蜂窝连接助手", destination: CellularShortcut.installURL)
                    Button("已添加助手，一键连接") {
                        UserDefaults.standard.set(true, forKey: "cellularHelperEnabled")
                        Task { await connection.connect(force: true, userInitiated: true) }
                    }
                    .disabled(connection.step.checkState == .working)
                }
            } footer: {
                if vpnMode == .builtIn {
                    Text("Starts the built-in VPN, connects to this iPhone's developer services and mounts the developer disk image.")
                } else {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("For builds without the VPN entitlement (free Apple ID). Turn on LocalDevVPN, then Reconnect: it connects to this iPhone's developer services and mounts the developer disk image.")
                        Link("Get LocalDevVPN", destination: VPNMode.localDevVPNURL)
                    }
                }
            }
            Section {
                Button("Redownload Developer Disk Image") { showDDIConfirmation = true }
                    .disabled(isRedownloadingDDI)
                if isRedownloadingDDI {
                    ProgressView(value: ddiProgress)
                } else if let ddiMessage {
                    Text(ddiMessage.text)
                        .font(.caption)
                        .foregroundStyle(ddiMessage.isError ? .red : .secondary)
                }
            } footer: {
                Text("Only if mounting keeps failing, e.g. after an iOS update.")
            }
        }
        .navigationTitle("Phone Connection")
        .confirmationDialog("Redownload the developer disk image?", isPresented: $showDDIConfirmation, titleVisibility: .visible) {
            Button("Redownload", role: .destructive) { redownloadDDI() }
        }
    }

    private func redownloadDDI() {
        isRedownloadingDDI = true
        ddiMessage = nil
        Task {
            do {
                try await DeveloperDiskImageService.shared.redownload { progress, _ in
                    Task { @MainActor in ddiProgress = progress }
                }
                ddiMessage = ("Developer disk image downloaded.", false)
            } catch {
                ddiMessage = ("Download failed: \(error.localizedDescription)", true)
            }
            isRedownloadingDDI = false
        }
    }
}

private struct BackgroundSettingsView: View {
    @ObservedObject var location: BackgroundLocationManager
    @AppStorage("keepAliveAudio") private var keepAliveAudio = true
    @AppStorage("keepAliveLocation") private var keepAliveLocation = true

    var body: some View {
        Form {
            Section {
                LabeledContent("Location access", value: authorizationText)
                if location.authorization == .notDetermined {
                    Button("Allow Location Access") { location.requestAuthorizationIfNeeded() }
                } else if location.authorization != .authorizedAlways {
                    Button("Open iOS Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }
                }
            } footer: {
                Text("Background location only keeps the agent alive with \"Always\" access.")
            }
            Section {
                Toggle("Silent Audio", isOn: $keepAliveAudio)
                    .onChange(of: keepAliveAudio) { _, enabled in
                        if !enabled, !keepAliveLocation { keepAliveLocation = true }
                        keepAliveDidChange()
                    }
                Toggle("Background Location", isOn: $keepAliveLocation)
                    .onChange(of: keepAliveLocation) { _, enabled in
                        if enabled {
                            location.requestAuthorizationIfNeeded()
                        } else if !keepAliveAudio {
                            keepAliveAudio = true
                        }
                        keepAliveDidChange()
                    }
            } footer: {
                Text("Keeps the agent running while it uses other apps. At least one stays on.")
            }
        }
        .navigationTitle("Run in Background")
    }

    private var authorizationText: String {
        switch location.authorization {
        case .authorizedAlways: "Always"
        case .authorizedWhenInUse: "While Using"
        case .notDetermined: "Not asked"
        default: "Refused"
        }
    }

    private func keepAliveDidChange() {
        BackgroundAudioManager.shared.configurationDidChange()
        BackgroundLocationManager.shared.configurationDidChange()
    }
}

private struct SystemPromptEditor: View {
    @ObservedObject var settings: LLMSettings

    var body: some View {
        TextEditor(text: $settings.systemPrompt)
            .font(.callout)
            .padding(.horizontal)
            .navigationTitle("系统提示词")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Button("Reset") { settings.systemPrompt = LLMSettings.defaultSystemPrompt }
                    .disabled(settings.systemPrompt == LLMSettings.defaultSystemPrompt)
            }
    }
}

private struct CreditsView: View {
    private let credits: [(name: String, detail: String, url: String)] = [
        ("iphone-use-app", "肉包 iOS 的应用与设备连接基础，AGPL-3.0。", "https://github.com/EliotAndres/iphone-use-app"),
        ("AgentRunKit", "iPhone 本机任务循环、工具审批与检查点恢复，MIT。", "https://github.com/Tom-Ryder/AgentRunKit"),
        ("SwiftOpenAI", "模型接口协议适配，MIT。", "https://github.com/jamesrochabrun/SwiftOpenAI"),
        ("StikDebug", "The tunnel, pairing file and developer disk image code is based on StikDebug by Stephen and contributors.",
         "https://github.com/StephenDev0/StikDebug"),
        ("idevice", "Rust library that talks to the iPhone's developer services.",
         "https://github.com/jkcoxson/idevice"),
        ("LocalDevVPN / StosVPN", "The loopback VPN is based on StosVPN by the SideStore Team, via LocalDevVPN.",
         "https://github.com/jkcoxson/LocalDevVPN"),
        ("ESP32 iPhone Agent by Henry Yuan", "模型配置、本地 OCR 与 JEV 视觉决策分层参考。",
         "https://github.com/onehumanbeing/esp32-iphone-agent"),
        ("DeveloperDiskImage", "Developer disk images downloaded at first launch.",
         "https://github.com/doronz88/DeveloperDiskImage"),
    ]

    var body: some View {
        List(credits, id: \.name) { credit in
            Link(destination: URL(string: credit.url)!) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(credit.name).foregroundStyle(.primary)
                    Text(credit.detail).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("开源致谢")
    }
}

// MARK: - 豆包会员扫码登录（仅聊天副槽）

/// 用豆包会员账号扫码登录，保存会话 Cookie 到本机钥匙串，提供纯文字问答。
/// 注意：豆包网页接口只有 text_block，不支持 image_url 与标准 tools/function calling，
/// 因此本通道不能作为肉包屏幕操作 Agent 的主模型；主模型请使用火山方舟等兼容接口。
@MainActor
final class DoubaoMemberSession: ObservableObject {
    static let shared = DoubaoMemberSession()

    private enum Key {
        static let cookie = "doubao.member.cookie"
        static let userAgent = "doubao.member.ua"
    }
    private static let loginURL = "https://www.doubao.com/chat/"
    private static let verifyURL = "https://www.doubao.com/passport/account/info/v2/?aid=497858&device_platform=web"
    private static let chatEndpoint = "https://www.doubao.com/chat/completion"
    private static let botID = "7338286299411103781"
    private static let coreCookies = ["sessionid", "uid_tt", "sid_tt"]
    private static let preferredCookies = ["sid_guard", "ttwid", "odin_tt", "passport_csrf_token", "s_v_web_id"]

    @Published private(set) var isLoggedIn = false
    @Published var statusText = "未登录"
    @Published var prompt = ""
    @Published var lastAnswer = ""
    @Published var lastError = ""
    @Published var isBusy = false

    private var cookieHeader: String { Keychain.get(Key.cookie) ?? "" }
    private var userAgent: String {
        UserDefaults.standard.string(forKey: Key.userAgent)
            ?? "Mozilla/5.0 (iPad; CPU OS 26_7 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Mobile/15E148 Safari/604.1"
    }

    private init() {
        isLoggedIn = !cookieHeader.isEmpty
        statusText = isLoggedIn ? "已保存登录态" : "未登录"
    }

    func refreshState() async {
        guard !cookieHeader.isEmpty else {
            isLoggedIn = false
            statusText = "未登录"
            return
        }
        statusText = "正在校验登录态…"
        let ok = await verifySession(cookieHeader)
        isLoggedIn = ok
        statusText = ok ? "已登录（豆包会员）" : "登录态已失效，请重新扫码"
        if !ok { Keychain.set("", for: Key.cookie) }
    }

    func logout() {
        Keychain.set("", for: Key.cookie)
        isLoggedIn = false
        statusText = "未登录"
        lastAnswer = ""
        lastError = ""
    }

    /// 由 WKWebView 登录页轮询 Cookie，直到出现完整核心会话并在线校验通过。
    func waitForLogin(in webView: WKWebView) async {
        statusText = "请在页面中扫码或手机号登录豆包…"
        let deadline = Date().addingTimeInterval(300)
        while Date() < deadline {
            try? await Task.sleep(for: .seconds(1.5))
            let cookies = await allCookies(webView)
            let pairs = Dictionary(uniqueKeysWithValues: cookies.map { ($0.name, $0.value) })
            if pairs["sessionid"] == nil { continue }
            let missing = Self.coreCookies.filter { pairs[$0] == nil }
            if !missing.isEmpty {
                statusText = "登录中，等待会话就绪（缺 \(missing.joined(separator: ", "))）…"
                continue
            }
            // 辅助 Cookie 最多再等 6 秒
            if Self.preferredCookies.contains(where: { pairs[$0] == nil }) {
                try? await Task.sleep(for: .seconds(2))
            }
            let finalCookies = await allCookies(webView)
            let header = Self.cookieHeader(from: finalCookies)
            guard await verifySession(header) else {
                statusText = "会话校验未通过，请重新扫码"
                continue
            }
            Keychain.set(header, for: Key.cookie)
            let ua = await withCheckedContinuation { (continuation: CheckedContinuation<String, Never>) in
                webView.evaluateJavaScript("navigator.userAgent") { result, _ in
                    continuation.resume(returning: result as? String ?? "")
                }
            }
            if !ua.isEmpty { UserDefaults.standard.set(ua, forKey: Key.userAgent) }
            isLoggedIn = true
            statusText = "已登录（豆包会员）"
            return
        }
        statusText = "等待登录超时，请重试"
    }

    /// 纯文本对话测试，验证会员额度与接口连通性。
    func sendText() async {
        let text = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        guard isLoggedIn && !cookieHeader.isEmpty else {
            lastError = "请先扫码登录豆包会员。"
            return
        }
        isBusy = true
        lastError = ""
        lastAnswer = ""
        defer { isBusy = false }
        do {
            lastAnswer = try await chat(text)
        } catch {
            let msg = error.localizedDescription
            lastError = msg.contains("710022004")
                ? "触发豆包风控（710022004，人机验证）。这是非官方接口的已知限制，请稍后重试或在豆包 App 内完成验证。"
                : "请求失败：\(msg)"
        }
    }

    private func allCookies(_ webView: WKWebView) async -> [HTTPCookie] {
        await withCheckedContinuation { continuation in
            webView.configuration.websiteDataStore.httpCookieStore.getAllCookies { continuation.resume(returning: $0) }
        }
    }

    private static func cookieHeader(from cookies: [HTTPCookie]) -> String {
        cookies
            .filter { nameMatches($0.domain) }
            .map { "\($0.name)=\($0.value)" }
            .sorted()
            .joined(separator: "; ")
    }

    private static func nameMatches(_ domain: String) -> Bool {
        let lower = domain.lowercased()
        return lower == "doubao.com" || lower.hasSuffix(".doubao.com")
            || lower == "bytedance.com" || lower.hasSuffix(".bytedance.com")
            || lower == "zijieapi.com" || lower.hasSuffix(".zijieapi.com")
    }

    private func verifySession(_ header: String) async -> Bool {
        guard let url = URL(string: Self.verifyURL) else { return false }
        var request = URLRequest(url: url)
        request.setValue(header, forHTTPHeaderField: "Cookie")
        request.setValue(Self.loginURL, forHTTPHeaderField: "Referer")
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json, text/plain, */*", forHTTPHeaderField: "accept")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let info = object["data"] as? [String: Any],
              let name = info["name"] as? String, !name.isEmpty else { return false }
        return true
    }

    private func chat(_ promptText: String) async throws -> String {
        let localMessageID = UUID().uuidString
        let queryItems: [String: String] = [
            "aid": "582478", "real_aid": "582478", "version_code": "20800",
            "pc_version": "2.31.4", "device_id": "2697515174213273",
            "tea_uuid": "2697515174213273", "web_id": "7677868049198630415",
            "fp": "verify_2697515174213273", "chromium_version": "147.0.7727.149",
            "runtime_version": "3.39.0", "channel": "win", "language": "zh",
            "region": "CN", "sys_region": "CN", "tz_name": "Asia/Shanghai",
            "pkg_type": "release_version", "client_platform": "pc_client",
            "device_platform": "web", "doubao_device_platform": "desktop",
            "web_platform": "desktop", "samantha_web": "1", "use-olympus-account": "1",
            "web_tab_id": UUID().uuidString,
        ]
        guard var components = URLComponents(string: Self.chatEndpoint) else {
            throw NSError(domain: "DoubaoMember", code: 1, userInfo: [NSLocalizedDescriptionKey: "接口地址无效"])
        }
        components.queryItems = queryItems.map { URLQueryItem(name: $0.key, value: $0.value) }
        guard let url = components.url else {
            throw NSError(domain: "DoubaoMember", code: 1, userInfo: [NSLocalizedDescriptionKey: "接口地址无效"])
        }
        let nowMs = Int(Date().timeIntervalSince1970 * 1000)
        let nowSec = Int(Date().timeIntervalSince1970)
        let body: [String: Any] = [
            "messages": [[
                "local_message_id": localMessageID,
                "message_status": 0,
                "content_block": [[
                    "block_type": 10000,
                    "block_id": UUID().uuidString,
                    "parent_id": "",
                    "meta_info": [],
                    "append_fields": [],
                    "content": [
                        "text_block": [
                            "text": promptText, "icon_url": "", "icon_url_dark": "", "summary": "",
                        ],
                        "pc_event_block": "",
                    ],
                ]],
            ]],
            "option": [
                "send_message_scene": "", "create_time_ms": nowMs, "collect_id": "",
                "is_audio": false, "answer_with_suggest": false, "agent_mode": 0,
                "tts_switch": false, "need_deep_think": 0, "click_clear_context": false,
                "from_suggest": false, "is_regen": false, "is_replace": false,
                "is_from_click_option": false, "is_from_click_softlink": false,
                "disable_sse_cache": false, "select_text_action": "", "is_select_text": false,
                "resend_for_regen": false, "scene_type": 0, "unique_key": UUID().uuidString,
                "start_seq": 0, "need_create_conversation": true,
                "conversation_init_option": ["need_ack_conversation": true],
                "conversation_init_ext": ["model_item_key": "auto", "reasoning_effort": "3", "mode_id": "1"],
                "regen_query_id": [], "edit_query_id": [], "regen_instruction": "",
                "no_replace_for_regen": false, "message_from": 0,
                "shared_app_name": "", "shared_app_id": "",
                "sse_recv_event_options": ["support_chunk_delta": true],
                "support_lazy_fetch_stream": true, "is_ai_playground": false,
                "is_old_user": true,
                "general_task_param": ["server_do_compare": true],
                "recovery_option": [
                    "is_recovery": false, "req_create_time_sec": nowSec, "append_sse_event_scene": 0,
                ],
                "message_storage_type": 0, "related_deleted_message_ids": [:],
                "connector_info_list": [],
                "model_config": ["model_item_key": "auto", "model_extra_params": [:], "reasoning_effort": 3],
                "aggregate_params": [
                    "mention_skill_list": "[]", "mention_plugin_list": "[]", "mention_ext": "[{}]",
                    "conversation_mode": "", "mode_id": "1", "model_item_key": "auto",
                    "agent_mode": "0", "reasoning_effort": "3", "provider_id": "",
                ],
            ],
            "client_meta": [
                "local_conversation_id": "local_\(UUID().uuidString)",
                "conversation_id": "", "bot_id": Self.botID,
                "last_section_id": "", "last_message_index": NSNull(),
            ],
            "user_context": [],
            "ext": [
                "agent_mode": "0", "use_deep_think": "0", "sub_conv_firstmet_type": "1",
                "general_task_param": "{\"server_do_compare\":true}",
                "collection_id": "", "is_finish": "1",
                "conversation_init_option": "{\"need_ack_conversation\":true}",
                "commerce_credit_config_enable": "0",
            ],
        ]
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(cookieHeader, forHTTPHeaderField: "Cookie")
        request.setValue(Self.loginURL, forHTTPHeaderField: "Referer")
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("*/*", forHTTPHeaderField: "accept")
        request.setValue("zh-CN,zh;q=0.9", forHTTPHeaderField: "accept-language")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw NSError(domain: "DoubaoMember", code: http.statusCode,
                          userInfo: [NSLocalizedDescriptionKey: "HTTP \(http.statusCode)"])
        }
        let raw = String(data: data, encoding: .utf8) ?? ""
        return Self.parseReply(from: raw)
    }

    /// 解析豆包三行流式帧（id: / event: / data: + 空行），拼出纯文本回答。
    private static func parseReply(from raw: String) -> String {
        let normalized = raw.replacingOccurrences(of: "\r\n", with: "\n")
        var notifyTexts: [String] = []
        var chunkTexts: [String] = []
        for block in normalized.components(separatedBy: "\n\n") {
            var event = ""
            var dataLines: [String] = []
            for line in block.components(separatedBy: "\n") {
                if line.isEmpty || line.hasPrefix(":") { continue }
                let parts = line.split(separator: ":", maxSplits: 1)
                let field = String(parts[0])
                let value: String = parts.count > 1 ? String(String(parts[1]).drop(while: { $0 == " " })) : ""
                if field == "event" { event = value }
                else if field == "data" { dataLines.append(String(value)) }
            }
            guard let payload = dataLines.joined(separator: "\n").data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: payload) as? [String: Any] else { continue }
            if event == "STREAM_ERROR" {
                let code = object["error_code"] as? Int ?? -1
                let message = object["error_msg"] as? String ?? "unknown error"
                return "豆包返回错误 \(code)：\(message)"
            }
            if event == "STREAM_MSG_NOTIFY" {
                var pieces: [String] = []
                var thinkingIDs: Set<String> = []
                collectBlocks(object["content"] ?? object, into: &pieces, thinkingIDs: &thinkingIDs, depth: 0)
                notifyTexts.append(contentsOf: pieces)
            } else if event == "STREAM_CHUNK" || event == "CHUNK_DELTA" {
                var pieces: [String] = []
                var thinkingIDs: Set<String> = []
                collectBlocks(object, into: &pieces, thinkingIDs: &thinkingIDs, depth: 0)
                chunkTexts.append(contentsOf: pieces)
            }
        }
        let notify = notifyTexts.joined()
        let chunks = chunkTexts.joined()
        if notify.isEmpty { return chunks }
        if chunks.isEmpty { return notify }
        return chunks.hasPrefix(notify) ? chunks : notify + chunks
    }

    private static func collectBlocks(_ node: Any, into out: inout [String], thinkingIDs: inout Set<String>, depth: Int) {
        if depth > 12 { return }
        if let array = node as? [Any] {
            for item in array { collectBlocks(item, into: &out, thinkingIDs: &thinkingIDs, depth: depth + 1) }
            return
        }
        guard let dict = node as? [String: Any] else { return }
        let blockType = dict["block_type"] as? Int
        let blockID = dict["block_id"] as? String ?? ""
        let parentID = dict["parent_id"] as? String ?? ""
        let inThinking = blockType == 10040 || (!parentID.isEmpty && thinkingIDs.contains(parentID))
        if blockType == 10040 && !blockID.isEmpty { thinkingIDs.insert(blockID) }
        if !inThinking, let content = dict["content"] as? [String: Any],
           let textBlock = content["text_block"] as? [String: Any],
           let text = textBlock["text"] as? String, !text.isEmpty {
            out.append(text)
        }
        for value in dict.values {
            collectBlocks(value, into: &out, thinkingIDs: &thinkingIDs, depth: depth + 1)
        }
    }
}

private struct DoubaoLoginWebView: UIViewRepresentable {
    let webView: WKWebView
    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ webView: WKWebView, context: Context) {
        if let url = URL(string: "https://www.doubao.com/chat/"), webView.url == nil {
            webView.load(URLRequest(url: url))
        }
    }
}

private struct DoubaoMemberView: View {
    @ObservedObject var session: DoubaoMemberSession
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Form {
            Section {
                Text(session.statusText).font(.footnote).foregroundStyle(.secondary)
                if !session.isLoggedIn {
                    DoubaoLoginWebView(webView: DoubaoLoginWebViewHost.shared.webView())
                        .frame(minHeight: 420)
                        .task { await session.waitForLogin(in: DoubaoLoginWebViewHost.shared.webView()) }
                }
            } header: {
                Text("扫码登录")
            } footer: {
                Text("登录页打开后用豆包 App 扫码或手机号登录；凭据仅保存在本机钥匙串，不上传。")
            }

            if session.isLoggedIn {
                Section("纯文字对话测试") {
                    TextField("输入一句话测试会员额度", text: $session.prompt, axis: .vertical)
                        .lineLimit(1...4)
                    Button("发送") { Task { await session.sendText() } }
                        .disabled(session.isBusy || session.prompt.trimmingCharacters(in: .whitespaces).isEmpty)
                    if session.isBusy { ProgressView() }
                    if !session.lastAnswer.isEmpty {
                        Text(session.lastAnswer).font(.footnote).textSelection(.enabled)
                    }
                    if !session.lastError.isEmpty {
                        Text(session.lastError).font(.footnote).foregroundStyle(.red)
                    }
                    Button("退出登录", role: .destructive) { session.logout() }
                }
            }
        }
        .navigationTitle("豆包会员扫码")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("完成") { dismiss() } }
        }
        .task { await session.refreshState() }
    }
}

/// 让 .task 能拿到实际显示中的 WKWebView 实例以轮询 Cookie。
private final class DoubaoLoginWebViewHost {
    static let shared = DoubaoLoginWebViewHost()
    private var current: WKWebView?
    func webView() -> WKWebView {
        if let current { return current }
        let fresh = WKWebView(frame: .zero)
        current = fresh
        return fresh
    }
    func reset() { current = nil }
}
