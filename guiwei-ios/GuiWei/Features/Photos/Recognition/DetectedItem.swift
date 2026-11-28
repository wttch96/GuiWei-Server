import Foundation

struct DetectedItem: Identifiable {
    let detection: Detection
    var name: String
    var description = ""
    var category = ""
    var tags = ""
    var color = ""
    var quantity = 1
    var selected = true
    var saved: Item?
    var error: String?
    var id: Int { detection.id }

    init(_ detection: Detection) {
        self.detection = detection
        self.name = detection.labelZh ?? detection.label
    }

    mutating func apply(_ suggestion: Suggestion) {
        if !suggestion.name.isEmpty { name = suggestion.name }
        description = suggestion.description
        category = suggestion.category ?? ""
        tags = (suggestion.tags ?? []).joined(separator: "，")
        color = suggestion.colorFamily ?? ""
        quantity = suggestion.quantity
    }

    func payload(room: Int, container: Int?) -> [String: Any] {
        var draft = ItemDraft(room: room, container: container, photos: [detection.photo])
        draft.name = name
        draft.description = description
        draft.aiSummary = description
        draft.categoryName = category
        draft.tagNames = tags
        draft.color = color
        draft.quantity = quantity
        return draft.payload
    }
}
