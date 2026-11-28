import Foundation

struct Room: Decodable, Identifiable {
    let id: Int
    let name: String
    let description: String
    let color: String
    let sortOrder: Int
    let itemCount: Int?
    let containerCount: Int?
}

struct Container: Decodable, Identifiable {
    let id: Int
    let roomId: Int
    let parentId: Int?
    let name: String
    let nickname: String
    let displayName: String
    let code: String
    let description: String
    let sortOrder: Int
    let itemCount: Int?
    let children: [Container]?
    let path: String?

    static func path(for container: Container, in containers: [Container]) -> String {
        let lookup = Dictionary(uniqueKeysWithValues: containers.map { ($0.id, $0) })
        var names = [container.displayName]
        var current = container.parentId
        var seen: Set<Int> = [container.id]
        while let id = current, seen.insert(id).inserted, let parent = lookup[id] {
            names.insert(parent.displayName, at: 0)
            current = parent.parentId
        }
        return names.joined(separator: " / ")
    }
}

struct RoomTree: Decodable {
    let room: Room
    let tree: [Container]
    let containers: [Container]
}
