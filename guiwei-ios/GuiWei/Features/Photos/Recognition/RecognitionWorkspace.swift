import Foundation
import Observation

struct RecognitionDraft: Identifiable {
    let id = UUID()
    let item: ItemDraft
}

struct PendingMove: Identifiable {
    var id: Int { item.id }
    let item: SimilarItem
    let room: Room
    let container: Container?
}

@Observable final class RecognitionWorkspace {
    private let api: GuiWeiAPI
    private(set) var choices = InventoryChoices()
    private(set) var status: AIStatus?
    private(set) var recent: [Photo] = []
    var batch: [Photo] = []
    private(set) var photo: Photo?
    private(set) var suggestion: Suggestion?
    private(set) var similar: [SimilarItem] = []
    private(set) var similarChecked = false
    var selectedMatch: SimilarItem?
    private(set) var saved: Item?
    private(set) var draft = ItemDraft()
    var editor: RecognitionDraft?
    var command = ""
    var pendingMove: PendingMove?
    private(set) var uploadWork = false
    private(set) var working = false
    var deletePhoto = false
    var detection = false

    init(api: GuiWeiAPI) {
        self.api = api
    }

    func load() async {
        async let settings: AIStatus? = try? api.get("ai/status")
        async let inventory: InventoryChoices = InventoryChoices.load(using: api)
        await loadRecent()
        status = await settings
        do { choices = try await inventory } catch { api.report(error) }
    }

    private func loadRecent() async {
        guard api.isAdmin else { return }
        do {
            let response: Page<Photo> = try await api.get("photos", query: ["page_size": "12"])
            recent = response.items
        } catch { api.report(error) }
    }

    func upload(_ images: [Data], multi: Bool) async {
        uploadWork = true
        defer { uploadWork = false }
        var uploaded: [Photo] = []
        for image in images {
            do {
                let multiObjectSource = multi || images.count > 1
                guard let jpeg = PhotoInput.jpeg(image, compress: !multiObjectSource) else {
                    throw APIError(message: "无法处理这张照片")
                }
                uploaded.append(try await api.upload(jpeg))
            } catch { api.report(error) }
        }
        guard let newest = uploaded.last else { return }
        if photo?.itemId != nil || saved != nil { batch = [] }
        batch += uploaded
        await select(newest)
        await loadRecent()
        if multi, status?.detection?.installed == true {
            detection = true
        } else if !multi, status?.vision?.configured == true {
            await analyze(newest)
        } else if multi {
            api.alert = "后端未配置多物品检测，原图已上传"
        }
    }

    func select(_ selected: Photo) async {
        working = true
        defer { working = false }
        resetDetails()
        photo = selected
        if selected.hasAiResult == true {
            do {
                let detail: Photo = try await api.get("photos/\(selected.id)")
                photo = detail
                suggestion = detail.aiResult
                if let suggestion { choices.apply(suggestion, to: &draft) }
                await loadSimilar(selected.id)
            } catch { api.report(error) }
        }
    }

    func analyze(_ selected: Photo) async {
        working = true
        defer { working = false }
        do {
            let result: AnalysisResult = try await api.send("photos/\(selected.id)/analyze", body: [:], timeout: 180)
            photo = result.photo
            suggestion = result.suggestion
            similar = result.similarItems
            similarChecked = true
            selectedMatch = nil
            choices.apply(result.suggestion, to: &draft)
            if let index = recent.firstIndex(where: { $0.id == selected.id }) { recent[index] = result.photo }
        } catch { api.report(error) }
    }

    func loadSimilar(_ id: Int) async {
        do {
            let response: SimilarResult = try await api.send("photos/\(id)/similar", body: [:])
            if photo?.id == id {
                similar = response.items
                similarChecked = true
            }
        } catch { api.report(error) }
    }

    func runCommand() {
        let sentence = command.filter { !$0.isWhitespace }
        let namedRoom = choices.rooms.filter { !$0.name.isEmpty && sentence.contains($0.name) }
            .max { $0.name.count < $1.name.count }
        let candidates = namedRoom.map { choices.containers(in: $0.id) } ?? choices.containers
        let match = candidates.flatMap { container in
            [container.name, container.nickname, container.displayName]
                .filter { $0.count > 1 && sentence.contains($0) }
                .map { (container: container, length: $0.count) }
        }.max { $0.length < $1.length }?.container
        let inferredRoom = match.flatMap { container in choices.rooms.first(where: { $0.id == container.roomId }) }
        guard let room = namedRoom ?? inferredRoom else {
            api.alert = "请在指令里带上房间或容器名称"
            return
        }
        if let selectedMatch {
            pendingMove = PendingMove(item: selectedMatch, room: room, container: match)
        } else if saved != nil || photo?.itemId != nil {
            api.alert = "照片已关联物品。可在物品详情里移动，或先选择相似物品"
        } else {
            draft.room = room.id
            draft.container = match?.id
            let prepared = preparedDraft()
            if prepared.isValid {
                Task { await saveFromCommand(prepared) }
            } else {
                editor = RecognitionDraft(item: prepared)
            }
        }
    }

    private func saveFromCommand(_ prepared: ItemDraft) async {
        working = true
        defer { working = false }
        do {
            saved = try await api.send("items", body: prepared.payload)
            await updateAfterSave()
        } catch { api.report(error) }
    }

    func moveExisting(_ pending: PendingMove) async {
        working = true
        defer { working = false }
        do {
            try await api.mutate("items/\(pending.item.id)/move", body: [
                "room_id": pending.room.id, "container_id": pending.container?.id as Any? ?? NSNull()
            ])
            api.alert = "已移动「\(pending.item.name)」"
            selectedMatch = nil
            command = ""
            if let id = photo?.id { await loadSimilar(id) }
        } catch { api.report(error) }
    }

    func preparedDraft() -> ItemDraft {
        var prepared = draft
        if let photo {
            prepared.photos = [photo] + batch.filter { $0.id != photo.id && $0.itemId == nil }
        }
        return prepared
    }

    func updateAfterSave() async {
        guard let id = photo?.id else { return }
        do {
            let updated: Photo = try await api.get("photos/\(id)")
            photo = updated
            if let itemId = updated.itemId { saved = try await api.get("items/\(itemId)") }
            batch = [updated]
            command = ""
            await loadRecent()
        } catch { api.report(error) }
    }

    private func resetDetails() {
        suggestion = nil
        similar = []
        similarChecked = false
        selectedMatch = nil
        saved = nil
        command = ""
        draft = ItemDraft()
    }

    func reset() {
        photo = nil
        batch = []
        resetDetails()
    }

    func remove() async {
        guard let id = photo?.id else { return }
        do {
            try await api.mutate("photos/\(id)", method: "DELETE")
            batch.removeAll { $0.id == id }
            if let next = batch.first { await select(next) } else { reset() }
            await loadRecent()
        } catch { api.report(error) }
    }
}
