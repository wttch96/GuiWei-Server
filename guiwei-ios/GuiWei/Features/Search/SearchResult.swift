import Foundation

struct SearchResult: Decodable {
    let rooms: [Room]
    let containers: [Container]
    let items: [Item]
    let categories: [Taxonomy]
    let tags: [Taxonomy]
}
