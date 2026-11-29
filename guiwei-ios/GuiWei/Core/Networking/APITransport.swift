import Foundation

private struct Envelope<Value: Decodable>: Decodable {
    let code: Int
    let message: String
    let data: Value?
}

private struct ResponseStatus: Decodable {
    let code: Int
    let message: String
}

private final class ServerRedirectDelegate: NSObject, URLSessionTaskDelegate {
    nonisolated func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        // Requests may carry both the administrator password and a bearer token.
        completionHandler(nil)
    }
}

struct APITransport {
    private let session = URLSession(configuration: .ephemeral, delegate: ServerRedirectDelegate(), delegateQueue: nil)
    private let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return decoder
    }()

    func request(
        address: String, path: String, method: String, query: [String: String], body: Data?,
        bearer: String?, timeout: TimeInterval
    ) throws -> URLRequest {
        guard var components = URLComponents(string: "\(address)/api/\(path)"),
              components.host != nil else {
            throw APIError(message: "服务器地址无效")
        }
        components.queryItems = query.isEmpty ? nil : query.sorted { $0.key < $1.key }.map {
            URLQueryItem(name: $0.key, value: $0.value)
        }
        // Flask treats an unescaped plus in a query parameter as a space.
        components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        guard let url = components.url else { throw APIError(message: "服务器地址无效") }
        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.httpMethod = method
        request.httpBody = body
        if body != nil { request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        if let bearer { request.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization") }
        return request
    }

    func response(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, rawResponse) = try await session.data(for: request)
        guard let response = rawResponse as? HTTPURLResponse else { throw APIError(message: "服务器响应无效") }
        return (data, response)
    }

    func stream(for request: URLRequest) async throws -> (URLSession.AsyncBytes, HTTPURLResponse) {
        let (bytes, rawResponse) = try await session.bytes(for: request)
        guard let response = rawResponse as? HTTPURLResponse else { throw APIError(message: "服务器响应无效") }
        return (bytes, response)
    }

    func decodeEvent<Event: Decodable>(_ line: String, as type: Event.Type) throws -> Event {
        try decoder.decode(type, from: Data(line.utf8))
    }

    func reroute(_ request: URLRequest, to address: String) throws -> URLRequest {
        guard let url = request.url,
              var components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let destination = URLComponents(string: address) else {
            throw APIError(message: "服务器地址无效")
        }
        components.scheme = destination.scheme
        components.host = destination.host
        components.port = destination.port
        guard let newURL = components.url else { throw APIError(message: "服务器地址无效") }
        var updated = request
        updated.url = newURL
        return updated
    }

    func decode<Value: Decodable>(_ data: Data, response: HTTPURLResponse) throws -> Value {
        let status = try? decoder.decode(ResponseStatus.self, from: data)
        guard (200..<300).contains(response.statusCode), status?.code == 0 else {
            throw APIError(message: status?.message ?? "服务器响应无效（HTTP \(response.statusCode)）", status: response.statusCode)
        }
        do {
            let envelope = try decoder.decode(Envelope<Value>.self, from: data)
            guard let value = envelope.data else { throw APIError(message: "服务器未返回数据") }
            return value
        } catch is DecodingError {
            throw APIError(message: "服务器返回的数据格式与当前版本不兼容")
        }
    }
}
