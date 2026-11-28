import Foundation

extension GuiWeiAPI {
    func upload(_ image: Data, itemId: Int? = nil) async throws -> Photo {
        let fields = itemId.map { ["item_id": String($0)] } ?? [:]
        return try await uploadFile("photos", data: image, filename: "\(UUID().uuidString).jpg",
                                    contentType: "image/jpeg", fields: fields)
    }

    func photoData(_ photo: Photo, download: Bool = false) async throws -> Data {
        let file = try request("photos/\(photo.id)/file", query: download ? ["download": "1"] : [:])
        let (data, response) = try await response(for: file)
        guard (200..<300).contains(response.statusCode) else {
            throw APIError(message: "读取图片失败（HTTP \(response.statusCode)）")
        }
        return data
    }
}
