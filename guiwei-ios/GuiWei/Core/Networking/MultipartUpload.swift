import Foundation

extension GuiWeiAPI {
    func uploadFile<Value: Decodable>(
        _ path: String, data: Data, filename: String, contentType: String,
        fields: [String: String] = [:], timeout: TimeInterval = 120
    ) async throws -> Value {
        try await perform(multipartRequest(path, data: data, filename: filename,
                                           contentType: contentType, fields: fields, timeout: timeout))
    }

    func multipartRequest(
        _ path: String, data: Data, filename: String, contentType: String,
        fields: [String: String], timeout: TimeInterval
    ) async throws -> URLRequest {
        let boundary = UUID().uuidString
        var body = Data()
        for (name, value) in fields {
            body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n".utf8))
        }
        body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"\(filename)\"\r\nContent-Type: \(contentType)\r\n\r\n".utf8))
        body.append(data)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))
        var upload = try await request(path, method: "POST", body: body, timeout: timeout)
        upload.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        return upload
    }
}
