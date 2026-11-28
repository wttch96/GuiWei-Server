import SwiftUI

struct PasswordView: View {
    @Environment(GuiWeiAPI.self) private var api
    @Environment(\.dismiss) private var dismiss
    @State private var old = ""
    @State private var new = ""
    @State private var confirmation = ""
    @State private var busy = false

    var body: some View {
        EditorSheet(title: "修改密码", busy: busy,
                    disabled: old.isEmpty || new.unicodeScalars.count < 15 || new.unicodeScalars.count > 128 || new != confirmation, save: save) {
            Form {
                SecureField("原密码", text: $old).textContentType(.password)
                SecureField("新密码（至少 15 个字符）", text: $new).textContentType(.newPassword)
                SecureField("确认新密码", text: $confirmation).textContentType(.newPassword)
            }
        }
    }

    private func save() {
        busy = true
        Task {
            defer { busy = false }
            do {
                try await api.mutate("auth/change-password", body: ["old_password": old, "new_password": new])
                dismiss()
            } catch { api.report(error) }
        }
    }
}
