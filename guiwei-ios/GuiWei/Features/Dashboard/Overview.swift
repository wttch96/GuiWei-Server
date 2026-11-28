import Foundation

struct Overview: Decodable {
    struct RoomCount: Decodable, Identifiable {
        let id: Int
        let name: String
        let color: String
        let count: Int
    }
    let counts: [String: Int]
    let quantityTotal: Int
    let itemsByRoom: [RoomCount]
    let recentItems: [Item]
}
