import Foundation
import Network
import Observation

enum GuiWeiServer: String {
    case local, publicHTTPS

    var title: String {
        switch self {
        case .local: "局域网 Mac mini"
        case .publicHTTPS: "公网 HTTPS"
        }
    }

    var address: String {
        switch self {
        case .local:
            #if targetEnvironment(simulator)
            "http://127.0.0.1:5555"
            #else
            "http://WttchsdeMac-mini.local:5555"
            #endif
        case .publicHTTPS:
            "https://ff515b8d76ef.eicp.fun"
        }
    }
}

@Observable final class GuiWeiAPI {
    static let shared = GuiWeiAPI()

    private enum FaceIDState: String {
        case disabled, ready, needsPassword
    }

    private struct Health: Decodable {
        let status: String
        let database: String
    }

    private(set) var token = ""
    private(set) var connection: GuiWeiServer?
    private(set) var checkingConnection = true
    private(set) var username: String
    private(set) var nickname = ""
    private(set) var householdRole = ""
    private(set) var accountID: Int?
    private var role: String?
    var isAdmin: Bool { role == "admin" }
    var alert: String?
    var faceIDEnabled: Bool { faceIDState != .disabled }
    var canUnlockWithFaceID: Bool { faceIDState == .ready }

    private var faceIDState: FaceIDState
    private let faceIDScope: String
    @ObservationIgnored private var sessionGeneration = 0
    @ObservationIgnored private var connectionCheck: Task<GuiWeiServer, Error>?
    private let defaults = UserDefaults.standard
    private var faceIDPreferenceKey: String { "guiwei.faceID.\(faceIDScope)" }
    private let transport = APITransport()

    init() {
        let defaults = UserDefaults.standard
        let origins = [GuiWeiServer.local.address, GuiWeiServer.publicHTTPS.address]
        let previousServer = defaults.string(forKey: "guiwei.server") ?? GuiWeiServer.local.rawValue
        let previousPublicAddress = defaults.string(forKey: "guiwei.publicHTTPSAddress")
        let previousOrigin: String? = switch GuiWeiServer(rawValue: previousServer) {
        case .local: GuiWeiServer.local.address
        case .publicHTTPS where previousPublicAddress == nil || previousPublicAddress == GuiWeiServer.publicHTTPS.address:
            GuiWeiServer.publicHTTPS.address
        default: nil
        }
        let storedScope = defaults.string(forKey: "guiwei.faceID.scope")
        let scope = [storedScope, previousOrigin].compactMap { $0 }.first(where: origins.contains)
            ?? GuiWeiServer.publicHTTPS.address
        faceIDScope = scope
        defaults.set(scope, forKey: "guiwei.faceID.scope")
        username = defaults.string(forKey: "adminUsername") ?? ""
        let savedMode = defaults.string(forKey: "guiwei.faceID.\(scope)") ?? ""
        let mode = FaceIDState(rawValue: savedMode) ?? .disabled
        faceIDState = mode
        if mode == .disabled, let origin = defaults.string(forKey: "serverAddress"), origins.contains(origin) {
            token = SessionKeychain.read()
        }
    }

    func monitorConnection() async {
        let monitor = NWPathMonitor()
        let changes = AsyncStream<Void>(bufferingPolicy: .bufferingNewest(1)) { continuation in
            monitor.pathUpdateHandler = { _ in continuation.yield() }
            continuation.onTermination = { _ in monitor.cancel() }
            monitor.start(queue: DispatchQueue(label: "com.wttch.GuiWei.network"))
        }
        for await _ in changes {
            _ = try? await connectedServer(refresh: true)
        }
    }

    private func connectedServer(refresh: Bool = false) async throws -> GuiWeiServer {
        if let connectionCheck { return try await connectionCheck.value }
        if !refresh, let connection { return connection }
        if connection == nil { checkingConnection = true }

        let check = Task { [transport] in
            for server in [GuiWeiServer.local, .publicHTTPS] {
                let request = try transport.request(
                    address: server.address, path: "health", method: "GET", query: [:],
                    body: nil, bearer: nil, timeout: server == .local ? 2 : 6
                )
                if let (data, response) = try? await transport.response(for: request),
                   let health: Health = try? transport.decode(data, response: response),
                   health.status == "ok", health.database == "ok" {
                    return server
                }
                try Task.checkCancellation()
            }
            throw APIError(message: "无法连接归位，请检查网络后重试。")
        }
        connectionCheck = check
        defer {
            connectionCheck = nil
            checkingConnection = false
        }
        do {
            let server = try await check.value
            connection = server
            return server
        } catch {
            connection = nil
            throw error
        }
    }

    func signIn(username: String, password: String) async throws {
        let generation = sessionGeneration
        _ = try await connectedServer(refresh: true)
        guard generation == sessionGeneration else { throw CancellationError() }
        let body = try JSONSerialization.data(withJSONObject: ["username": username, "password": password])
        let result: LoginResult = try await perform(
            request("auth/login", method: "POST", body: body, authorized: false)
        )
        guard generation == sessionGeneration else { throw CancellationError() }
        if faceIDEnabled {
            do {
                try FaceIDSession.save(result.token, server: faceIDScope)
                setFaceIDState(.ready)
            } catch {
                setFaceIDState(.needsPassword)
                alert = "本次已登录，面容 ID 会话保存失败。可以在账户菜单重新启用。"
            }
        } else {
            try saveSession(result.token)
        }
        applyAccount(result.admin)
        token = result.token
    }

    func refreshAccount() async {
        let current = token
        guard !current.isEmpty, accountID == nil else { return }
        do {
            let admin: LoginResult.Admin = try await perform(request("auth/me", bearer: current))
            if token == current { applyAccount(admin) }
        } catch let error as APIError where error.status == 401 {
            if token == current { invalidateSession(keepFaceIDPreference: false) }
        } catch {
            if token == current { report(error) }
        }
    }

    func updateNickname(_ nickname: String) async throws {
        let generation = sessionGeneration
        let account: LoginResult.Admin = try await send("auth/me", method: "PATCH", body: ["nickname": nickname])
        guard generation == sessionGeneration else { throw CancellationError() }
        applyAccount(account)
    }

    private func applyAccount(_ account: LoginResult.Admin) {
        username = account.username
        nickname = account.nickname ?? ""
        householdRole = account.householdRole ?? ""
        accountID = account.id
        role = account.role
        defaults.set(account.username, forKey: "adminUsername")
    }

    private func saveSession(_ value: String) throws {
        try SessionKeychain.save(value)
        defaults.set(GuiWeiServer.publicHTTPS.address, forKey: "serverAddress")
    }

    func signOut() {
        if let connection, !token.isEmpty, let request = try? transport.request(
            address: connection.address, path: "auth/logout", method: "POST", query: [:],
            body: nil, bearer: token, timeout: 3
        ) {
            Task { _ = try? await transport.response(for: request) }
        }
        invalidateSession(keepFaceIDPreference: false)
    }

    func enableFaceID() async throws {
        let generation = sessionGeneration
        let currentToken = token
        guard !currentToken.isEmpty else { throw FaceIDSessionError.missing }
        try await FaceIDSession.confirmEnrollment()
        guard currentToken == token, generation == sessionGeneration else { throw CancellationError() }
        try FaceIDSession.save(currentToken, server: faceIDScope)
        defaults.removeObject(forKey: "serverAddress")
        SessionKeychain.remove()
        setFaceIDState(.ready)
    }

    func disableFaceID() throws {
        guard !token.isEmpty else { throw FaceIDSessionError.missing }
        try saveSession(token)
        do {
            try FaceIDSession.remove(server: faceIDScope)
        } catch {
            defaults.removeObject(forKey: "serverAddress")
            SessionKeychain.remove()
            throw error
        }
        setFaceIDState(.disabled)
    }

    func lock() {
        guard faceIDEnabled else { return }
        sessionGeneration += 1
        alert = nil
        clearAccount()
    }

    func unlockWithFaceID() async throws {
        guard canUnlockWithFaceID else { throw FaceIDSessionError.missing }
        let scope = faceIDScope
        let generation = sessionGeneration
        do {
            let savedToken = try await Task.detached { try FaceIDSession.read(server: scope) }.value
            guard generation == sessionGeneration else { throw CancellationError() }
            _ = try await connectedServer(refresh: true)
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
        try? FaceIDSession.remove(server: faceIDScope)
        setFaceIDState(keepFaceIDPreference && faceIDEnabled ? .needsPassword : .disabled)
        clearAccount()
    }

    private func clearAccount() {
        accountID = nil
        nickname = ""
        householdRole = ""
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
    ) async throws -> URLRequest {
        let generation = sessionGeneration
        let server = try await connectedServer()
        guard generation == sessionGeneration else { throw CancellationError() }
        return try transport.request(
            address: server.address, path: path, method: method, query: query, body: body,
            bearer: authorized ? (bearer ?? token) : nil, timeout: timeout
        )
    }

    func response(
        for request: URLRequest, prepare: (URLRequest) -> URLRequest = { $0 }
    ) async throws -> (Data, HTTPURLResponse) {
        let generation = sessionGeneration
        let outbound = prepare(request)
        let result: (Data, HTTPURLResponse)
        do {
            result = try await transport.response(for: outbound)
        } catch let error as URLError where error.code != .cancelled {
            guard generation == sessionGeneration else { throw CancellationError() }
            let server = try await connectedServer(refresh: true)
            guard generation == sessionGeneration else { throw CancellationError() }
            // A write may have reached the server before the connection failed.
            guard request.httpMethod == "GET" else { throw error }
            let retry = prepare(try transport.reroute(request, to: server.address))
            guard retry.url != outbound.url else { throw error }
            result = try await transport.response(for: retry)
        }
        guard generation == sessionGeneration else { throw CancellationError() }
        checkAuthorization(result.1, for: request)
        return result
    }

    private func checkAuthorization(_ response: HTTPURLResponse, for request: URLRequest) {
        if response.statusCode == 401, !token.isEmpty,
           request.value(forHTTPHeaderField: "Authorization") == "Bearer \(token)" {
            invalidateSession(keepFaceIDPreference: true)
            alert = "登录已过期，请重新登录"
        }
    }

    func stream<Event: Decodable>(
        _ request: URLRequest, as eventType: Event.Type, onEvent: (Event) -> Void
    ) async throws {
        let generation = sessionGeneration
        var request = request
        request.setValue("application/x-ndjson", forHTTPHeaderField: "Accept")
        let (bytes, response) = try await transport.stream(for: request)
        guard generation == sessionGeneration else { throw CancellationError() }
        if !(200..<300).contains(response.statusCode) {
            checkAuthorization(response, for: request)
            var body = Data()
            for try await byte in bytes {
                body.append(byte)
                if body.count == 4096 { break }
            }
            let _: EmptyResult = try transport.decode(body, response: response)
            throw APIError(message: "对话请求失败")
        }
        guard response.mimeType == "application/x-ndjson" else {
            throw APIError(message: "服务器没有返回对话流")
        }
        for try await line in bytes.lines {
            guard generation == sessionGeneration else { throw CancellationError() }
            if !line.isEmpty { onEvent(try transport.decodeEvent(line, as: eventType)) }
        }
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
