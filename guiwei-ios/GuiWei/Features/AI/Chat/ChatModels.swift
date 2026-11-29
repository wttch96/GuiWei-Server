import Foundation

struct TokenUsage: Decodable {
    let inputTokens: Int
    let outputTokens: Int
    let totalTokens: Int
    let llmCalls: Int?
}

struct ChatCard: Decodable, Identifiable {
    let id: Int
    let name: String
    let description: String
    let locationPath: String
    let category: String?
    let tags: [String]
    let quantity: Int
    let unit: String
    let status: String
    let primaryPhoto: Photo?
}

struct ChatTrace: Decodable {
    let tool: String
    let step: Int?
    let args: JSONValue?
    let result: JSONValue?
    let usage: TokenUsage?
}

struct ChatSession: Decodable, Identifiable {
    let sessionId: String
    let title: String
    let messageCount: Int
    let updatedAt: String?
    let usage: TokenUsage
    var id: String { sessionId }
}

struct ChatMessage: Decodable, Identifiable {
    let id: Int
    let role: String
    let content: String
    let toolTrace: [ChatTrace]?
    let cards: [ChatCard]?
    let usage: TokenUsage?
}

struct ChatReply: Decodable {
    let reply: String
    let sessionId: String
    let toolCalls: [ChatTrace]
    let cards: [ChatCard]
    let usage: TokenUsage
    let sessionUsage: TokenUsage
}

struct ChatStreamEvent: Decodable {
    enum Kind: String, Decodable {
        case sent, parsing, parsed, thinking, working, delta, done, error
        case parseFailed = "parse_failed"
    }

    let type: Kind
    let sessionId: String?
    let text: String?
    let message: String?
    let chat: ChatReply?
}

struct ChatTool: Decodable, Identifiable {
    let name: String
    let description: String
    let parameters: JSONValue
    var id: String { name }
}
