import AppIntents
import Foundation

struct FindItemIntent: AppIntent {
    static let title: LocalizedStringResource = "查找归位物品"
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @available(iOS 26.0, *)
    static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]

    @Parameter(title: "物品名称", requestValueDialog: "你要找什么物品？")
    var name: String

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let api = GuiWeiAPI.shared
        let term = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else {
            return .result(dialog: "请告诉我物品名称。")
        }
        do {
            try await unlockIfNeeded(api)
            guard !api.token.isEmpty else {
                return .result(dialog: "请先打开归位登录，再试一次。")
            }
            let request = try await api.request("search", query: ["q": term], timeout: 10)
            let result: SearchResult = try await api.perform(request)
            let exact = result.items.filter { $0.name.compare(term, options: .caseInsensitive) == .orderedSame }
            let matches = exact.isEmpty ? result.items : exact
            guard !matches.isEmpty else {
                return .result(dialog: "没找到\(term)。")
            }
            let locations = matches.prefix(3).map(locationDescription).joined(separator: "；")
            if matches.count > 3 {
                return .result(dialog: "找到\(matches.count)件物品。\(locations)。你可以用更完整的名称再找一次。")
            }
            return .result(dialog: "\(locations)。")
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as AppIntentError {
            throw error
        } catch let error as FaceIDSessionError {
            return .result(dialog: "\(error.localizedDescription)")
        } catch let error as APIError where error.status == 401 || error.status == 403 {
            return .result(dialog: "请先打开归位检查登录状态，再试一次。")
        } catch {
            return .result(dialog: "暂时无法从归位查询物品，请稍后再试。")
        }
    }

    @MainActor
    private func unlockIfNeeded(_ api: GuiWeiAPI) async throws {
        guard api.token.isEmpty, api.canUnlockWithFaceID else { return }
        if #available(iOS 26.0, *) {
            let mode = systemContext.currentMode
            if mode != .foreground {
                guard mode.canContinueInForeground else { return }
                try await continueInForeground("请用面容 ID 验证后继续查找。", alwaysConfirm: false)
            }
        } else {
            try await requestToContinueInForeground("请用面容 ID 验证后继续查找。") {
                if api.token.isEmpty { try await api.unlockWithFaceID() }
            }
            return
        }
        if api.token.isEmpty { try await api.unlockWithFaceID() }
    }

    private func locationDescription(_ item: Item) -> String {
        let location = item.locationPath.replacingOccurrences(of: " / ", with: "，")
        switch item.status {
        case "used_up", "discarded":
            return "\(item.name)\(item.statusLabel)"
        case "lent":
            return location.isEmpty ? "\(item.name)已借出" : "\(item.name)已借出，登记位置是\(location)"
        default:
            return location.isEmpty ? "\(item.name)没有登记位置" : "\(item.name)在\(location)"
        }
    }
}

@available(*, deprecated)
extension FindItemIntent: ForegroundContinuableIntent {}

struct GuiWeiShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: FindItemIntent(),
            phrases: ["用\(.applicationName)查找物品", "用\(.applicationName)找物品", "在\(.applicationName)找东西"],
            shortTitle: "查找物品",
            systemImageName: "magnifyingglass"
        )
    }
}
