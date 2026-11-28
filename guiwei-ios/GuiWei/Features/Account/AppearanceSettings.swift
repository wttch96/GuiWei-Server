import SwiftUI

struct AppearanceSettings: View {
    @AppStorage("guiwei.appearance") private var appearance = GuiWeiAppearance.system
    @AppStorage("guiwei.palette") private var palette = GuiWeiPalette.jade

    var body: some View {
        Section("外观") {
            Picker("明暗模式", selection: $appearance) {
                ForEach(GuiWeiAppearance.allCases) { option in
                    Text(option.title).tag(option)
                }
            }
            Picker("主题配色", selection: $palette) {
                ForEach(GuiWeiPalette.allCases) { option in
                    Label {
                        Text(option.title)
                    } icon: {
                        Image(systemName: "circle.fill").foregroundStyle(option.accent)
                    }
                    .tag(option)
                }
            }
            HStack(spacing: 10) {
                TintIcon(name: "archivebox")
                Text("主题预览")
                Spacer()
                StatusPill(title: "当前配色")
            }
            .accessibilityElement(children: .combine)
        }
    }
}
