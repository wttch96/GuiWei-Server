import SwiftUI

extension Color {
    static let guiWei = Color(red: 47 / 255, green: 125 / 255, blue: 109 / 255)

    init(guiWeiHex value: String) {
        let text = value.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        guard text.count == 6, let rgb = Int(text, radix: 16) else {
            self = .guiWei
            return
        }
        self.init(red: Double((rgb >> 16) & 255) / 255, green: Double((rgb >> 8) & 255) / 255, blue: Double(rgb & 255) / 255)
    }
}
