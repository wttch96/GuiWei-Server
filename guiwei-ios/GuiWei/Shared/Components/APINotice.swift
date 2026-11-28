import SwiftUI

private struct APINotice: ViewModifier {
    @Environment(GuiWeiAPI.self) private var api

    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            if let message = api.alert {
                HStack(alignment: .top) {
                    Image(systemName: "info.circle")
                    Text(message).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                    Button { api.alert = nil } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("关闭提示")
                }
                .font(.footnote)
                .padding(14)
                .background(.regularMaterial, in: .rect(cornerRadius: 12))
                .shadow(color: .black.opacity(0.16), radius: 10, y: 4)
                .padding()
                .task(id: message) {
                    guard !message.contains("问题编号：") else { return }
                    try? await Task.sleep(for: .seconds(8))
                    if !Task.isCancelled, api.alert == message { api.alert = nil }
                }
            }
        }
    }
}

extension View {
    func apiNotice() -> some View { modifier(APINotice()) }
}
