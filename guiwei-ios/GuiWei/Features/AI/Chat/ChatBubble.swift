import SwiftUI

struct ChatBubble: View {
    @Environment(\.guiWeiPalette) private var palette
    @Environment(GuiWeiAPI.self) private var api
    let turn: ChatTurn

    var body: some View {
        if turn.role == "user" {
            VStack(alignment: .trailing, spacing: 5) {
                Text(turn.content)
                    .textSelection(.enabled)
                    .padding(12)
                    .background(palette.accent.opacity(0.15), in: .rect(cornerRadius: 12))
                progress
            }
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.leading, 38)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Label("归位助手", systemImage: "sparkles")
                    .font(.caption.weight(.semibold)).foregroundStyle(palette.accent)
                if !turn.content.isEmpty {
                    NativeMarkdown(text: turn.content).textSelection(.enabled)
                }
                progress
                ForEach(turn.cards) { item in
                    NavigationLink(value: Route.item(item.id)) { card(item) }
                        .buttonStyle(.plain)
                }
                if !turn.trace.isEmpty {
                    DisclosureGroup("工具调用 · \(turn.trace.count) 次") {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(Array(turn.trace.enumerated()), id: \.offset) { _, entry in
                                DisclosureGroup {
                                    if let args = entry.args { JsonBlock(title: "参数", content: args.display) }
                                    if let result = entry.result { JsonBlock(title: "结果", content: result.display) }
                                } label: {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(entry.tool).font(.caption.monospaced())
                                        if let usage = entry.usage {
                                            Text("第 \(entry.step ?? 1) 轮 · \(usage.totalTokens.formatted()) tokens")
                                                .font(.caption2).foregroundStyle(.secondary)
                                        }
                                    }
                                }
                            }
                        }.padding(.top, 6)
                    }.font(.footnote)
                }
                if api.isAdmin, let usage = turn.usage {
                    Text("\(usage.totalTokens.formatted()) tokens · 输入 \(usage.inputTokens.formatted()) / 输出 \(usage.outputTokens.formatted())")
                        .font(.caption2).foregroundStyle(.secondary)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 13))
            .padding(.trailing, 18)
        }
    }

    @ViewBuilder private var progress: some View {
        if let stage = turn.stage {
            Text(stage)
                .font(.caption)
                .foregroundStyle(turn.error == nil ? Color.secondary : Color.orange)
        }
        if let error = turn.error {
            Text(error)
                .font(.caption)
                .foregroundStyle(.orange)
        }
    }

    private func card(_ item: ChatCard) -> some View {
        HStack(spacing: 10) {
            PhotoTile(photo: item.primaryPhoto).frame(width: 46, height: 46).clipShape(.rect(cornerRadius: 7))
            VStack(alignment: .leading, spacing: 4) {
                Text(item.name).font(.subheadline.weight(.semibold))
                if !item.locationPath.isEmpty { Label(item.locationPath, systemImage: "location").font(.caption) }
                if !item.description.isEmpty { Text(item.description).font(.caption).lineLimit(2) }
                let attributes = ([item.category].compactMap { $0 } + item.tags).joined(separator: " · ")
                if !attributes.isEmpty { Text(attributes).font(.caption2) }
                let status = Item.statuses.first { $0.0 == item.status }?.1 ?? item.status
                Text("\(item.quantity) \(item.unit) · \(status)").font(.caption2)
            }
            .foregroundStyle(.primary)
            Spacer()
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
        }
        .padding(9)
        .background(palette.accent.opacity(0.08), in: .rect(cornerRadius: 9))
    }
}
