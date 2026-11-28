import Foundation

struct Photo: Decodable, Identifiable {
    let id: Int
    let itemId: Int?
    let itemName: String?
    let originalName: String
    let mimeType: String
    let size: Int
    let width: Int
    let height: Int
    let isPrimary: Bool
    let aiResult: Suggestion?
    let hasAiResult: Bool?
    let updatedAt: String?

    var name: String { originalName.isEmpty ? "photo-\(id).jpg" : originalName }
}

struct PhotoSummary: Decodable {
    let count: Int
    let size: Int
    let unattachedCount: Int
    let unattachedSize: Int
}
