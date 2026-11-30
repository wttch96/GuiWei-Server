import SwiftUI
import UIKit

struct LocationIconOption: Identifiable {
    let id: String
    let title: String
    let symbol: String
    let fallback: String

    var availableSymbol: String {
        UIImage(systemName: symbol) == nil ? fallback : symbol
    }

    static func symbol(for key: String?, fallback: String) -> String {
        options.first { $0.id == key }?.availableSymbol ?? fallback
    }

    static let options: [Self] = [
        .init(id: "home", title: "房屋", symbol: "house", fallback: "house"),
        .init(id: "toilet", title: "卫生间 / 马桶", symbol: "toilet", fallback: "drop"),
        .init(id: "kitchen", title: "厨房", symbol: "stove", fallback: "fork.knife"),
        .init(id: "living", title: "客厅", symbol: "sofa", fallback: "tv"),
        .init(id: "bedroom", title: "卧室", symbol: "bed.double", fallback: "house"),
        .init(id: "dining", title: "餐厅", symbol: "fork.knife", fallback: "house"),
        .init(id: "study", title: "书房", symbol: "deskclock", fallback: "book"),
        .init(id: "laundry", title: "洗衣房", symbol: "washer", fallback: "drop"),
        .init(id: "balcony", title: "阳台", symbol: "sun.max", fallback: "house"),
        .init(id: "garage", title: "车库", symbol: "car", fallback: "house"),
        .init(id: "entry", title: "门厅", symbol: "door.left.hand.open", fallback: "house"),
        .init(id: "box", title: "收纳盒", symbol: "shippingbox", fallback: "archivebox"),
        .init(id: "drawer", title: "抽屉", symbol: "tray.2", fallback: "archivebox"),
        .init(id: "cabinet", title: "柜子", symbol: "cabinet", fallback: "archivebox"),
        .init(id: "wardrobe", title: "衣柜", symbol: "hanger", fallback: "tshirt"),
        .init(id: "books", title: "书架", symbol: "books.vertical", fallback: "book"),
        .init(id: "shoes", title: "鞋柜", symbol: "shoe", fallback: "archivebox"),
        .init(id: "fridge", title: "冰箱", symbol: "refrigerator", fallback: "snowflake"),
        .init(id: "shower", title: "淋浴", symbol: "shower", fallback: "drop"),
        .init(id: "bath", title: "浴缸", symbol: "bathtub", fallback: "drop"),
        .init(id: "washer", title: "洗衣机", symbol: "washer", fallback: "drop"),
        .init(id: "basket", title: "篮筐", symbol: "basket", fallback: "archivebox"),
        .init(id: "medicine", title: "药箱", symbol: "cross.case", fallback: "cross"),
        .init(id: "tools", title: "工具箱", symbol: "wrench.and.screwdriver", fallback: "wrench"),
        .init(id: "luggage", title: "行李箱", symbol: "suitcase", fallback: "bag"),
    ]
}

struct LocationIconPicker: View {
    @Binding var selection: String

    var body: some View {
        Picker("图标", selection: $selection) {
            Label("按名称自动选择", systemImage: "sparkles").tag("")
            ForEach(LocationIconOption.options) { icon in
                Label(icon.title, systemImage: icon.availableSymbol).tag(icon.id)
            }
        }
    }
}
