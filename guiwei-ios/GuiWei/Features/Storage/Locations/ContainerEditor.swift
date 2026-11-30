import SwiftUI

struct ContainerEditRequest: Identifiable {
    let roomId: Int
    var parentId: Int?
    var container: Container?
    let id = UUID()
}

struct ContainerEditor: View {
    @Environment(GuiWeiAPI.self) private var api
    @Environment(\.dismiss) private var dismiss
    let request: ContainerEditRequest
    let containers: [Container]
    let onSaved: () async -> Void
    @State private var name: String
    @State private var nickname: String
    @State private var code: String
    @State private var description: String
    @State private var icon: String
    @State private var sort: Int
    @State private var parent: Int?
    @State private var busy = false

    init(_ request: ContainerEditRequest, containers: [Container], onSaved: @escaping () async -> Void) {
        self.request = request
        self.containers = containers
        self.onSaved = onSaved
        let existing = request.container
        _name = State(initialValue: existing?.name ?? "")
        _nickname = State(initialValue: existing?.nickname ?? "")
        _code = State(initialValue: existing?.code ?? "")
        _description = State(initialValue: existing?.description ?? "")
        _icon = State(initialValue: existing?.icon ?? "")
        _sort = State(initialValue: existing?.sortOrder ?? 0)
        _parent = State(initialValue: request.parentId)
    }

    var body: some View {
        EditorSheet(title: request.container == nil ? "新增容器" : "编辑容器", busy: busy,
                    disabled: name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, save: save) {
            Form {
                TextField("容器名称", text: $name)
                TextField("昵称（可用于搜索）", text: $nickname)
                LocationIconPicker(selection: $icon)
                TextField("编号", text: $code)
                TextField("描述", text: $description, axis: .vertical).lineLimit(3...6)
                TextField("排序", value: $sort, format: .number).keyboardType(.numbersAndPunctuation)
                if request.container == nil {
                    Picker("上级容器", selection: $parent) {
                        Text("房间顶层").tag(nil as Int?)
                        ForEach(containers) { Text(Container.path(for: $0, in: containers)).tag(Optional($0.id)) }
                    }
                }
            }
        }
    }

    private func save() {
        busy = true
        Task {
            defer { busy = false }
            do {
                var payload: [String: Any] = [
                    "name": name, "nickname": nickname, "code": code, "description": description, "sort_order": sort, "icon": icon,
                ]
                if let existing = request.container {
                    try await api.mutate("containers/\(existing.id)", method: "PUT", body: payload)
                } else {
                    payload["room_id"] = request.roomId
                    payload["parent_id"] = parent as Any? ?? NSNull()
                    try await api.mutate("containers", body: payload)
                }
                await onSaved()
                dismiss()
            } catch { api.report(error) }
        }
    }
}
