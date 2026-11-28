import SwiftUI

enum MoveTarget: Identifiable {
    case container(Container)
    case item(Item)

    var id: Int {
        switch self {
        case .container(let node): node.id
        case .item(let item): item.id
        }
    }

    var initialLocation: (room: Int, container: Int?) {
        switch self {
        case .container(let node): (node.roomId, node.parentId)
        case .item(let item): (item.roomId, item.containerId)
        }
    }
}

struct MoveEditor: View {
    @Environment(GuiWeiAPI.self) private var api
    @Environment(\.dismiss) private var dismiss
    let target: MoveTarget
    let onSaved: () async -> Void
    @State private var room: Int?
    @State private var container: Int?
    @State private var rooms: [Room] = []
    @State private var containers: [Container] = []
    @State private var ready = false
    @State private var busy = false

    init(target: MoveTarget, onSaved: @escaping () async -> Void) {
        self.target = target
        self.onSaved = onSaved
        let location = target.initialLocation
        _room = State(initialValue: location.room)
        _container = State(initialValue: location.container)
    }

    private var movingContainer: Bool {
        if case .container = target { true } else { false }
    }

    var body: some View {
        EditorSheet(title: movingContainer ? "移动容器" : "移动物品", confirmation: "移动", busy: busy,
                    disabled: !ready || room == nil, save: save) {
            Form {
                LocationFields(rooms: rooms, containers: containers, room: $room, container: $container,
                               topLabel: movingContainer ? "房间顶层" : "直接放在房间")
                if movingContainer { Text("其子容器与物品会一同移动。").font(.footnote).foregroundStyle(.secondary) }
                if !ready { Button("重新加载", systemImage: "arrow.clockwise") { Task { await load() } } }
            }
        }
        .task { await load() }
    }

    private func load() async {
        do {
            async let allRooms: [Room] = api.get("rooms")
            async let allContainers: [Container] = api.get("containers")
            let available = try await allContainers
            rooms = try await allRooms
            if movingContainer {
                var excluded: Set<Int> = [target.id]
                var count = 0
                while count != excluded.count {
                    count = excluded.count
                    excluded.formUnion(available.filter { $0.parentId.map(excluded.contains) == true }.map(\.id))
                }
                containers = available.filter { !excluded.contains($0.id) }
            } else {
                containers = available
            }
            ready = true
        } catch { api.report(error) }
    }

    private func save() {
        guard let room else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                let location: Any = container as Any? ?? NSNull()
                if movingContainer {
                    try await api.mutate("containers/\(target.id)/move", body: ["target_room_id": room, "target_parent_id": location])
                } else {
                    try await api.mutate("items/\(target.id)/move", body: ["room_id": room, "container_id": location])
                }
                await onSaved()
                dismiss()
            } catch { api.report(error) }
        }
    }
}
