import Foundation

struct LoginResult: Decodable {
    struct Admin: Decodable { let username: String }
    let token: String
    let admin: Admin
}
