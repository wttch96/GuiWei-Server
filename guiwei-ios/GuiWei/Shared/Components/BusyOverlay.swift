import SwiftUI

struct BusyOverlay: ViewModifier {
    let busy: Bool

    func body(content: Content) -> some View {
        content.overlay {
            if busy {
                ProgressView().padding(16).background(.regularMaterial, in: .rect(cornerRadius: 12))
            }
        }
    }
}

extension View {
    func busyOverlay(_ busy: Bool) -> some View { modifier(BusyOverlay(busy: busy)) }
}
