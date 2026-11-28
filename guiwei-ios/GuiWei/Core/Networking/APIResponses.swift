import Foundation

struct EmptyResult: Decodable {}

struct Page<Row: Decodable>: Decodable {
    let items: [Row]
    let total: Int
    let page: Int
    let pageSize: Int
    let summary: PhotoSummary?
}
