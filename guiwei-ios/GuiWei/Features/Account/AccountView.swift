import SwiftUI

struct AccountView: View {
    @Environment(GuiWeiAPI.self) private var api
    @State private var showPassword = false
    @State private var showBalance = false
    @State private var confirmSignOut = false
    @State private var faceIDBusy = false

    var body: some View {
        List {
            Section {
                Label(api.username, systemImage: "person.crop.circle")
                    .font(.headline)
            }
            AppearanceSettings()
            Section("账号安全") {
                Button("修改密码", systemImage: "lock") { showPassword = true }
                if !api.canUnlockWithFaceID {
                    Button("启用面容 ID", systemImage: "faceid") { changeFaceID(enable: true) }
                        .disabled(faceIDBusy)
                }
                if api.faceIDEnabled {
                    Button("锁定归位", systemImage: "lock.fill") { api.lock() }
                    Button("关闭面容 ID", systemImage: "faceid") { changeFaceID(enable: false) }
                        .disabled(faceIDBusy)
                }
            }

            if api.isAdmin {
                Section("库存管理") {
                    NavigationLink(value: Route.categories) {
                        Label("物品分类", systemImage: "square.grid.2x2")
                    }
                    NavigationLink(value: Route.tags) {
                        Label("标签", systemImage: "tag")
                    }
                }
                Section("服务") {
                    Button("DeepSeek 余额", systemImage: "creditcard") { showBalance = true }
                    NavigationLink(value: Route.prompts) {
                        Label("AI 提示词", systemImage: "slider.horizontal.3")
                    }
                    NavigationLink(value: Route.logs) {
                        Label("操作日志", systemImage: "list.bullet.rectangle")
                    }
                }
            }
            Section {
                Button("退出登录", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                    confirmSignOut = true
                }
            }
        }
        .navigationTitle("账户与设置")
        .sheet(isPresented: $showPassword) { PasswordView() }
        .sheet(isPresented: $showBalance) { BalanceView() }
        .confirmationDialog("退出登录？", isPresented: $confirmSignOut, titleVisibility: .visible) {
            Button("退出登录", role: .destructive) { api.signOut() }
        } message: {
            Text("下次打开归位时需用账号密码登录。")
        }
    }

    private func changeFaceID(enable: Bool) {
        guard !faceIDBusy else { return }
        faceIDBusy = true
        Task {
            defer { faceIDBusy = false }
            do {
                if enable {
                    try await api.enableFaceID()
                    api.alert = "面容 ID 已启用。退出到后台或选择「锁定归位」后，可用面容 ID 登录。"
                } else {
                    try api.disableFaceID()
                }
            } catch {
                api.report(error)
            }
        }
    }
}
