import Foundation

struct Prompt: Decodable, Identifiable {
    let key: String
    let title: String
    let description: String
    let hint: String
    let content: String
    let defaultContent: String
    let isCustom: Bool
    let maxLength: Int
    let updatedAt: String?
    var id: String { key }
}
