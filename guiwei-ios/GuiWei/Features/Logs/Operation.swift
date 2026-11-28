import Foundation

struct Operation: Decodable, Identifiable {
    let id: Int
    let action: String
    let entityType: String
    let entityId: Int?
    let detail: JSONValue?
    let source: String
    let createdAt: String?
}
