import Foundation

struct AIBalance: Decodable {
    let configured: Bool
    let currency: String?
    let total: String?
    let error: String?
}
