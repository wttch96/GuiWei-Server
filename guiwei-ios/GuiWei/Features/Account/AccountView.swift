import AppIntents
import SwiftUI

struct AccountView: View {
    @Environment(GuiWeiAPI.self) private var api
    @State private var editNickname = false
    @State private var nicknameDraft = ""
    @State private var savingNickname = false
    @State private var showPassword = false
    @State private var showBalance = false
    @State private var confirmSignOut = false
    @State private var faceIDBusy = false

    var body: some View {
        List {
            Section("个人资料") {
                LabeledContent("用户名", value: api.username)
                LabeledContent("昵称", value: api.nickname.isEmpty ? "未设置" : api.nickname)
                Button("修改昵称", systemImage: "pencil") {
                    nicknameDraft = api.nickname
                    editNickname = true
                }
                .disabled(savingNickname)
                if !api.householdRole.isEmpty { LabeledContent("家庭身份", value: api.householdRole) }
            }
            AppearanceSettings()
            Section("Siri") {
                Text("嘿 Siri，用归位查找物品")
                ShortcutsLink()
            }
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
                    Text("在 Mac mini 后台管理 AI 提示词和操作日志。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            Section {
                Button("退出登录", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                    confirmSignOut = true
                }
            }
        }
        .navigationTitle("我的")
        .alert("修改昵称", isPresented: $editNickname) {
            TextField("昵称", text: $nicknameDraft)
            Button("保存", action: saveNickname)
            Button("取消", role: .cancel) {}
        } message: {
            Text("昵称最多 64 个字符，留空可清除。")
        }
        .sheet(isPresented: $showPassword) { PasswordView() }
        .sheet(isPresented: $showBalance) { BalanceView() }
        .confirmationDialog("退出登录？", isPresented: $confirmSignOut, titleVisibility: .visible) {
            Button("退出登录", role: .destructive) { api.signOut() }
        } message: {
            Text("下次打开归位时需用账号密码登录。")
        }
    }

    private func saveNickname() {
        savingNickname = true
        Task {
            defer { savingNickname = false }
            do {
                try await api.updateNickname(nicknameDraft)
            } catch {
                api.report(error)
            }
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
