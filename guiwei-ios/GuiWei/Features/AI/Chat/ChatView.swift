import AVFoundation
import SwiftUI

struct ChatView: View {
    @Environment(\.guiWeiPalette) private var palette
    @Environment(GuiWeiAPI.self) private var api
    @Environment(\.scenePhase) private var scenePhase
    @State private var status: AIStatus?
    @State private var turns: [ChatTurn] = []
    @State private var input = ""
    @State private var session = ""
    @State private var usage: TokenUsage?
    @State private var showHistory = false
    @State private var showTools = false
    @State private var confirmRestart = false
    @State private var sending = false
    @State private var loading = true
    @State private var voice = ChatVoiceInput()
    @FocusState private var composing: Bool

    private let suggestions = [
        "看看我家现在有哪些房间和容器",
        "把电视遥控器放到客厅 / 电视柜 / 第一层抽屉",
        "帮我盘点一下书房里都有什么",
        "有哪些借出的物品还没归还？",
        "给所有药品打上「常用」标签"
    ]

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    if status?.chatConfigured == false {
                        Label(api.isAdmin ? "请在服务端配置 DeepSeek 后使用对话。" : "助手暂时不可用，请稍后再试。", systemImage: "exclamationmark.circle")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(.orange.opacity(0.10), in: .rect(cornerRadius: 10))
                    }
                    if api.isAdmin, let usage, !turns.isEmpty {
                        Label("本会话 \(usage.totalTokens.formatted()) tokens · 输入 \(usage.inputTokens.formatted()) / 输出 \(usage.outputTokens.formatted())",
                              systemImage: "chart.bar.xaxis")
                            .font(.caption).foregroundStyle(.secondary)
                            .accessibilityLabel("会话用量")
                    }
                    if turns.isEmpty && !loading {
                        VStack(alignment: .leading, spacing: 12) {
                            TintIcon(name: "sparkles")
                            Text("想找什么，或想收纳什么？").font(.title3.bold())
                            ForEach(suggestions, id: \.self) { prompt in
                                Button {
                                    send(prompt)
                                } label: {
                                    HStack {
                                        Text(prompt).multilineTextAlignment(.leading)
                                        Spacer()
                                        Image(systemName: "arrow.up.right").font(.caption)
                                    }.padding(11)
                                }
                                .buttonStyle(.plain)
                                .background(palette.accent.opacity(0.10), in: .rect(cornerRadius: 10))
                                .disabled(status?.chatConfigured == false || voice.phase != .idle)
                            }
                        }
                    }
                    ForEach(turns) { turn in ChatBubble(turn: turn).id(turn.id) }
                    Color.clear.frame(height: 1).id("bottom")
                }
                .padding()
                .frame(maxWidth: 820)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: turns.count) { _, _ in
                withAnimation { scroll.scrollTo("bottom", anchor: .bottom) }
            }
            .onChange(of: turns.last?.content) { _, _ in
                if sending { scroll.scrollTo("bottom", anchor: .bottom) }
            }
            .onChange(of: turns.last?.stage) { _, _ in
                scroll.scrollTo("bottom", anchor: .bottom)
            }
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .safeAreaInset(edge: .bottom) { composer }
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button("会话记录", systemImage: "clock") { showHistory = true }
                    .disabled(sending || voice.phase != .idle)
                Menu("会话操作", systemImage: "ellipsis.circle") {
                    Button("新建会话", systemImage: "plus.bubble") {
                        if input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            restart()
                        } else {
                            confirmRestart = true
                        }
                    }.disabled(sending || voice.phase != .idle)
                    if api.isAdmin {
                        Button("可调用工具", systemImage: "wrench.and.screwdriver") { showTools = true }
                    }
                }
            }
        }
        .onDisappear { voice.cancel() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { voice.cancel() }
        }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { notification in
            guard voice.phase == .recording,
                  notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.began.rawValue
            else { return }
            voice.cancel()
            api.alert = "录音已中断，请重新录制"
        }
        .busyOverlay(loading)
        .task(id: api.accountID) {
            async let settings: AIStatus? = try? api.get("ai/status")
            if turns.isEmpty && !sending && voice.phase == .idle {
                session = restoreSession()
                if !session.isEmpty { await load(session) }
            }
            status = await settings
            loading = false
        }
        .sheet(isPresented: $showHistory) {
            ChatHistoryView(current: session) { row in
                showHistory = false
                Task { await load(row.sessionId) }
            } onDelete: { row in
                if row.sessionId == session { restart() }
            }
        }
        .sheet(isPresented: $showTools) { ChatToolsView() }
        .confirmationDialog("新建会话", isPresented: $confirmRestart, titleVisibility: .visible) {
            Button("开始新会话", action: restart)
        } message: { Text("输入框里还没发送的文字将被清空。") }
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 6) {
            if voice.phase == .recording {
                HStack {
                    Label("录音中，再点一下发送", systemImage: "waveform").foregroundStyle(.red)
                    Spacer()
                    Button("取消录音", action: voice.cancel)
                }
                .font(.footnote)
            }
            HStack(alignment: .bottom, spacing: 8) {
                Button(action: toggleRecording) {
                    Image(systemName: voice.phase == .recording ? "stop.circle.fill" : "mic.circle")
                        .font(.system(size: 29))
                        .frame(minWidth: 44, minHeight: 44)
                }
                .buttonStyle(.plain)
                .foregroundStyle(voice.phase == .recording ? Color.red : palette.accent)
                .accessibilityLabel(voice.phase == .recording ? "结束录音并发送" : "语音输入")
                .disabled(sending || loading || voice.phase == .requesting || status?.chatConfigured == false)
                TextField("试试「找一下电视遥控器」", text: $input, axis: .vertical)
                    .lineLimit(1...5)
                    .padding(10)
                    .background(.thinMaterial, in: .rect(cornerRadius: 12))
                    .focused($composing)
                    .accessibilityLabel("消息")
                Button { send(input) } label: {
                    Image(systemName: "arrow.up.circle.fill").font(.system(size: 32))
                        .frame(minWidth: 44, minHeight: 44)
                }
                .buttonStyle(.plain)
                .foregroundStyle(palette.accent)
                .accessibilityLabel("发送")
                .disabled(sending || loading || voice.phase != .idle || status?.chatConfigured == false || input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.bar)
    }

    private func toggleRecording() {
        if voice.phase == .recording {
            voice.finish(using: api, submit: sendVoice)
        } else if let status, status.speech?.installed != true {
            api.alert = "后端尚未启用语音转写，请安装 requirements-voice.txt，然后重新打开助手"
        } else {
            composing = false
            voice.start(using: api, maxSeconds: status?.speech?.maxSeconds ?? 60, submit: sendVoice)
        }
    }

    private func sendVoice(_ audio: Data) {
        sendTurn("语音消息") { sessionId in
            try await api.multipartRequest(
                "ai/chat/voice/stream", data: audio, filename: "voice.m4a", contentType: "audio/mp4",
                fields: ["session_id": sessionId], timeout: 180
            )
        }
    }

    private var sessionKey: String? {
        api.accountID.map { "guiwei.chatSession.\(GuiWeiServer.publicHTTPS.address).\($0)" }
    }

    private func restoreSession() -> String {
        guard let sessionKey, let id = api.accountID else { return "" }
        let defaults = UserDefaults.standard
        let legacy = "guiwei.chatSession.\(GuiWeiServer.local.address).\(id)"
        let current = defaults.string(forKey: sessionKey) ?? defaults.string(forKey: legacy) ?? ""
        if !current.isEmpty { defaults.set(current, forKey: sessionKey) }
        defaults.removeObject(forKey: legacy)
        return current
    }

    private func rememberSession(_ id: String) {
        session = id
        if let sessionKey { UserDefaults.standard.set(id, forKey: sessionKey) }
    }

    private func load(_ requested: String) async {
        loading = true
        defer { loading = false }
        do {
            let history: [ChatMessage] = try await api.get("ai/sessions/\(requested)/messages")
            guard !Task.isCancelled else { return }
            rememberSession(requested)
            turns = history.map { ChatTurn($0) }
            let values = history.filter { $0.role == "assistant" }.compactMap(\.usage)
            usage = TokenUsage(inputTokens: values.reduce(0) { $0 + $1.inputTokens },
                               outputTokens: values.reduce(0) { $0 + $1.outputTokens },
                               totalTokens: values.reduce(0) { $0 + $1.totalTokens },
                               llmCalls: values.reduce(0) { $0 + ($1.llmCalls ?? 0) })
        } catch { api.report(error) }
    }

    private func restart() {
        session = ""
        if let sessionKey { UserDefaults.standard.removeObject(forKey: sessionKey) }
        turns = []
        input = ""
        usage = nil
    }

    private func send(_ text: String) {
        let message = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sending, !loading, voice.phase == .idle, !message.isEmpty, status?.chatConfigured != false else { return }
        guard message.count <= 4000 else { api.alert = "每条消息最多 4000 字"; return }
        input = ""
        sendTurn(message) { sessionId in
            let body = try JSONSerialization.data(withJSONObject: ["message": message, "session_id": sessionId])
            return try await api.request("ai/chat/stream", method: "POST", body: body, timeout: 180)
        }
    }

    private func sendTurn(_ content: String, makeRequest: @escaping (String) async throws -> URLRequest) {
        guard !sending, !loading else { return }
        if session.isEmpty { rememberSession(UUID().uuidString.lowercased()) }
        let sessionId = session
        let userIndex = turns.count
        var user = ChatTurn(role: "user", content: content)
        user.stage = "发送中"
        turns.append(user)
        sending = true
        composing = false
        Task {
            defer { sending = false }
            var assistantIndex: Int?
            var accepted = false
            var finished = false

            func showAssistant() -> Int {
                if let assistantIndex { return assistantIndex }
                let index = turns.count
                turns.append(ChatTurn(role: "assistant", content: ""))
                assistantIndex = index
                return index
            }

            func showError(_ message: String) {
                if let assistantIndex {
                    turns[assistantIndex].stage = "回复中断"
                    turns[assistantIndex].error = message
                } else {
                    if !accepted { turns[userIndex].stage = "发送失败" }
                    turns[userIndex].error = message
                }
            }

            let interrupted = "连接中断，可稍后在会话记录中查看处理结果。"
            do {
                let request = try await makeRequest(sessionId)
                try await api.stream(request, as: ChatStreamEvent.self) { event in
                    guard !finished else { return }
                    switch event.type {
                    case .sent:
                        accepted = true
                        turns[userIndex].stage = "已发送"
                        if let id = event.sessionId { rememberSession(id) }
                    case .parsing:
                        turns[userIndex].stage = "已发送 · 正在解析"
                    case .parsed:
                        turns[userIndex].stage = "已发送 · 解析成功"
                        turns[userIndex].content = event.text ?? content
                    case .parseFailed:
                        turns[userIndex].stage = "已发送 · 解析失败"
                        showError(event.message ?? "请重新录制语音。")
                        finished = true
                    case .thinking, .working:
                        let index = showAssistant()
                        turns[index].stage = event.type == .working ? "正在查询或处理数据" : "正在回复"
                        if event.type == .working { turns[index].content = "" }
                    case .delta:
                        let index = showAssistant()
                        turns[index].content += event.text ?? ""
                    case .done:
                        guard let reply = event.chat else { return }
                        let index = showAssistant()
                        turns[index].content = reply.reply
                        turns[index].trace = reply.toolCalls
                        turns[index].cards = reply.cards
                        turns[index].usage = reply.usage
                        turns[index].stage = nil
                        rememberSession(reply.sessionId)
                        usage = reply.sessionUsage
                        finished = true
                    case .error:
                        showError(event.message ?? "助手暂时没能完成。")
                        finished = true
                    }
                }
                if !finished { showError(interrupted) }
            } catch is CancellationError {
                return
            } catch {
                showError(accepted ? interrupted : error.localizedDescription)
            }
        }
    }
}
