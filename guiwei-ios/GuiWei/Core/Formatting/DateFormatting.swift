import Foundation

func displayDate(_ value: String?) -> String {
    guard let value, !value.isEmpty else { return "—" }
    let parser = ISO8601DateFormatter()
    parser.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    if let date = parser.date(from: value) { return date.formatted(date: .numeric, time: .shortened) }
    parser.formatOptions = [.withInternetDateTime]
    return parser.date(from: value)?.formatted(date: .numeric, time: .shortened) ?? value
}
