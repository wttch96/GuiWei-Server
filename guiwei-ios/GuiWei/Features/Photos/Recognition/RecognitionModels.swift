import Foundation

struct Suggestion: Decodable {
    let name: String
    let description: String
    let quantity: Int
    let category: String?
    let tags: [String]?
    let colorFamily: String?
    let locationHint: String?
    let confidence: Double?
}

struct SimilarItem: Decodable, Identifiable {
    let id: Int
    let name: String
    let locationPath: String
    let primaryPhoto: Photo?
    let similarity: Double?
    let matchReasons: [String]?
}

struct AnalysisResult: Decodable {
    let photo: Photo
    let suggestion: Suggestion
    let similarItems: [SimilarItem]
}

struct SimilarResult: Decodable { let items: [SimilarItem] }

struct Detection: Decodable, Identifiable {
    let label: String
    let labelZh: String?
    let confidence: Double
    let photo: Photo
    let analysisPhoto: Photo?
    var id: Int { photo.id }
}

struct DetectionResult: Decodable { let detections: [Detection] }

struct BatchResult: Decodable {
    struct Success: Decodable {
        let index: Int
        let item: Item
    }

    struct Failure: Decodable {
        let index: Int
        let name: String
        let message: String
    }
    let created: [Success]
    let failed: [Failure]
}
