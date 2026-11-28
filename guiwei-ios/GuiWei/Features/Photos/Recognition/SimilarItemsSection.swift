import SwiftUI

struct SimilarItemsSection: View {
    @Environment(\.guiWeiPalette) private var palette
    let similar: [SimilarItem]
    let similarChecked: Bool
    @Binding var selectedMatch: SimilarItem?
    let reload: () -> Void

    var body: some View {
        Section("相似物品") {
            if similar.isEmpty && similarChecked { Text("暂无相似物品").foregroundStyle(.secondary) }
            ForEach(similar) { item in
                HStack(alignment: .center, spacing: 10) {
                    PhotoTile(photo: item.primaryPhoto).frame(width: 42, height: 42).clipShape(.rect(cornerRadius: 7))
                    NavigationLink(value: Route.item(item.id)) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.name)
                            Text(item.locationPath).font(.caption).foregroundStyle(.secondary)
                            if let score = item.similarity {
                                Text("相似度 \(score.formatted(.percent.precision(.fractionLength(0))))")
                                    .font(.caption).foregroundStyle(palette.accent)
                            }
                            if let reasons = item.matchReasons, !reasons.isEmpty {
                                Text(reasons.joined(separator: " · ")).font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                    }
                    Button(selectedMatch?.id == item.id ? "已选中" : "就是这个") {
                        selectedMatch = selectedMatch?.id == item.id ? nil : item
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }
            }
            Button("重新匹配", systemImage: "arrow.clockwise") { reload() }
        }
    }
}
