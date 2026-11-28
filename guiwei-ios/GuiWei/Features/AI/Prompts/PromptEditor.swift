import SwiftUI

struct PromptEditor: View {
    @Environment(GuiWeiAPI.self) private var api
    @Environment(\.dismiss) private var dismiss
    let prompt: Prompt
    let onUpdate: (Prompt) -> Void
    @State private var content: String
    @State private var busy = false
    @State private var reset = false

    init(prompt: Prompt, onUpdate: @escaping (Prompt) -> Void) {
        self.prompt = prompt
        self.onUpdate = onUpdate
        _content = State(initialValue: prompt.content)
    }

    var body: some View {
        EditorSheet(title: prompt.title, busy: busy, disabled: content == prompt.content ||
                    content.trimmingCharacters(in: .whitespacesAndNewlines).count < 20 || content.count > prompt.maxLength,
                    save: { submit(reset: false) }) {
            Form {
                Section {
                    TextEditor(text: $content)
                        .font(.body.monospaced())
                        .frame(minHeight: 380)
                        .autocorrectionDisabled()
                        .accessibilityLabel("提示词")
                } header: {
                    Text(prompt.hint)
                } footer: {
                    Text("\(content.count) / \(prompt.maxLength) 字符 · 更新于 \(displayDate(prompt.updatedAt))")
                }
                Section {
                    NavigationLink("查看默认提示词") {
                        ScrollView { Text(prompt.defaultContent).font(.body.monospaced()).textSelection(.enabled).padding() }
                            .navigationTitle("默认提示词").navigationBarTitleDisplayMode(.inline)
                    }
                    Button("恢复默认", systemImage: "arrow.counterclockwise", role: .destructive) { reset = true }
                        .disabled(!prompt.isCustom || busy)
                }
            }
            .confirmationDialog("恢复默认提示词", isPresented: $reset, titleVisibility: .visible) {
                Button("恢复默认", role: .destructive) { submit(reset: true) }
            } message: { Text("已保存的自定义提示词将被替换。") }
        }
    }

    private func submit(reset: Bool) {
        busy = true
        Task {
            defer { busy = false }
            do {
                let path = "ai/prompts/\(prompt.key)"
                let updated: Prompt
                if reset { updated = try await api.send("\(path)/reset") }
                else { updated = try await api.send(path, method: "PUT", body: ["content": content]) }
                onUpdate(updated)
                dismiss()
            } catch { api.report(error) }
        }
    }
}
