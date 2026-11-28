import SwiftUI

struct LogsView: View {
    @Environment(\.guiWeiPalette) private var palette
    @Environment(GuiWeiAPI.self) private var api
    @State private var page = 1
    @State private var size = 20
    @State private var entity = ""
    @State private var source = ""
    @State private var data: Page<Operation>?
    @State private var loading = true

    private let entities = [("", "全部对象"), ("room", "房间"), ("container", "容器"), ("item", "物品"),
                            ("category", "分类"), ("tag", "标签"), ("photo", "照片"), ("admin", "管理员")]
    private let sources = [("", "全部来源"), ("api", "后台操作"), ("ai", "AI 操作"), ("system", "系统")]
    private let actions = ["create": "创建", "update": "更新", "delete": "删除", "move": "移动", "upload": "上传",
                           "attach": "关联", "set_primary": "设为主图", "set_tags": "设置标签", "login": "登录", "change_password": "修改密码"]

    private var parameters: [String: String] {
        ["page": String(page), "page_size": String(size), "entity_type": entity, "source": source]
    }

    var body: some View {
        List {
            if let data {
                if data.items.isEmpty { ContentUnavailableView("暂无操作记录", systemImage: "list.bullet.rectangle") }
                ForEach(data.items) { log in
                    DisclosureGroup {
                        if let detail = log.detail { JsonBlock(title: "详情", content: detail.display) }
                    } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(actions[log.action] ?? log.action).font(.subheadline.weight(.semibold))
                            HStack(spacing: 8) {
                                Text(entities.first { $0.0 == log.entityType }?.1 ?? log.entityType)
                                if let id = log.entityId { Text("#\(id)") }
                                Text(displayDate(log.createdAt))
                            }.font(.caption).foregroundStyle(.secondary)
                            StatusPill(title: sources.first { $0.0 == log.source }?.1 ?? log.source,
                                       color: log.source == "ai" ? .purple : palette.accent)
                        }
                    }
                }
                PageControls(page: $page, pageSize: $size, total: data.total)
            }
        }
        .toolbar {
            ToolbarItem(placement: .secondaryAction) {
                Menu("日志筛选", systemImage: "line.3.horizontal.decrease") {
                    Picker("对象", selection: $entity) {
                        ForEach(entities, id: \.0) { Text($0.1).tag($0.0) }
                    }
                    Picker("来源", selection: $source) {
                        ForEach(sources, id: \.0) { Text($0.1).tag($0.0) }
                    }
                    Button("重置") { source = ""; entity = "" }
                }
            }
        }
        .onChange(of: source) { _, _ in page = 1 }
        .onChange(of: entity) { _, _ in page = 1 }
        .onChange(of: size) { _, _ in page = 1 }
        .task(id: parameters) { await load() }
        .refreshable { await load() }
        .busyOverlay(loading)
    }

    private func load() async {
        let requested = parameters
        loading = true
        do {
            let events: Page<Operation> = try await api.get("logs", query: requested)
            guard !Task.isCancelled, requested == parameters else { return }
            data = events
            loading = false
        } catch {
            guard !Task.isCancelled, requested == parameters else { return }
            loading = false
            api.report(error)
        }
    }
}
