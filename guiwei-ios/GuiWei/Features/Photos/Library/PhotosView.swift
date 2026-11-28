import SwiftUI

struct PhotosView: View {
    @Environment(\.guiWeiPalette) private var palette
    @Environment(GuiWeiAPI.self) private var api
    @State private var query = ""
    @State private var status = "all"
    @State private var sort = "newest"
    @State private var page = 1
    @State private var size = 24
    @State private var data: Page<Photo>?
    @State private var selection: Set<Int> = []
    @State private var selecting = false
    @State private var busy = true
    @State private var deleting: [Int] = []

    private var parameters: [String: String] {
        ["q": query, "status": status, "sort": sort, "page": String(page), "page_size": String(size)]
    }

    var body: some View {
        List {
            if let summary = data?.summary { summarySection(summary) }
            if let data {
                if selecting {
                    Section {
                        Button(selection.count == data.items.count ? "取消全选" : "全选本页", systemImage: "checkmark.circle") {
                            selection = selection.count == data.items.count ? [] : Set(data.items.map(\.id))
                        }
                        .disabled(data.items.isEmpty)
                        Button("删除选中的 \(selection.count) 张图片", systemImage: "trash", role: .destructive) {
                            deleting = selection.sorted()
                        }
                        .disabled(selection.isEmpty)
                    }
                }
                Section("上传记录") {
                    if data.items.isEmpty { ContentUnavailableView("暂无图片", systemImage: "photo.on.rectangle") }
                    ForEach(data.items) { photo in
                        if selecting {
                            Button { toggle(photo.id) } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: selection.contains(photo.id) ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(palette.accent)
                                    photoRow(photo)
                                }
                                .foregroundStyle(.primary)
                            }
                        } else {
                            NavigationLink {
                                PhotoPreview(photo: photo, showAssociation: true)
                            } label: {
                                photoRow(photo)
                            }
                            .swipeActions(allowsFullSwipe: false) {
                                Button("删除", systemImage: "trash", role: .destructive) { deleting = [photo.id] }
                            }
                            .contextMenu {
                                Button("删除图片", systemImage: "trash", role: .destructive) { deleting = [photo.id] }
                            }
                        }
                    }
                    PageControls(page: $page, pageSize: $size, total: data.total, sizes: [12, 24, 48, 96])
                }
            }
        }
        .searchable(text: $query, prompt: "按文件名搜索")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(selecting ? "完成" : "选择", systemImage: selecting ? "checkmark" : "checkmark.circle") {
                    selecting.toggle()
                    selection = []
                }
            }
            ToolbarItem(placement: .secondaryAction) {
                Menu("筛选与排序", systemImage: "line.3.horizontal.decrease") {
                    Picker("关联状态", selection: $status) {
                        Text("全部").tag("all")
                        Text("已关联物品").tag("attached")
                        Text("未关联").tag("unattached")
                    }
                    Picker("排序", selection: $sort) {
                        Text("最新上传").tag("newest")
                        Text("最早上传").tag("oldest")
                        Text("体积从大到小").tag("largest")
                        Text("体积从小到大").tag("smallest")
                    }
                    Button("重置") { query = ""; status = "all"; sort = "newest" }
                }
            }
        }
        .onChange(of: query) { _, _ in page = 1 }
        .onChange(of: status) { _, _ in page = 1 }
        .onChange(of: sort) { _, _ in page = 1 }
        .onChange(of: size) { _, _ in page = 1 }
        .task(id: parameters) { await load(debounce: true) }
        .refreshable { await load() }
        .busyOverlay(busy)
        .confirmationDialog("删除图片", isPresented: Binding(
            get: { !deleting.isEmpty }, set: { if !$0 { deleting = [] } }
        ), titleVisibility: .visible, presenting: deleting) { ids in
            Button("删除 \(ids.count) 张", role: .destructive) { Task { await delete(ids) } }
        } message: { _ in Text("删除后，图片文件也会从服务器移除。") }
    }

    private func summarySection(_ summary: PhotoSummary) -> some View {
        Section("存储概览") {
            LabeledContent("图片总数", value: "\(summary.count) 张")
            LabeledContent("占用空间", value: fileSize(summary.size))
            LabeledContent("未关联物品", value: "\(summary.unattachedCount) 张 · \(fileSize(summary.unattachedSize))")
        }
    }

    private func photoRow(_ photo: Photo) -> some View {
        HStack(spacing: 12) {
            PhotoTile(photo: photo).frame(width: 58, height: 58).clipShape(.rect(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 4) {
                Text(photo.name).font(.subheadline.weight(.medium)).lineLimit(1)
                Text("\(photo.width) × \(photo.height) · \(fileSize(photo.size))")
                    .font(.caption).foregroundStyle(.secondary)
                Text(photo.itemName ?? (photo.itemId.map { "物品 #\($0)" } ?? "未关联"))
                    .font(.caption).foregroundStyle(photo.itemId == nil ? Color.secondary : palette.accent)
            }
        }
    }

    private func fileSize(_ size: Int) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)
    }

    private func load(debounce: Bool = false) async {
        let requested = parameters
        do {
            if debounce { try await Task.sleep(for: .milliseconds(230)) }
            busy = true
            let fresh: Page<Photo> = try await api.get("photos", query: requested)
            guard !Task.isCancelled, requested == parameters else { return }
            let last = max(1, (fresh.total + size - 1) / size)
            if page > last { page = last; return }
            data = fresh
            selection.formIntersection(fresh.items.map(\.id))
            busy = false
        } catch {
            guard !Task.isCancelled, requested == parameters else { return }
            busy = false
            api.report(error)
        }
    }

    private func toggle(_ id: Int) {
        if selection.contains(id) { selection.remove(id) } else { selection.insert(id) }
    }

    private func delete(_ ids: [Int]) async {
        do {
            if ids.count == 1, let id = ids.first {
                try await api.mutate("photos/\(id)", method: "DELETE")
            } else {
                try await api.mutate("photos/batch-delete", body: ["ids": ids])
            }
            selection.subtract(ids)
            await load()
        } catch { api.report(error) }
    }
}
