import SwiftUI

struct BalanceView: View {
    @Environment(GuiWeiAPI.self) private var api
    @Environment(\.dismiss) private var dismiss
    @State private var balance: AIBalance?
    @State private var busy = false

    var body: some View {
        NavigationStack {
            List {
                if let balance {
                    LabeledContent("余额", value: balance.total.map { "\(balance.currency == "USD" ? "$" : "¥")\($0)" } ?? "—")
                    if let error = balance.error { Text(error).foregroundStyle(.secondary) }
                }
                Button("刷新", systemImage: "arrow.clockwise") { Task { await load(refresh: true) } }
                    .disabled(busy)
            }
            .navigationTitle("DeepSeek 余额")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } } }
            .busyOverlay(busy)
        }
        .apiNotice()
        .presentationDetents([.medium])
        .task { await load() }
    }

    private func load(refresh: Bool = false) async {
        busy = true
        defer { busy = false }
        do { balance = try await api.get("ai/balance", query: refresh ? ["refresh": "1"] : [:]) }
        catch { api.report(error) }
    }
}
