import SwiftUI

struct ChatHistoryView: View {
    @Environment(GuiWeiAPI.self) private var api
    @Environment(\.dismiss) private var dismiss
    let current: String
    let onOpen: (ChatSession) -> Void
    let onDelete: (ChatSession) -> Void
    @State private var entries: [ChatSession] = []
    @State private var selection: ChatSession?
    @State private var loading = true

    var body: some View {
        NavigationStack {
            List {
                if entries.isEmpty && !loading { ContentUnavailableView("暂无会话记录", systemImage: "clock") }
                ForEach(entries) { entry in
                    Button { onOpen(entry) } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(entry.title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                            Text(api.isAdmin ? "\(entry.messageCount) 条消息 · \(entry.usage.totalTokens.formatted()) tokens" : "\(entry.messageCount) 条消息")
                                .font(.caption).foregroundStyle(.secondary)
                            Text(displayDate(entry.updatedAt)).font(.caption2).foregroundStyle(.secondary)
                            if current == entry.sessionId { StatusPill(title: "当前会话") }
                        }
                    }
                    .swipeActions(allowsFullSwipe: false) {
                        Button("删除", systemImage: "trash", role: .destructive) { selection = entry }
                    }
                    .contextMenu {
                        Button("删除会话", systemImage: "trash", role: .destructive) { selection = entry }
                    }
                }
            }
            .navigationTitle("会话记录")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } } }
            .busyOverlay(loading)
            .refreshable { await load() }
            .task { await load() }
            .confirmationDialog("删除会话", isPresented: Binding(
                get: { selection != nil }, set: { if !$0 { selection = nil } }
            ), titleVisibility: .visible, presenting: selection) { entry in
                Button("删除", role: .destructive) {
                    Task {
                        do {
                            try await api.mutate("ai/sessions/\(entry.sessionId)", method: "DELETE")
                            onDelete(entry)
                            await load()
                        } catch { api.report(error) }
                    }
                }
            } message: { Text("「\($0.title)」及其所有消息将从服务器删除。") }
        }
        .apiNotice()
    }

    private func load() async {
        loading = true
        defer { loading = false }
        do { entries = try await api.get("ai/sessions") } catch { api.report(error) }
    }
}
