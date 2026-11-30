import SwiftUI

struct ItemsView: View {
    @Environment(GuiWeiAPI.self) private var api
    private let showRoomBrowser: Bool
    @State private var filter: ItemFilter
    @State private var result: Page<Item>?
    @State private var page = 1
    @State private var size = 20
    @State private var loading = true
    @State private var showFilters = false
    @State private var add = false

    init(filter: ItemFilter = ItemFilter(), showRoomBrowser: Bool = false) {
        _filter = State(initialValue: filter)
        self.showRoomBrowser = showRoomBrowser
    }

    private var parameters: [String: String] {
        filter.parameters.merging(["page": String(page), "page_size": String(size)]) { _, new in new }
    }

    var body: some View {
        List {
            if let result {
                if result.items.isEmpty {
                    ContentUnavailableView("暂无物品", systemImage: "shippingbox", description: Text("可调整筛选条件或新增物品"))
                }
                ForEach(result.items) { item in
                    NavigationLink(value: Route.item(item.id)) { ItemRow(item: item) }
                }
                Section { PageControls(page: $page, pageSize: $size, total: result.total) }
            }
        }
        .searchable(text: $filter.query, prompt: "搜索物品名称、描述或标签")
        .toolbar {
            if showRoomBrowser {
                ToolbarItemGroup(placement: .topBarLeading) {
                    NavigationLink(value: Route.rooms) {
                        Label("房间", systemImage: "house")
                    }
                    NavigationLink(value: Route.search) {
                        Label("全局搜索", systemImage: "magnifyingglass")
                    }
                }
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button("筛选与排序", systemImage: filter.hasFilters
                       ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle") {
                    showFilters = true
                }
                Button("新增物品", systemImage: "plus") { add = true }
            }
        }
        .onChange(of: filter) { _, _ in page = 1 }
        .onChange(of: size) { _, _ in page = 1 }
        .task(id: parameters) { await load(debounce: true) }
        .refreshable { await load() }
        .busyOverlay(loading)
        .sheet(isPresented: $showFilters) {
            ItemFiltersView(filter: filter) { updated in
                if filter != updated {
                    page = 1
                    filter = updated
                }
            }
        }
        .sheet(isPresented: $add) { ItemEditor(draft: ItemDraft(room: filter.room)) { await load() } }
        .onAppear {
            if result != nil { Task { await load() } }
        }
    }

    private func load(debounce: Bool = false) async {
        let requested = parameters
        do {
            if debounce { try await Task.sleep(for: .milliseconds(240)) }
            loading = true
            let data: Page<Item> = try await api.get("items", query: requested)
            guard !Task.isCancelled, requested == parameters else { return }
            let lastPage = max(1, (data.total + size - 1) / size)
            if page > lastPage { page = lastPage; return }
            result = data
            loading = false
        } catch {
            guard !Task.isCancelled, requested == parameters else { return }
            loading = false
            api.report(error)
        }
    }
}
