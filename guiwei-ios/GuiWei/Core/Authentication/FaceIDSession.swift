import Foundation
import LocalAuthentication
import Security

enum FaceIDSessionError: LocalizedError {
    case missing
    case unavailable
    case storage

    var errorDescription: String? {
        switch self {
        case .missing: "面容 ID 会话已失效，请用账号密码登录。"
        case .unavailable: "无法使用面容 ID，请检查系统设置或用账号密码登录。"
        case .storage: "无法更新面容 ID 登录状态。"
        }
    }
}

enum FaceIDSession {
    static func confirmEnrollment() async throws {
        let context = try authenticationContext()
        do {
            guard try await context.evaluatePolicy(
                .deviceOwnerAuthenticationWithBiometrics,
                localizedReason: "启用归位的面容 ID 登录"
            ) else {
                throw FaceIDSessionError.unavailable
            }
        } catch let error as LAError where [.userCancel, .systemCancel, .appCancel].contains(error.code) {
            throw CancellationError()
        }
    }

    static func save(_ token: String, server: String) throws {
        guard let accessControl = SecAccessControlCreateWithFlags(
            nil, kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly, .biometryCurrentSet, nil
        ) else {
            throw FaceIDSessionError.storage
        }
        try remove(server: server)
        var entry = query(server: server)
        entry[kSecAttrAccessControl as String] = accessControl
        entry[kSecValueData as String] = Data(token.utf8)
        guard SecItemAdd(entry as CFDictionary, nil) == errSecSuccess else {
            throw FaceIDSessionError.storage
        }
    }

    static func remove(server: String) throws {
        let status = SecItemDelete(query(server: server) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw FaceIDSessionError.storage
        }
    }

    nonisolated static func read(server: String) throws -> String {
        let context = try authenticationContext()
        context.localizedReason = "用面容 ID 登录归位"
        var item = query(server: server)
        item[kSecUseAuthenticationContext as String] = context
        item[kSecReturnData as String] = true
        var result: CFTypeRef?
        switch SecItemCopyMatching(item as CFDictionary, &result) {
        case errSecSuccess:
            if let data = result as? Data, let value = String(data: data, encoding: .utf8), !value.isEmpty {
                return value
            }
            throw FaceIDSessionError.missing
        case errSecItemNotFound:
            throw FaceIDSessionError.missing
        case errSecUserCanceled:
            throw CancellationError()
        default:
            throw FaceIDSessionError.unavailable
        }
    }

    private nonisolated static func authenticationContext() throws -> LAContext {
        let context = LAContext()
        context.localizedFallbackTitle = ""
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil),
              context.biometryType == .faceID else {
            throw FaceIDSessionError.unavailable
        }
        return context
    }

    private nonisolated static func query(server: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "com.wttch.GuiWei.face-id-session",
         kSecAttrAccount as String: server]
    }
}
