import Foundation

struct ChatTurn: Identifiable {
    let id = UUID()
    let role: String
    var content: String
    var stage: String?
    var error: String?
    var trace: [ChatTrace] = []
    var cards: [ChatCard] = []
    var usage: TokenUsage?

    init(_ message: ChatMessage) {
        role = message.role
        content = message.content
        trace = message.toolTrace ?? []
        cards = message.cards ?? []
        usage = message.usage
    }

    init(role: String, content: String, trace: [ChatTrace] = [], cards: [ChatCard] = [], usage: TokenUsage? = nil) {
        self.role = role
        self.content = content
        self.trace = trace
        self.cards = cards
        self.usage = usage
    }
}
