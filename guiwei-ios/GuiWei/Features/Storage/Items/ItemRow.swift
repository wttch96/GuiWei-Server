import SwiftUI

struct ItemRow: View {
    @Environment(\.guiWeiPalette) private var palette
    let item: Item

    var body: some View {
        HStack(spacing: 12) {
            PhotoTile(photo: item.primaryPhoto).frame(width: 46, height: 46).clipShape(.rect(cornerRadius: 9))
            VStack(alignment: .leading, spacing: 4) {
                Text(item.name).font(.subheadline.weight(.semibold))
                if !item.locationPath.isEmpty {
                    Label(item.locationPath, systemImage: "location").font(.caption).foregroundStyle(.secondary)
                }
                if let category = item.category {
                    Text(category.name).font(.caption).foregroundStyle(Color(guiWeiHex: category.color))
                }
                if item.isExpired { Text("已过期").font(.caption.weight(.semibold)).foregroundStyle(.red) }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                StatusPill(title: item.statusLabel, color: item.status == "lent" ? .orange : palette.accent)
                Text("\(item.quantity) \(item.unit)").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
