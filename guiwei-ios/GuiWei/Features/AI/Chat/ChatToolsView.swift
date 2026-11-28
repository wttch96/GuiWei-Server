import SwiftUI

struct ChatToolsView: View {
    @Environment(GuiWeiAPI.self) private var api
    @Environment(\.dismiss) private var dismiss
    @State private var tools: [ChatTool] = []
    @State private var loading = true

    var body: some View {
        NavigationStack {
            List(tools) { tool in
                DisclosureGroup {
                    Text(tool.description).font(.footnote)
                    JsonBlock(title: "参数", content: tool.parameters.display)
                } label: {
                    Label(tool.name, systemImage: "wrench").font(.subheadline.monospaced())
                }
            }
            .navigationTitle("AI 可调用的工具")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } } }
            .busyOverlay(loading)
            .task {
                defer { loading = false }
                do { tools = try await api.get("ai/tools") } catch { api.report(error) }
            }
        }
        .apiNotice()
    }
}
