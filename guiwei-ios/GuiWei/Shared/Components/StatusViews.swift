import SwiftUI

struct StatusPill: View {
    let title: String
    @Environment(\.guiWeiPalette) private var palette
    var color: Color? = nil

    var body: some View {
        let color = self.color ?? palette.accent
        Text(title)
            .font(.caption.weight(.medium))
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(color.opacity(0.12), in: Capsule())
    }
}

struct TintIcon: View {
    let name: String
    @Environment(\.guiWeiPalette) private var palette
    var color: Color? = nil

    var body: some View {
        let color = self.color ?? palette.accent
        Image(systemName: name)
            .font(.system(size: 17, weight: .medium))
            .foregroundStyle(color)
            .frame(width: 38, height: 38)
            .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
    }
}
