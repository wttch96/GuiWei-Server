enum WorkspaceTab: Hashable {
    case home, storage, capture, assistant, search
}

enum Route: Hashable {
    case rooms
    case room(Int, Int? = nil)
    case item(Int)
    case filteredItems(category: Int? = nil, tag: Int? = nil)
    case photos
    case account
    case categories
    case tags
    case prompts
    case logs
}
