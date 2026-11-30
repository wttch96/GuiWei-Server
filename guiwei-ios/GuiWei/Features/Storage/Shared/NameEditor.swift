import SwiftUI

enum NameRecord: Identifiable {
    case room(Room?)
    case category(Taxonomy?)
    case tag(Taxonomy?)

    var recordID: Int? {
        switch self {
        case .room(let room): room?.id
        case .category(let row), .tag(let row): row?.id
        }
    }

    var id: String { "\(endpoint)-\(recordID ?? 0)" }

    var title: String {
        switch self {
        case .room: "房间"
        case .category: "分类"
        case .tag: "标签"
        }
    }

    var endpoint: String {
        switch self {
        case .room: "rooms"
        case .category: "categories"
        case .tag: "tags"
        }
    }

    var initialIcon: String {
        if case .room(let room) = self { return room?.icon ?? "" }
        return ""
    }

    var initialValues: (name: String, color: String, description: String, sort: Int) {
        switch self {
        case .room(let row): (row?.name ?? "", row?.color ?? "#2f7d6d", row?.description ?? "", row?.sortOrder ?? 0)
        case .category(let row): (row?.name ?? "", row?.color ?? "#5b8def", row?.description ?? "", row?.sortOrder ?? 0)
        case .tag(let row): (row?.name ?? "", row?.color ?? "#8b8b8b", "", 0)
        }
    }
}

struct NameEditor: View {
    @Environment(GuiWeiAPI.self) private var api
    @Environment(\.dismiss) private var dismiss
    let record: NameRecord
    let onSaved: () async -> Void
    @State private var name: String
    @State private var icon: String
    @State private var color: String
    @State private var description: String
    @State private var sort: Int
    @State private var busy = false

    init(_ record: NameRecord, onSaved: @escaping () async -> Void) {
        self.record = record
        self.onSaved = onSaved
        let initial = record.initialValues
        _name = State(initialValue: initial.name)
        _icon = State(initialValue: record.initialIcon)
        _color = State(initialValue: initial.color)
        _description = State(initialValue: initial.description)
        _sort = State(initialValue: initial.sort)
    }

    var body: some View {
        EditorSheet(title: "\(record.recordID == nil ? "新增" : "编辑")\(record.title)", busy: busy,
                    disabled: name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, save: save) {
            Form {
                TextField("\(record.title)名称", text: $name)
                if case .room = record { LocationIconPicker(selection: $icon) }
                ColorPicker("颜色", selection: Binding(get: { Color(guiWeiHex: color) }, set: { newColor in
                    var red: CGFloat = 0
                    var green: CGFloat = 0
                    var blue: CGFloat = 0
                    var alpha: CGFloat = 1
                    if UIColor(newColor).getRed(&red, green: &green, blue: &blue, alpha: &alpha) {
                        color = String(format: "#%02x%02x%02x", Int(red * 255), Int(green * 255), Int(blue * 255))
                    }
                }), supportsOpacity: false)
                if record.endpoint != "tags" {
                    TextField("描述", text: $description, axis: .vertical).lineLimit(3...6)
                    TextField("排序", value: $sort, format: .number).keyboardType(.numbersAndPunctuation)
                }
            }
        }
    }

    private func save() {
        busy = true
        Task {
            defer { busy = false }
            do {
                var payload: [String: Any] = ["name": name, "color": color]
                if case .room = record { payload["icon"] = icon }
                if record.endpoint != "tags" {
                    payload["description"] = description
                    payload["sort_order"] = sort
                }
                let path = record.recordID.map { "\(record.endpoint)/\($0)" } ?? record.endpoint
                try await api.mutate(path, method: record.recordID == nil ? "POST" : "PUT", body: payload)
                await onSaved()
                dismiss()
            } catch { api.report(error) }
        }
    }
}
