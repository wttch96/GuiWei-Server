import SwiftUI

struct ItemDetailView: View {
    @Environment(GuiWeiAPI.self) private var api
    @Environment(\.dismiss) private var dismiss
    let id: Int
    @State private var item: Item?
    @State private var busy = true
    @State private var edit = false
    @State private var move = false
    @State private var confirmDelete = false

    var body: some View {
        List {
            if let item {
                Section {
                    ItemRow(item: item)
                    if !item.description.isEmpty { Text(item.description).textSelection(.enabled) }
                    if !item.aiSummary.isEmpty && item.aiSummary != item.description {
                        LabeledContent("AI 摘要", value: item.aiSummary)
                    }
                }
                Section {
                    Button("移动物品", systemImage: "arrow.right.circle") { move = true }
                }
                Section("基本信息") {
                    LabeledContent("位置", value: item.locationPath)
                    LabeledContent("数量", value: "\(item.quantity) \(item.unit)")
                    LabeledContent("分类", value: item.category?.name ?? "未分类")
                    LabeledContent("标签", value: item.tags.map(\.name).joined(separator: "、"))
                    if !item.colorFamily.isEmpty { LabeledContent("色系", value: item.colorFamily) }
                    LabeledContent("最近更新", value: displayDate(item.updatedAt))
                }
                if ![item.purchaseDate, item.productionDate, item.validPeriod, item.expiryDate].allSatisfy(\.isEmpty) {
                    Section("日期与保质期") {
                        if !item.purchaseDate.isEmpty { LabeledContent("购买日期", value: item.purchaseDate) }
                        if !item.productionDate.isEmpty { LabeledContent("生产日期", value: item.productionDate) }
                        if !item.validPeriod.isEmpty { LabeledContent("有效期", value: item.validPeriod) }
                        if !item.expiryDate.isEmpty { LabeledContent("过期时间", value: item.expiryDate) }
                    }
                }
                if let photos = item.photos, !photos.isEmpty {
                    Section("物品照片") {
                        ForEach(photos) { photo in
                            NavigationLink {
                                PhotoPreview(photo: photo)
                            } label: {
                                HStack {
                                    PhotoTile(photo: photo).frame(width: 46, height: 46).clipShape(.rect(cornerRadius: 8))
                                    Text(photo.name).lineLimit(1)
                                    if photo.isPrimary { StatusPill(title: "主图") }
                                }
                            }
                        }
                    }
                }
            } else if !busy {
                Button("重试", systemImage: "arrow.clockwise") { Task { await load() } }
            }
        }
        .navigationTitle(item?.name ?? "物品详情")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if item != nil {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button("编辑") { edit = true }
                    if api.isAdmin {
                      Menu("更多操作", systemImage: "ellipsis.circle") {
                        Button("删除物品", systemImage: "trash", role: .destructive) {
                            confirmDelete = true
                        }
                      }
                    }
                }
            }
        }
        .task(id: id) { await load() }
        .refreshable { await load() }
        .busyOverlay(busy)
        .sheet(isPresented: $edit) { if let item { ItemEditor(item: item) { await load() } } }
        .sheet(isPresented: $move) { if let item {
            MoveEditor(target: .item(item)) { await load() }
        } }
        .confirmationDialog("删除物品", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("删除", role: .destructive, action: delete)
        } message: { Text("「\(item?.name ?? "")」及其关联照片将从服务器删除。") }
    }

    private func load() async {
        busy = true
        defer { busy = false }
        do { item = try await api.get("items/\(id)") } catch { api.report(error) }
    }

    private func delete() {
        busy = true
        Task {
            defer { busy = false }
            do {
                try await api.mutate("items/\(id)", method: "DELETE")
                dismiss()
            } catch { api.report(error) }
        }
    }
}
