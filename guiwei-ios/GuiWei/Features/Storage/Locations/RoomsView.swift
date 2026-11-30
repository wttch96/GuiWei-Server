import SwiftUI

struct RoomsView: View {
    @Environment(\.guiWeiPalette) private var palette
    @Environment(GuiWeiAPI.self) private var api
    @State private var rooms: [Room] = []
    @State private var loading = true
    @State private var editor: NameRecord?
    @State private var deletion: Room?

    var body: some View {
        List {
            if rooms.isEmpty && !loading { ContentUnavailableView("还没有房间", systemImage: "house") }
            ForEach(rooms) { room in
                NavigationLink(value: Route.room(room.id)) { row(room) }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        if api.isAdmin { Button("删除", systemImage: "trash", role: .destructive) { deletion = room } }
                    }
                    .swipeActions(edge: .leading, allowsFullSwipe: false) {
                        if api.isAdmin { Button("编辑", systemImage: "pencil") { editor = .room(room) }.tint(palette.accent) }
                    }
                    .contextMenu {
                        if api.isAdmin {
                          Button("编辑房间", systemImage: "pencil") { editor = .room(room) }
                          Button("删除房间", systemImage: "trash", role: .destructive) { deletion = room }
                        }
                    }
            }
        }
        .toolbar {
            if api.isAdmin {
                ToolbarItem(placement: .primaryAction) {
                    Button("新增房间", systemImage: "plus") { editor = .room(nil) }
                }
            }
        }
        .task { await load() }
        .refreshable { await load() }
        .busyOverlay(loading)
        .sheet(item: $editor) { record in NameEditor(record, onSaved: load) }
        .confirmationDialog("删除房间", isPresented: Binding(
            get: { deletion != nil }, set: { if !$0 { deletion = nil } }
        ), titleVisibility: .visible, presenting: deletion) { room in
            Button("删除", role: .destructive) {
                Task {
                    do {
                        try await api.mutate("rooms/\(room.id)", method: "DELETE")
                        await load()
                    } catch { api.report(error) }
                }
            }
        } message: { Text("确认删除「\($0.name)」？只能删除空房间。") }
    }

    private func row(_ room: Room) -> some View {
        HStack(spacing: 12) {
            TintIcon(name: room.symbol, color: Color(guiWeiHex: room.color))
            VStack(alignment: .leading, spacing: 4) {
                Text(room.name).font(.subheadline.weight(.semibold))
                if !room.description.isEmpty { Text(room.description).font(.caption).foregroundStyle(.secondary).lineLimit(2) }
                Text("\(room.containerCount ?? 0) 个容器 · \(room.itemCount ?? 0) 件物品")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func load() async {
        loading = true
        defer { loading = false }
        do { rooms = try await api.get("rooms") } catch { api.report(error) }
    }
}
