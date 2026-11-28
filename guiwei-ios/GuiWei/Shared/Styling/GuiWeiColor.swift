import SwiftUI

extension Color {
    init(guiWeiHex value: String) {
        let text = value.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        guard text.count == 6, let rgb = Int(text, radix: 16) else {
            self = GuiWeiPalette.jade.accent
            return
        }
        self.init(red: Double((rgb >> 16) & 255) / 255, green: Double((rgb >> 8) & 255) / 255, blue: Double(rgb & 255) / 255)
    }
}
