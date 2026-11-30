import AppIntents
import SwiftUI

@main
struct GuiWeiApp: App {
    @AppStorage("guiwei.appearance") private var appearance = GuiWeiAppearance.system
    @AppStorage("guiwei.palette") private var palette = GuiWeiPalette.jade
    @State private var api = GuiWeiAPI.shared
    @Environment(\.scenePhase) private var scenePhase

    init() {
        GuiWeiShortcuts.updateAppShortcutParameters()
    }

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
            .environment(\.guiWeiPalette, palette)
            .tint(palette.accent)
            .preferredColorScheme(appearance.scheme)
            .task(id: scenePhase) {
                if scenePhase == .active { await api.monitorConnection() }
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .background { api.lock() }
            }
        }
    }
}
