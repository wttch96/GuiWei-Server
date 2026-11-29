import SwiftUI

struct DashboardView: View {
    @Environment(\.guiWeiPalette) private var palette
    @Environment(GuiWeiAPI.self) private var api
    @State private var overview: Overview?
    @State private var loading = true
    @State private var newItem = false
    @ScaledMetric(relativeTo: .body) private var statWidth = 140.0

    var body: some View {
        List {
            Section {
                LabeledContent("当前连接") {
                    if let connection = api.connection {
                        Label(connection.title, systemImage: connection == .local ? "wifi" : "globe")
                            .foregroundStyle(palette.accent)
                    } else {
                        Label(api.checkingConnection ? "正在连接" : "离线", systemImage: "wifi.slash")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            Section {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: statWidth), spacing: 12)], spacing: 12) {
                    stat("房间", "house", overview?.counts["rooms"], palette.accent)
                    stat("容器", "archivebox", overview?.counts["containers"], .blue)
                    stat("物品总数", "shippingbox", overview?.counts["items"], .orange)
                    stat("物品件数", "chart.bar.xaxis", overview?.quantityTotal, .purple)
                }
                .listRowInsets(.init())
                .listRowBackground(Color.clear)
            }

            Section("常用操作") {
                Button("新增物品", systemImage: "plus.circle") { newItem = true }
                NavigationLink(value: Route.rooms) {
                    Label("浏览房间", systemImage: "house")
                }
            }

            Section("最近更新") {
                if overview?.recentItems.isEmpty == true { Text("还没有物品").foregroundStyle(.secondary) }
                ForEach(overview?.recentItems ?? []) { item in
                    NavigationLink(value: Route.item(item.id)) { ItemRow(item: item) }
                }
            }

            Section("房间物品分布") {
                if overview?.itemsByRoom.isEmpty == true {
                    NavigationLink("前往房间", value: Route.rooms)
                }
                ForEach(overview?.itemsByRoom ?? []) { row in
                    NavigationLink(value: Route.room(row.id)) {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(row.name)
                                Spacer()
                                Text("\(row.count)").monospacedDigit().foregroundStyle(.secondary)
                            }
                            ProgressView(value: Double(row.count), total: Double(max(1, overview?.itemsByRoom.map(\.count).max() ?? 1)))
                                .tint(Color(guiWeiHex: row.color))
                        }
                    }
                }
            }
        }
        .navigationTitle("归位")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink(value: Route.account) {
                    Label("账户与设置", systemImage: "person.crop.circle")
                }
            }
        }
        .busyOverlay(loading)
        .task { await load() }
        .refreshable { await load() }
        .sheet(isPresented: $newItem) { ItemEditor { await load() } }
    }

    private func stat(_ title: String, _ icon: String, _ count: Int?, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            TintIcon(name: icon, color: color)
            Text(count.map(String.init) ?? "—").font(.title2.bold()).monospacedDigit()
            Text(title).font(.footnote).foregroundStyle(.secondary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 14))
    }

    private func load() async {
        loading = true
        defer { loading = false }
        do { overview = try await api.get("stats/overview") } catch { api.report(error) }
    }
}
