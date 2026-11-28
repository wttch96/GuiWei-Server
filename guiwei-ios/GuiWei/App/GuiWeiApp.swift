import SwiftUI

@main
struct GuiWeiApp: App {
    @State private var api = GuiWeiAPI()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            Group {
                if api.token.isEmpty {
                    LoginView()
                } else {
                    WorkspaceView()
                        .task { await api.refreshAccount() }
                }
            }
            .apiNotice()
            .environment(api)
            .tint(.guiWei)
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .background { api.lock() }
            }
        }
    }
}
