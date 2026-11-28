import SwiftUI

struct TaxonomyView: View {
    @Environment(\.guiWeiPalette) private var palette
    enum Kind { case category, tag }

    @Environment(GuiWeiAPI.self) private var api
    let kind: Kind
    @State private var rows: [Taxonomy] = []
    @State private var busy = true
    @State private var editor: NameRecord?
    @State private var deletion: Taxonomy?
    @State private var query = ""

    private var title: String { kind == .category ? "分类" : "标签" }
    private var endpoint: String { kind == .category ? "categories" : "tags" }
    private var visible: [Taxonomy] {
        rows.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) || ($0.description ?? "").localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        List {
            if visible.isEmpty && !busy { ContentUnavailableView("暂无\(title)", systemImage: kind == .category ? "square.grid.2x2" : "tag") }
            ForEach(visible) { row in
                NavigationLink(value: kind == .category ? Route.filteredItems(category: row.id) : Route.filteredItems(tag: row.id)) {
                    HStack(spacing: 12) {
                        TintIcon(name: kind == .category ? "square.grid.2x2" : "tag", color: Color(guiWeiHex: row.color))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(row.name).font(.subheadline.weight(.semibold))
                            if let description = row.description, !description.isEmpty {
                                Text(description).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Text("\(row.itemCount ?? 0) 件").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .contextMenu {
                    Button("编辑\(title)", systemImage: "pencil") { edit(row) }
                    Button("删除\(title)", systemImage: "trash", role: .destructive) { deletion = row }
                }
                .swipeActions(edge: .leading, allowsFullSwipe: false) {
                    Button("编辑", systemImage: "pencil") { edit(row) }.tint(palette.accent)
                }
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button("删除", systemImage: "trash", role: .destructive) { deletion = row }
                }
            }
        }
        .searchable(text: $query, prompt: "搜索\(title)")
        .toolbar {
            ToolbarItem(placement: .primaryAction) { Button("新增\(title)", systemImage: "plus") { edit(nil) } }
        }
        .task { await load() }
        .refreshable { await load() }
        .busyOverlay(busy)
        .sheet(item: $editor) { record in NameEditor(record, onSaved: load) }
        .confirmationDialog("删除\(title)", isPresented: Binding(
            get: { deletion != nil }, set: { if !$0 { deletion = nil } }
        ), titleVisibility: .visible, presenting: deletion) { row in
            Button("删除", role: .destructive) {
                Task {
                    do {
                        try await api.mutate("\(endpoint)/\(row.id)", method: "DELETE")
                        await load()
                    } catch { api.report(error) }
                }
            }
        } message: { Text("确认删除「\($0.name)」？") }
    }

    private func edit(_ row: Taxonomy?) { editor = kind == .category ? .category(row) : .tag(row) }

    private func load() async {
        busy = true
        defer { busy = false }
        do { rows = try await api.get(endpoint) } catch { api.report(error) }
    }
}
