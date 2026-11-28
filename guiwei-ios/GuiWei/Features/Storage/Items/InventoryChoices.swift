import Foundation

struct InventoryChoices {
    var rooms: [Room] = []
    var containers: [Container] = []
    var categories: [Taxonomy] = []
    var tags: [Taxonomy] = []

    static func load(using api: GuiWeiAPI) async throws -> Self {
        async let rooms: [Room] = api.get("rooms")
        async let containers: [Container] = api.get("containers")
        async let categories: [Taxonomy] = api.get("categories")
        async let tags: [Taxonomy] = api.get("tags")
        return try await Self(rooms: rooms, containers: containers, categories: categories, tags: tags)
    }

    func containers(in room: Int?) -> [Container] { containers.filter { $0.roomId == room } }

    func apply(_ suggestion: Suggestion, to draft: inout ItemDraft) {
        draft.apply(suggestion)
        draft.category = categories.first { $0.name == suggestion.category }?.id
        let components = (suggestion.locationHint ?? "").split(whereSeparator: { "/／>＞→".contains($0) })
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard let roomName = components.first, let room = rooms.first(where: { $0.name == roomName }) else { return }
        draft.room = room.id
        draft.container = nil
        for name in components.dropFirst() {
            guard let match = containers.first(where: {
                $0.roomId == room.id && $0.parentId == draft.container &&
                [$0.name, $0.displayName, $0.nickname].contains(name)
            }) else { break }
            draft.container = match.id
        }
    }
}
