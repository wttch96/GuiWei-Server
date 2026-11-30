import SwiftUI

private struct DateField: View {
    let title: String
    @Binding var value: String

    private var formatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }

    var body: some View {
        if value.isEmpty {
            Button("添加\(title)", systemImage: "calendar.badge.plus") { value = formatter.string(from: .now) }
        } else {
            HStack {
                DatePicker(title, selection: Binding(
                    get: { formatter.date(from: value) ?? .now },
                    set: { value = formatter.string(from: $0) }
                ), displayedComponents: .date)
                Button { value = "" } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.borderless).accessibilityLabel("清除\(title)")
            }
        }
    }
}

struct ItemFields: View {
    @Binding var draft: ItemDraft
    let choices: InventoryChoices

    var body: some View {
        Section("基本信息") {
            TextField("物品名称", text: $draft.name)
            TextField("描述", text: $draft.description, axis: .vertical).lineLimit(3...6)
            Stepper("数量：\(draft.quantity)", value: $draft.quantity, in: 0...Int.max)
            TextField("单位", text: $draft.unit)
            Picker("状态", selection: $draft.status) {
                ForEach(Item.statuses, id: \.0) { Text($0.1).tag($0.0) }
            }
            if draft.status == Item.atCompany {
                if let location = draft.companyLocation {
                    LabeledContent("当前所在公司", value: location)
                    Toggle("改标到我的公司", isOn: $draft.remarkAtCompany)
                } else {
                    Text("保存后标记为你的公司，原收纳位置保留。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            TextField("色系（可选）", text: $draft.color)
            Menu("选择常见色系") {
                Button("清除") { draft.color = "" }
                ForEach(Item.colors, id: \.self) { color in Button(color) { draft.color = color } }
            }
        }
        Section("收纳位置") {
            LocationFields(rooms: choices.rooms, containers: choices.containers, room: $draft.room, container: $draft.container)
            if choices.rooms.isEmpty { Text("请先在「房间与容器」创建房间").font(.footnote).foregroundStyle(.secondary) }
        }
        Section("分类与标签") {
            Picker("物品分类", selection: $draft.category) {
                Text("未分类或新建").tag(nil as Int?)
                ForEach(choices.categories) { Text($0.name).tag(Optional($0.id)) }
            }
            if draft.category == nil { TextField("新分类名称（可选）", text: $draft.categoryName) }
            if !choices.tags.isEmpty {
                NavigationLink {
                    Form {
                        ForEach(choices.tags) { tag in
                            Toggle(tag.name, isOn: Binding(
                                get: { draft.tags.contains(tag.id) },
                                set: { checked in
                                    if checked { draft.tags.insert(tag.id) } else { draft.tags.remove(tag.id) }
                                }
                            ))
                            .tint(Color(guiWeiHex: tag.color))
                        }
                    }
                    .navigationTitle("选择标签")
                } label: {
                    LabeledContent("已有标签", value: choices.tags.filter { draft.tags.contains($0.id) }.map(\.name).joined(separator: "、"))
                }
            }
            TextField("新标签，用逗号分隔", text: $draft.tagNames)
        }
        Section("日期与保质期") {
            DateField(title: "购买日期", value: $draft.purchaseDate)
            DateField(title: "生产日期", value: $draft.productionDate)
            TextField("有效期，如 24 个月", text: $draft.validPeriod)
            DateField(title: "过期时间", value: $draft.expiryDate)
        }
    }
}
