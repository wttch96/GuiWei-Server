enum WorkspaceTab: Hashable {
    case home, storage, assistant, capture, account
}

enum Route: Hashable {
    case rooms
    case search
    case room(Int, Int? = nil)
    case item(Int)
    case filteredItems(category: Int? = nil, tag: Int? = nil)
    case photos
    case categories
    case tags
    case prompts
    case logs
}
