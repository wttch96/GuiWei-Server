import SwiftUI

struct DetectionWorkspace: View {
    @Environment(GuiWeiAPI.self) private var api
    @Environment(\.dismiss) private var dismiss
    let photo: Photo
    let choices: InventoryChoices
    let canAnalyze: Bool
    @State private var entries: [DetectedItem] = []
    @State private var rooms: [Room] = []
    @State private var containers: [Container] = []
    @State private var room: Int?
    @State private var container: Int?
    @State private var working = false
    @State private var completed = false
    @State private var progress = ""
    @State private var reviewItem: Int?

    init(photo: Photo, choices: InventoryChoices, canAnalyze: Bool, initialRoom: Int?, initialContainer: Int?) {
        self.photo = photo
        self.choices = choices
        self.canAnalyze = canAnalyze
        _room = State(initialValue: initialRoom)
        _container = State(initialValue: initialContainer)
    }

    private var pending: [DetectedItem] { entries.filter { $0.selected && $0.saved == nil } }

    var body: some View {
        NavigationStack {
            Form {
                Section("入库位置") {
                    LocationFields(rooms: rooms.isEmpty ? choices.rooms : rooms,
                                   containers: containers.isEmpty ? choices.containers : containers, room: $room, container: $container)
                }
                if !progress.isEmpty { Text(progress).font(.footnote).foregroundStyle(.secondary) }
                if entries.isEmpty && completed { Text("没有检测到物品").foregroundStyle(.secondary) }
                ForEach($entries) { $entry in
                    Section(entry.detection.labelZh ?? entry.detection.label) {
                        HStack(spacing: 12) {
                            PhotoTile(photo: entry.detection.photo).frame(width: 62, height: 62).clipShape(.rect(cornerRadius: 7))
                            Text("检测置信度 \(entry.detection.confidence.formatted(.percent.precision(.fractionLength(0))))")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                        if let item = entry.saved {
                            Button("\(item.name) 已入库", systemImage: "checkmark.circle") { reviewItem = item.id }
                        } else {
                            Toggle("选中入库", isOn: $entry.selected)
                            TextField("物品名称", text: $entry.name)
                            TextField("描述", text: $entry.description, axis: .vertical)
                            TextField("分类名称", text: $entry.category)
                            TextField("标签，用逗号分隔", text: $entry.tags)
                            TextField("色系", text: $entry.color)
                            Stepper("数量：\(entry.quantity)", value: $entry.quantity, in: 0...Int.max)
                            if let error = entry.error { Text(error).font(.footnote).foregroundStyle(.orange) }
                        }
                    }
                }
                Button("重新检测", systemImage: "arrow.clockwise") { Task { await detect() } }
                    .disabled(working || entries.contains { $0.saved != nil })
                Button("批量入库（\(pending.count) 件）", systemImage: "archivebox", action: save)
                    .disabled(working || room == nil || pending.isEmpty || pending.contains { $0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
            }
            .disabled(working)
            .busyOverlay(working)
            .navigationTitle("多物品识别")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") {
                        Task {
                            working = true
                            await discardPending()
                            dismiss()
                        }
                    }
                    .disabled(working)
                }
            }
            .navigationDestination(item: $reviewItem) { item in ItemDetailView(id: item) }
            .task {
                async let allRooms: [Room]? = try? api.get("rooms")
                async let allContainers: [Container]? = try? api.get("containers")
                await detect()
                rooms = await allRooms ?? []
                containers = await allContainers ?? []
            }
        }
        .interactiveDismissDisabled(working || entries.contains { $0.saved == nil })
        .apiNotice()
    }

    private func discardPending() async {
        let ids = entries.filter { $0.saved == nil }.map { $0.detection.photo.id }
        if !ids.isEmpty { try? await api.mutate("photos/batch-delete", body: ["ids": ids]) }
    }

    private func detect() async {
        working = true
        defer { working = false }
        await discardPending()
        entries = []
        completed = false
        progress = "正在检测物品…"
        do {
            let result: DetectionResult = try await api.send("photos/\(photo.id)/detect", body: [:], timeout: 180)
            entries = result.detections.map(DetectedItem.init)
            completed = true
            for index in entries.indices {
                let detected = entries[index].detection
                if canAnalyze {
                    progress = "正在识别 \(index + 1) / \(entries.count)"
                    do {
                        let source = detected.analysisPhoto ?? detected.photo
                        let analysis: AnalysisResult = try await api.send("photos/\(source.id)/analyze", body: [:], timeout: 180)
                        entries[index].apply(analysis.suggestion)
                    } catch { entries[index].error = error.localizedDescription }
                }
                if let temporary = detected.analysisPhoto {
                    try? await api.mutate("photos/\(temporary.id)", method: "DELETE")
                }
            }
            progress = entries.isEmpty ? "" : "检测到 \(entries.count) 件，选中后可批量入库"
        } catch {
            progress = ""
            api.report(error)
        }
    }

    private func save() {
        guard let room else { return }
        let batch = pending
        working = true
        Task {
            defer { working = false }
            do {
                let result: BatchResult = try await api.send(
                    "items/batch", body: ["items": batch.map { $0.payload(room: room, container: container) }], timeout: 120
                )
                for success in result.created where batch.indices.contains(success.index) {
                    if let index = entries.firstIndex(where: { $0.id == batch[success.index].id }) {
                        entries[index].saved = success.item
                        entries[index].error = nil
                    }
                }
                for failure in result.failed where batch.indices.contains(failure.index) {
                    if let index = entries.firstIndex(where: { $0.id == batch[failure.index].id }) {
                        entries[index].error = failure.message
                    }
                }
                progress = "已入库 \(result.created.count) 件\(result.failed.isEmpty ? "" : "，\(result.failed.count) 件待修正")"
            } catch { api.report(error) }
        }
    }
}
