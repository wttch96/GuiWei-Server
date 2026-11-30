import Foundation

extension GuiWeiAPI {
    func upload(_ image: Data, itemId: Int? = nil) async throws -> Photo {
        let fields = itemId.map { ["item_id": String($0)] } ?? [:]
        return try await uploadFile("photos", data: image, filename: "\(UUID().uuidString).jpg",
                                    contentType: "image/jpeg", fields: fields)
    }

    func photoData(_ photo: Photo, download: Bool = false, publicMaxPixels: Int = 100) async throws -> Data {
        let file = try await request("photos/\(photo.id)/file", query: download ? ["download": "1"] : [:])
        let publicHost = URL(string: GuiWeiServer.publicHTTPS.address)?.host
        let (data, httpResponse) = try await response(for: file) { outbound in
            guard !download, let url = outbound.url, url.host == publicHost,
                  var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
                return outbound
            }
            components.queryItems = (components.queryItems ?? []) + [
                URLQueryItem(name: "max_px", value: String(publicMaxPixels))
            ]
            var preview = outbound
            preview.url = components.url
            return preview
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            throw APIError(message: "读取图片失败（HTTP \(httpResponse.statusCode)）")
        }
        return data
    }
}
