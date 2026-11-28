import SwiftUI

struct ItemFiltersView: View {
    @Environment(GuiWeiAPI.self) private var api
    @Environment(\.dismiss) private var dismiss
    @State private var draft: ItemFilter
    @State private var choices = InventoryChoices()
    let apply: (ItemFilter) -> Void

    init(filter: ItemFilter, apply: @escaping (ItemFilter) -> Void) {
        _draft = State(initialValue: filter)
        self.apply = apply
    }

    var body: some View {
        NavigationStack {
            Form {
                Picker("房间", selection: $draft.room) {
                    Text("全部房间").tag(nil as Int?)
                    ForEach(choices.rooms) { Text($0.name).tag(Optional($0.id)) }
                }
                Picker("分类", selection: $draft.category) {
                    Text("全部分类").tag(nil as Int?)
                    ForEach(choices.categories) { Text($0.name).tag(Optional($0.id)) }
                }
                Picker("标签", selection: $draft.tag) {
                    Text("全部标签").tag(nil as Int?)
                    ForEach(choices.tags) { Text($0.name).tag(Optional($0.id)) }
                }
                Picker("状态", selection: $draft.status) {
                    Text("全部状态").tag("")
                    ForEach(Item.statuses, id: \.0) { Text($0.1).tag($0.0) }
                }
                TextField("色系（全部）", text: $draft.color)
                Menu("常见色系") {
                    Button("全部色系") { draft.color = "" }
                    ForEach(Item.colors, id: \.self) { color in Button(color) { draft.color = color } }
                }
                Picker("排序依据", selection: $draft.sort) {
                    Text("更新时间").tag("updated_at")
                    Text("创建时间").tag("created_at")
                    Text("名称").tag("name")
                    Text("数量").tag("quantity")
                }
                Picker("排序方向", selection: $draft.order) {
                    Text("降序").tag("desc")
                    Text("升序").tag("asc")
                }
            }
            .navigationTitle("筛选与排序")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItemGroup(placement: .confirmationAction) {
                    Button("重置") { draft = ItemFilter(query: draft.query) }
                    Button("应用") {
                        apply(draft)
                        dismiss()
                    }
                }
            }
            .task {
                do { choices = try await InventoryChoices.load(using: api) } catch { api.report(error) }
            }
        }
        .apiNotice()
    }
}
