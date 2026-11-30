import Foundation

struct Item: Decodable, Identifiable {
    let id: Int
    let name: String
    let description: String
    let aiSummary: String
    let categoryId: Int?
    let category: Taxonomy?
    let roomId: Int
    let containerId: Int?
    let locationPath: String
    let quantity: Int
    let unit: String
    let status: String
    let statusLabel: String
    let colorFamily: String
    let purchaseDate: String
    let productionDate: String
    let validPeriod: String
    let expiryDate: String
    let tags: [Taxonomy]
    let primaryPhoto: Photo?
    let updatedAt: String?
    let photos: [Photo]?

    var isExpired: Bool {
        let today = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: .now)
        let date = String(format: "%04d-%02d-%02d", today.year ?? 0, today.month ?? 0, today.day ?? 0)
        return !expiryDate.isEmpty && expiryDate < date
    }

    static let atCompany = "at_company"

    static let statuses = [
        ("in_stock", "在库"), ("lent", "借出"), (atCompany, "在公司"), ("used_up", "用完"), ("discarded", "已丢弃"),
    ]
    static let colors = ["黑色", "白色", "灰色", "米色", "棕色", "红色", "橙色", "黄色", "绿色", "青色",
                         "蓝色", "紫色", "粉色", "彩色", "其他"]
}
