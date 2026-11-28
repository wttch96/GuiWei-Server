import SwiftUI

struct PromptListView: View {
    @Environment(GuiWeiAPI.self) private var api
    @State private var prompts: [Prompt] = []
    @State private var loading = true
    @State private var editor: Prompt?

    var body: some View {
        List {
            ForEach(prompts) { prompt in
                Button { editor = prompt } label: {
                    HStack(alignment: .top, spacing: 12) {
                        TintIcon(name: prompt.key == "chat" ? "bubble.left" : "camera")
                        VStack(alignment: .leading, spacing: 5) {
                            Text(prompt.title).font(.subheadline.weight(.semibold))
                            Text(prompt.description).font(.caption).foregroundStyle(.secondary)
                            StatusPill(title: prompt.isCustom ? "已自定义" : "默认")
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                    }
                    .foregroundStyle(.primary)
                }
            }
        }
        .busyOverlay(loading)
        .task { await load() }
        .refreshable { await load() }
        .sheet(item: $editor) { prompt in
            PromptEditor(prompt: prompt) { updated in
                if let index = prompts.firstIndex(where: { $0.key == updated.key }) { prompts[index] = updated }
            }
        }
    }

    private func load() async {
        loading = true
        defer { loading = false }
        do { prompts = try await api.get("ai/prompts") } catch { api.report(error) }
    }
}
