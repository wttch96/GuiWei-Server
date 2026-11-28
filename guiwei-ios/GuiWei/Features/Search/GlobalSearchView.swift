import SwiftUI

struct GlobalSearchView: View {
    @Environment(GuiWeiAPI.self) private var api
    @State private var query = ""
    @State private var result: SearchResult?
    @State private var resultTerm: String?
    @State private var busy = false

    var body: some View {
        List {
            if let result {
                if !result.items.isEmpty {
                    Section("物品") {
                        ForEach(result.items) { item in
                            NavigationLink(value: Route.item(item.id)) { ItemRow(item: item) }
                        }
                    }
                }
                if !result.rooms.isEmpty {
                    Section("房间") {
                        ForEach(result.rooms) { room in
                            NavigationLink(room.name, value: Route.room(room.id))
                        }
                    }
                }
                if !result.containers.isEmpty {
                    Section("容器") {
                        ForEach(result.containers) { container in
                            NavigationLink(container.path ?? container.displayName, value: Route.room(container.roomId, container.id))
                        }
                    }
                }
                if !result.categories.isEmpty {
                    Section("分类") {
                        ForEach(result.categories) { row in
                            NavigationLink(row.name, value: Route.filteredItems(category: row.id))
                        }
                    }
                }
                if !result.tags.isEmpty {
                    Section("标签") {
                        ForEach(result.tags) { row in
                            NavigationLink(row.name, value: Route.filteredItems(tag: row.id))
                        }
                    }
                }
                if result.items.isEmpty && result.rooms.isEmpty && result.containers.isEmpty && result.categories.isEmpty && result.tags.isEmpty {
                    ContentUnavailableView.search(text: query)
                }
            } else if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                ContentUnavailableView("搜索物品、房间和容器", systemImage: "magnifyingglass")
            }
        }
        .navigationTitle("搜索")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: "名称、昵称、描述、分类或标签")
        .scrollDismissesKeyboard(.interactively)
        .busyOverlay(busy)
        .task(id: query) { await search() }
        .refreshable { await search(refresh: true) }
    }

    private func search(refresh: Bool = false) async {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else {
            result = nil
            resultTerm = nil
            busy = false
            return
        }
        if resultTerm == term, !refresh { return }
        if resultTerm != term {
            result = nil
            resultTerm = nil
        }
        busy = true
        do {
            if !refresh { try await Task.sleep(for: .milliseconds(280)) }
            let found: SearchResult = try await api.get("search", query: ["q": term])
            guard !Task.isCancelled, term == query.trimmingCharacters(in: .whitespacesAndNewlines) else { return }
            result = found
            resultTerm = term
            busy = false
        } catch {
            guard !Task.isCancelled, term == query.trimmingCharacters(in: .whitespacesAndNewlines) else { return }
            busy = false
            api.report(error)
        }
    }
}
