import SwiftUI

struct RoomView: View {
    @Environment(GuiWeiAPI.self) private var api
    @Environment(\.dismiss) private var dismiss
    let id: Int
    @State private var data: RoomTree?
    @State private var selected: Int?
    @State private var descendants = true
    @State private var search = ""
    @State private var result: Page<Item>?
    @State private var page = 1
    @State private var size = 20
    @State private var loading = true
    @State private var editRoom: NameRecord?
    @State private var removeRoom = false
    @State private var editContainer: ContainerEditRequest?
    @State private var moveContainer: MoveTarget?
    @State private var returnAfterMove = false
    @State private var removeContainer: Container?
    @State private var newItem = false

    init(id: Int, initialContainer: Int? = nil) {
        self.id = id
        _selected = State(initialValue: initialContainer)
    }

    private var currentContainer: Container? {
        data?.containers.first { $0.id == selected }
    }

    private var parameters: [String: String] {
        var query = ["room_id": String(id), "include_descendants": descendants ? "true" : "false",
                     "q": search, "page": String(page), "page_size": String(size)]
        if let selected { query["container_id"] = String(selected) }
        return query
    }

    var body: some View {
        List {
            if let data {
                let description = currentContainer?.description ?? data.room.description
                if !description.isEmpty {
                    Text(description).font(.subheadline).foregroundStyle(.secondary)
                }
                containersSection(data)
                itemSection
            } else if !loading {
                Button("重试", systemImage: "arrow.clockwise") { Task { await reload() } }
            }
        }
        .navigationTitle(currentContainer?.displayName ?? data?.room.name ?? "收纳位置")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $search, prompt: "搜索此处的物品")
        .toolbar {
            if let data {
                ToolbarItem(placement: .primaryAction) {
                    if api.isAdmin {
                      Menu("位置操作", systemImage: "ellipsis.circle") {
                        Button("新增容器", systemImage: "archivebox") {
                            editContainer = ContainerEditRequest(roomId: id, parentId: selected)
                        }
                        Button("新增物品", systemImage: "plus") { newItem = true }
                        if let currentContainer {
                            containerActions(currentContainer)
                        } else {
                            Button("编辑房间", systemImage: "pencil") { editRoom = .room(data.room) }
                            Button("删除房间", systemImage: "trash", role: .destructive) { removeRoom = true }
                        }
                      }
                    } else {
                        Button("新增物品", systemImage: "plus") { newItem = true }
                    }
                }
            }
        }
        .task(id: id) { await loadTree() }
        .task(id: parameters) { await loadItems(debounce: true) }
        .onAppear {
            if data != nil { Task { await reload() } }
        }
        .onChange(of: selected) { _, _ in page = 1 }
        .onChange(of: search) { _, _ in page = 1 }
        .onChange(of: size) { _, _ in page = 1 }
        .onChange(of: descendants) { _, _ in page = 1 }
        .refreshable { await reload() }
        .busyOverlay(loading)
        .sheet(item: $editRoom) { record in NameEditor(record, onSaved: reload) }
        .sheet(item: $editContainer) { request in ContainerEditor(request, containers: data?.containers ?? [], onSaved: reload) }
        .sheet(item: $moveContainer, onDismiss: finishMove) { target in
            MoveEditor(target: target) {
                if target.id == selected { returnAfterMove = true } else { await reload() }
            }
        }
        .sheet(isPresented: $newItem) { ItemEditor(draft: ItemDraft(room: id, container: selected), onSaved: reload) }
        .confirmationDialog("删除容器", isPresented: Binding(
            get: { removeContainer != nil }, set: { if !$0 { removeContainer = nil } }
        ), titleVisibility: .visible, presenting: removeContainer) { node in
            Button("删除", role: .destructive) {
                Task {
                    do {
                        try await api.mutate("containers/\(node.id)", method: "DELETE")
                        if node.id == selected { dismiss() } else { await reload() }
                    } catch { api.report(error) }
                }
            }
        } message: { Text("确认删除「\($0.displayName)」？只能删除空容器。") }
        .confirmationDialog("删除房间", isPresented: $removeRoom, titleVisibility: .visible) {
            Button("删除", role: .destructive) {
                Task {
                    do {
                        try await api.mutate("rooms/\(id)", method: "DELETE")
                        dismiss()
                    } catch { api.report(error) }
                }
            }
        } message: { Text("只能删除空房间。") }
    }

    private func containersSection(_ data: RoomTree) -> some View {
        let children = data.containers.filter { $0.parentId == selected }
        return Section(selected == nil ? "容器" : "子容器") {
            ForEach(children) { node in
                NavigationLink(value: Route.room(id, node.id)) {
                    HStack(spacing: 12) {
                        TintIcon(name: "archivebox")
                        VStack(alignment: .leading, spacing: 4) {
                            Text(node.displayName).font(.subheadline.weight(.semibold))
                            if let count = node.itemCount {
                                Text("\(count) 件物品").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .contextMenu {
                    if api.isAdmin {
                      Button("新增子容器", systemImage: "plus") {
                        editContainer = ContainerEditRequest(roomId: id, parentId: node.id)
                    }
                      containerActions(node)
                    }
                }
            }
            if api.isAdmin && children.isEmpty {
                Button("新增容器", systemImage: "plus") {
                    editContainer = ContainerEditRequest(roomId: id, parentId: selected)
                }
            }
        }
    }

    @ViewBuilder private func containerActions(_ node: Container) -> some View {
        Button("编辑容器", systemImage: "pencil") {
            editContainer = ContainerEditRequest(roomId: id, container: node)
        }
        Button("移动容器", systemImage: "arrow.right.circle") { moveContainer = .container(node) }
        Button("删除容器", systemImage: "trash", role: .destructive) { removeContainer = node }
    }

    private func finishMove() {
        guard returnAfterMove else { return }
        returnAfterMove = false
        dismiss()
    }

    private var itemSection: some View {
        Section {
            if selected != nil { Toggle("包含子容器", isOn: $descendants) }
            if let result {
                ForEach(result.items) { item in NavigationLink(value: Route.item(item.id)) { ItemRow(item: item) } }
                if result.items.isEmpty { Text("暂无物品").foregroundStyle(.secondary) }
                PageControls(page: $page, pageSize: $size, total: result.total)
            }
            Button("在这里新增物品", systemImage: "plus") { newItem = true }
        } header: {
            Text("物品")
        }
    }

    private func loadTree() async {
        loading = true
        defer { loading = false }
        do {
            let fresh: RoomTree = try await api.get("rooms/\(id)/tree")
            data = fresh
            if let selected, !fresh.containers.contains(where: { $0.id == selected }) {
                self.selected = nil
            }
        } catch { api.report(error) }
    }

    private func loadItems(debounce: Bool = false) async {
        let requested = parameters
        do {
            if debounce { try await Task.sleep(for: .milliseconds(230)) }
            let items: Page<Item> = try await api.get("items", query: requested)
            guard !Task.isCancelled, requested == parameters else { return }
            let lastPage = max(1, (items.total + size - 1) / size)
            if page > lastPage { page = lastPage; return }
            result = items
        } catch {
            if !Task.isCancelled, requested == parameters { api.report(error) }
        }
    }

    private func reload() async {
        await loadTree()
        await loadItems()
    }
}
