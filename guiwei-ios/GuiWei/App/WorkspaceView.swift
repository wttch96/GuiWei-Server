import SwiftUI

struct WorkspaceView: View {
    @Environment(GuiWeiAPI.self) private var api
    @State private var selectedTab = WorkspaceTab.home
    @State private var homePath: [Route] = []
    @State private var storagePath: [Route] = []
    @State private var capturePath: [Route] = []
    @State private var assistantPath: [Route] = []
    @State private var accountPath: [Route] = []

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab("首页", systemImage: "house", value: .home) {
                WorkspaceStack(path: $homePath) {
                    DashboardView()
                }
            }
            Tab("收纳", systemImage: "shippingbox", value: .storage) {
                WorkspaceStack(path: $storagePath) {
                    ItemsView(showRoomBrowser: true)
                        .navigationTitle("收纳")
                }
            }
            Tab("助手", systemImage: "sparkles", value: .assistant) {
                WorkspaceStack(path: $assistantPath) {
                    ChatView()
                        .navigationTitle("AI 收纳助手")
                        .navigationBarTitleDisplayMode(.inline)
                }
            }
            Tab("拍照", systemImage: "camera", value: .capture) {
                WorkspaceStack(path: $capturePath) {
                    RecognitionView()
                        .navigationTitle("拍照识物")
                        .toolbar {
                            if api.isAdmin {
                                ToolbarItem(placement: .topBarTrailing) {
                                    NavigationLink(value: Route.photos) {
                                        Label("图片库", systemImage: "photo.on.rectangle")
                                    }
                                }
                            }
                        }
                }
            }
            Tab("我的", systemImage: "person.crop.circle", value: .account) {
                WorkspaceStack(path: $accountPath) {
                    AccountView()
                }
            }
        }
    }
}
