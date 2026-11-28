import Foundation

struct AIStatus: Decodable {
    struct Capability: Decodable {
        let configured: Bool?
        let installed: Bool?
    }
    struct SpeechCapability: Decodable {
        let installed: Bool
        let maxSeconds: Int
    }
    let chatConfigured: Bool
    let model: String
    let vision: Capability?
    let detection: Capability?
    let speech: SpeechCapability?
}
