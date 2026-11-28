import Foundation

struct ItemFilter: Equatable {
    var query = ""
    var room: Int?
    var category: Int?
    var tag: Int?
    var status = ""
    var color = ""
    var sort = "updated_at"
    var order = "desc"

    var hasFilters: Bool { self != ItemFilter(query: query) }

    var parameters: [String: String] {
        var values = ["q": query, "status": status, "color_family": color, "sort": sort, "order": order]
        if let room { values["room_id"] = String(room) }
        if let category { values["category_id"] = String(category) }
        if let tag { values["tag_id"] = String(tag) }
        return values
    }
}
