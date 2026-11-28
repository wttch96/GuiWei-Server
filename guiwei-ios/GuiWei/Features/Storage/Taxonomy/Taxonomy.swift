import Foundation

struct Taxonomy: Decodable, Identifiable {
    let id: Int
    let name: String
    let color: String
    let description: String?
    let sortOrder: Int?
    let itemCount: Int?
}
