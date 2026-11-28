import SwiftUI

struct ItemEditor: View {
    @Environment(GuiWeiAPI.self) private var api
    @Environment(\.dismiss) private var dismiss
    let itemId: Int?
    let onSaved: () async -> Void
    @State private var draft: ItemDraft
    @State private var choices = InventoryChoices()
    @State private var busy = false
    @State private var uploading = false
    @State private var ready = false
    @State private var removePhoto: Photo?
    @State private var primary: Int?

    init(item: Item? = nil, draft: ItemDraft = ItemDraft(), onSaved: @escaping () async -> Void) {
        self.itemId = item?.id
        self.onSaved = onSaved
        _draft = State(initialValue: item.map { ItemDraft($0) } ?? draft)
        _primary = State(initialValue: item?.primaryPhoto?.id ?? draft.photos.first?.id)
    }

    var body: some View {
        EditorSheet(title: itemId == nil ? "新增物品" : "编辑物品", busy: busy || uploading,
                    disabled: !ready || !draft.isValid, save: save) {
            Form {
                ItemFields(draft: $draft, choices: choices)
                Section("物品照片") {
                    ForEach(draft.photos) { photo in
                        HStack(spacing: 12) {
                            NavigationLink {
                                PhotoPreview(photo: photo)
                            } label: {
                                HStack {
                                    PhotoTile(photo: photo).frame(width: 42, height: 42).clipShape(.rect(cornerRadius: 7))
                                    Text(photo.name).lineLimit(1)
                                }
                            }
                            if primary == photo.id { StatusPill(title: "主图") }
                            Menu("照片操作", systemImage: "ellipsis.circle") {
                                Button("设为主图", systemImage: "star") { primary = photo.id }
                                Button("删除照片", systemImage: "trash", role: .destructive) { removePhoto = photo }
                            }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.borderless)
                        }
                    }
                    PhotoButtons { images, _ in await upload(images) }
                }
                if !ready { Button("重新加载", systemImage: "arrow.clockwise") { Task { await prepare() } } }
            }
            .disabled(busy || uploading)
            .confirmationDialog("删除照片", isPresented: Binding(
                get: { removePhoto != nil }, set: { if !$0 { removePhoto = nil } }
            ), titleVisibility: .visible, presenting: removePhoto) { photo in
                Button("删除", role: .destructive) {
                    Task {
                        do {
                            try await api.mutate("photos/\(photo.id)", method: "DELETE")
                            draft.photos.removeAll { $0.id == photo.id }
                            if primary == photo.id { primary = draft.photos.first?.id }
                        } catch { api.report(error) }
                    }
                }
            } message: { Text("\($0.name) 将从服务器删除。") }
        }
        .task { await prepare() }
    }

    private func prepare() async {
        do {
            choices = try await InventoryChoices.load(using: api)
            ready = true
        } catch { api.report(error) }
    }

    private func upload(_ images: [Data]) async {
        uploading = true
        defer { uploading = false }
        for image in images {
            do {
                guard let data = PhotoInput.jpeg(image, compress: true) else { throw APIError(message: "无法处理这张照片") }
                let photo = try await api.upload(data)
                draft.photos.append(photo)
                if primary == nil { primary = photo.id }
            } catch { api.report(error) }
        }
    }

    private func save() {
        busy = true
        Task {
            defer { busy = false }
            do {
                if let primary, let index = draft.photos.firstIndex(where: { $0.id == primary }) {
                    let photo = draft.photos.remove(at: index)
                    draft.photos.insert(photo, at: 0)
                }
                let endpoint = itemId.map { "items/\($0)" } ?? "items"
                let saved: Item = try await api.send(endpoint, method: itemId == nil ? "POST" : "PUT", body: draft.payload)
                if let primary, saved.primaryPhoto?.id != primary {
                    // At this point the item already exists, so a recoverable photo error must not retry creation.
                    do { try await api.mutate("photos/\(primary)/primary") } catch { api.report(error) }
                }
                await onSaved()
                dismiss()
            } catch { api.report(error) }
        }
    }
}
