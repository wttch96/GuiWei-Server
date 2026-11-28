import SwiftUI

struct EditorSheet<Content: View>: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    var confirmation = "保存"
    var busy = false
    var disabled = false
    let save: () -> Void
    @ViewBuilder let content: () -> Content

    var body: some View {
        NavigationStack {
            content()
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() }.disabled(busy) }
                    ToolbarItem(placement: .confirmationAction) {
                        if busy { ProgressView() } else { Button(confirmation, action: save).disabled(disabled) }
                    }
                }
        }
        .apiNotice()
        .interactiveDismissDisabled(busy)
    }
}
