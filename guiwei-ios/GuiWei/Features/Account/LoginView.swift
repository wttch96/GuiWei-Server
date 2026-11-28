import SwiftUI

struct LoginView: View {
    @Environment(\.guiWeiPalette) private var palette
    @Environment(GuiWeiAPI.self) private var api
    @Environment(\.scenePhase) private var scenePhase
    @State private var username = ""
    @State private var password = ""
    @State private var busy = false
    @State private var showPassword = false
    @FocusState private var focus: Field?
    private enum Field { case username, password }

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                VStack(spacing: 12) {
                    Image(systemName: "shippingbox")
                        .font(.largeTitle.weight(.medium))
                        .foregroundStyle(palette.onAccent)
                        .padding(16)
                        .background(palette.accent, in: .rect(cornerRadius: 17))
                        .accessibilityHidden(true)
                    Text("登录归位").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                }

                if api.canUnlockWithFaceID && !showPassword {
                    biometricActions
                } else {
                    credentialsForm
                    if api.canUnlockWithFaceID {
                        Button("返回面容 ID 登录") {
                            focus = nil
                            password = ""
                            showPassword = false
                        }
                        .disabled(busy)
                    }
                }
            }
            .frame(maxWidth: 420)
            .padding(.horizontal, 24)
            .padding(.vertical, 42)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
        .onAppear { username = api.username }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                password = ""
                showPassword = false
            }
        }
    }

    private var biometricActions: some View {
        VStack(spacing: 18) {
            Button {
                authenticate { try await api.unlockWithFaceID() }
            } label: {
                Group {
                    if busy { ProgressView().tint(palette.onAccent) }
                    else { Label("面容 ID 登录", systemImage: "faceid") }
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(busy)

            Button("使用账号密码") { showPassword = true }
                .disabled(busy)
        }
    }

    private var credentialsForm: some View {
        VStack(alignment: .leading, spacing: 15) {
            VStack(alignment: .leading, spacing: 6) {
                Text("管理员账号").font(.subheadline.weight(.medium))
                TextField("账号", text: $username)
                    .textContentType(.username).textInputAutocapitalization(.never)
                    .autocorrectionDisabled().focused($focus, equals: .username)
                    .submitLabel(.next).onSubmit { focus = .password }
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("密码").font(.subheadline.weight(.medium))
                SecureField("密码", text: $password)
                    .textContentType(.password).focused($focus, equals: .password)
                    .submitLabel(.go).onSubmit(signIn)
            }
            Button(action: signIn) {
                Group {
                    if busy { ProgressView().tint(palette.onAccent) }
                    else { Text("登录").font(.headline) }
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(busy || username.isEmpty || password.isEmpty)
        }
        .textFieldStyle(.roundedBorder)
        .padding(18)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 16))
        .onAppear {
            if showPassword { focus = username.isEmpty ? .username : .password }
        }
    }

    private func signIn() {
        guard !username.isEmpty, !password.isEmpty else { return }
        let credentials = (username, password)
        authenticate { try await api.signIn(username: credentials.0, password: credentials.1) }
    }

    private func authenticate(_ action: @escaping () async throws -> Void) {
        guard !busy else { return }
        focus = nil
        busy = true
        Task {
            defer { busy = false }
            do {
                try await action()
            } catch let error as URLError where [
                .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed, .notConnectedToInternet, .timedOut
            ].contains(error.code) {
                api.alert = "无法连接归位服务，请确认后端已启动且设备与服务器在同一局域网。"
            } catch {
                api.report(error)
            }
        }
    }
}
