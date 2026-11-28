import Foundation
import Observation

@Observable final class GuiWeiAPI {
    private enum FaceIDState: String {
        case disabled, ready, needsPassword
    }

    private(set) var token = ""
    let address: String
    private(set) var username: String
    private(set) var accountID: Int?
    private var role: String?
    var isAdmin: Bool { role == "admin" }
    var alert: String?
    var faceIDEnabled: Bool { faceIDState != .disabled }
    var canUnlockWithFaceID: Bool { faceIDState == .ready }

    private var faceIDState: FaceIDState
    @ObservationIgnored private var sessionGeneration = 0
    private let defaults = UserDefaults.standard
    private var faceIDPreferenceKey: String { "guiwei.faceID.\(address)" }
    private let transport = APITransport()

    init() {
        #if targetEnvironment(simulator)
        let server = "http://127.0.0.1:5555"
        #else
        let server = "http://wttchs-macbook-pro.local:5555"
        #endif
        address = server
        username = UserDefaults.standard.string(forKey: "adminUsername") ?? ""
        let savedMode = UserDefaults.standard.string(forKey: "guiwei.faceID.\(server)") ?? ""
        let mode = FaceIDState(rawValue: savedMode) ?? .disabled
        faceIDState = mode
        if mode == .disabled, UserDefaults.standard.string(forKey: "serverAddress") == server {
            token = SessionKeychain.read()
        }
    }

    func signIn(username: String, password: String) async throws {
        let generation = sessionGeneration
        let body = try JSONSerialization.data(withJSONObject: ["username": username, "password": password])
        let result: LoginResult = try await perform(
            request("auth/login", method: "POST", body: body, authorized: false)
        )
        guard generation == sessionGeneration else { throw CancellationError() }
        if faceIDEnabled {
            do {
                try FaceIDSession.save(result.token, server: address)
                setFaceIDState(.ready)
            } catch {
                setFaceIDState(.needsPassword)
                alert = "本次已登录，面容 ID 会话保存失败。可以在账户菜单重新启用。"
            }
        } else {
            try SessionKeychain.save(result.token)
            defaults.set(address, forKey: "serverAddress")
        }
        applyAccount(result.admin)
        token = result.token
        defaults.set(result.admin.username, forKey: "adminUsername")
    }

    func refreshAccount() async {
        let current = token
        guard !current.isEmpty, accountID == nil else { return }
        do {
            let admin: LoginResult.Admin = try await perform(request("auth/me", bearer: current))
            if token == current { applyAccount(admin) }
        } catch let error as APIError where error.status == 401 {
            if token == current { signOut() }
        } catch {
            if token == current { report(error) }
        }
    }

    private func applyAccount(_ account: LoginResult.Admin) {
        username = account.username
        accountID = account.id
        role = account.role
        defaults.set(account.username, forKey: "adminUsername")
    }

    func signOut() {
        invalidateSession(keepFaceIDPreference: false)
    }

    func enableFaceID() async throws {
        let generation = sessionGeneration
        let currentToken = token
        guard !currentToken.isEmpty else { throw FaceIDSessionError.missing }
        try await FaceIDSession.confirmEnrollment()
        guard currentToken == token, generation == sessionGeneration else { throw CancellationError() }
        try FaceIDSession.save(currentToken, server: address)
        defaults.removeObject(forKey: "serverAddress")
        SessionKeychain.remove()
        setFaceIDState(.ready)
    }

    func disableFaceID() throws {
        guard !token.isEmpty else { throw FaceIDSessionError.missing }
        try SessionKeychain.save(token)
        do {
            try FaceIDSession.remove(server: address)
        } catch {
            SessionKeychain.remove()
            throw error
        }
        defaults.set(address, forKey: "serverAddress")
        setFaceIDState(.disabled)
    }

    func lock() {
        guard faceIDEnabled else { return }
        sessionGeneration += 1
        alert = nil
        accountID = nil
        role = nil
        token = ""
    }

    func unlockWithFaceID() async throws {
        guard canUnlockWithFaceID else { throw FaceIDSessionError.missing }
        let server = address
        let generation = sessionGeneration
        do {
            let savedToken = try await Task.detached { try FaceIDSession.read(server: server) }.value
            guard generation == sessionGeneration else { throw CancellationError() }
            let admin: LoginResult.Admin = try await perform(request("auth/me", bearer: savedToken))
            guard generation == sessionGeneration else { throw CancellationError() }
            applyAccount(admin)
            token = savedToken
        } catch FaceIDSessionError.missing {
            guard generation == sessionGeneration else { throw CancellationError() }
            invalidateSession(keepFaceIDPreference: true)
            throw FaceIDSessionError.missing
        } catch let error as APIError where error.status == 401 {
            guard generation == sessionGeneration else { throw CancellationError() }
            invalidateSession(keepFaceIDPreference: true)
            throw APIError(message: "会话已过期，请用账号密码重新登录。")
        } catch {
            guard generation == sessionGeneration else { throw CancellationError() }
            throw error
        }
    }

    private func setFaceIDState(_ state: FaceIDState) {
        defaults.set(state.rawValue, forKey: faceIDPreferenceKey)
        faceIDState = state
    }

    private func invalidateSession(keepFaceIDPreference: Bool) {
        sessionGeneration += 1
        defaults.removeObject(forKey: "serverAddress")
        SessionKeychain.remove()
        try? FaceIDSession.remove(server: address)
        setFaceIDState(keepFaceIDPreference && faceIDEnabled ? .needsPassword : .disabled)
        accountID = nil
        role = nil
        token = ""
    }

    func get<Value: Decodable>(_ path: String, query: [String: String] = [:]) async throws -> Value {
        try await perform(request(path, query: query))
    }

    func send<Value: Decodable>(
        _ path: String, method: String = "POST", body: [String: Any]? = nil, timeout: TimeInterval = 60
    ) async throws -> Value {
        let data = try body.map { try JSONSerialization.data(withJSONObject: $0) }
        return try await perform(request(path, method: method, body: data, timeout: timeout))
    }

    func mutate(_ path: String, method: String = "POST", body: [String: Any]? = nil) async throws {
        let _: EmptyResult = try await send(path, method: method, body: body)
    }

    func request(
        _ path: String, method: String = "GET", query: [String: String] = [:], body: Data? = nil,
        authorized: Bool = true, bearer: String? = nil, timeout: TimeInterval = 60
    ) throws -> URLRequest {
        try transport.request(
            address: address, path: path, method: method, query: query, body: body,
            bearer: authorized ? (bearer ?? token) : nil, timeout: timeout
        )
    }

    func response(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await transport.response(for: request)
        if response.statusCode == 401, !token.isEmpty,
           request.value(forHTTPHeaderField: "Authorization") == "Bearer \(token)" {
            invalidateSession(keepFaceIDPreference: true)
            alert = "登录已过期，请重新登录"
        }
        return (data, response)
    }

    func perform<Value: Decodable>(_ request: URLRequest) async throws -> Value {
        let (data, response) = try await response(for: request)
        return try transport.decode(data, response: response)
    }

    func report(_ error: Error) {
        guard !(error is CancellationError), (error as? URLError)?.code != .cancelled else { return }
        alert = error.localizedDescription
    }
}
