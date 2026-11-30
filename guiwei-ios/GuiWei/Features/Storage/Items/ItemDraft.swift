import Foundation

struct ItemDraft {
    var name = ""
    var description = ""
    var aiSummary = ""
    var quantity = 1
    var unit = "件"
    var status = "in_stock"
    private var originalStatus: String?
    var companyLocation: String?
    var remarkAtCompany = false
    var color = ""
    var purchaseDate = ""
    var productionDate = ""
    var validPeriod = ""
    var expiryDate = ""
    var room: Int?
    var container: Int?
    var category: Int?
    var categoryName = ""
    var tags: Set<Int> = []
    var tagNames = ""
    var photos: [Photo] = []

    init(room: Int? = nil, container: Int? = nil, photos: [Photo] = []) {
        self.room = room
        self.container = container
        self.photos = photos
    }

    init(_ item: Item) {
        name = item.name
        description = item.description
        aiSummary = item.aiSummary
        quantity = item.quantity
        unit = item.unit
        status = item.status
        originalStatus = item.status
        if item.status == Item.atCompany { companyLocation = item.locationPath }
        color = item.colorFamily
        purchaseDate = item.purchaseDate
        productionDate = item.productionDate
        validPeriod = item.validPeriod
        expiryDate = item.expiryDate
        room = item.roomId
        container = item.containerId
        category = item.categoryId
        tags = Set(item.tags.map(\.id))
        photos = item.photos ?? []
    }

    mutating func apply(_ suggestion: Suggestion) {
        name = suggestion.name
        description = suggestion.description
        aiSummary = suggestion.description
        quantity = suggestion.quantity
        color = suggestion.colorFamily ?? ""
        categoryName = suggestion.category ?? ""
        tagNames = (suggestion.tags ?? []).joined(separator: "，")
    }

    var isValid: Bool { room != nil && !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var payload: [String: Any] {
        let names = tagNames.split(whereSeparator: { ",，、\n".contains($0) })
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        var payload: [String: Any] = [
            "name": name, "description": description, "ai_summary": aiSummary, "quantity": quantity, "unit": unit,
            "color_family": color, "purchase_date": purchaseDate, "production_date": productionDate,
            "valid_period": validPeriod, "expiry_date": expiryDate, "room_id": room as Any? ?? NSNull(),
            "container_id": container as Any? ?? NSNull(), "tag_ids": tags.sorted(), "tag_names": names,
            "photo_ids": photos.map(\.id),
        ]
        if status != originalStatus { payload["status"] = status }
        if status == Item.atCompany, companyLocation != nil, remarkAtCompany {
            payload["remark_at_company"] = true
        }
        if category == nil, !categoryName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            payload["category_name"] = categoryName
        } else {
            payload["category_id"] = category as Any? ?? NSNull()
        }
        return payload
    }
}
