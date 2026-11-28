import SwiftUI

struct RecognitionView: View {
    @Environment(GuiWeiAPI.self) private var api

    var body: some View {
        RecognitionWorkspaceView(api: api)
    }
}

private struct RecognitionWorkspaceView: View {
    @Environment(GuiWeiAPI.self) private var api
    @State private var workspace: RecognitionWorkspace

    init(api: GuiWeiAPI) {
        _workspace = State(initialValue: RecognitionWorkspace(api: api))
    }

    var body: some View {
        @Bindable var workspace = workspace

        List {
            RecognitionPhotoSection(
                batch: $workspace.batch,
                photo: workspace.photo,
                upload: workspace.upload,
                select: workspace.select,
                reset: workspace.reset,
                requestDeletion: { workspace.deletePhoto = true }
            )

            if let photo = workspace.photo {
                RecognitionResultSection(
                    photo: photo,
                    saved: workspace.saved,
                    suggestion: workspace.suggestion,
                    status: workspace.status,
                    edit: { workspace.editor = RecognitionDraft(item: workspace.preparedDraft()) },
                    analyze: { Task { await workspace.analyze(photo) } },
                    detect: { workspace.detection = true }
                )

                Section("一句话整理") {
                    if let selectedMatch = workspace.selectedMatch {
                        LabeledContent("整理已有物品", value: selectedMatch.name)
                    }
                    TextField("例如：放到客厅的药柜", text: $workspace.command)
                    Button("执行指令", systemImage: "arrow.up.circle.fill", action: workspace.runCommand)
                        .disabled(workspace.command.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                if workspace.suggestion != nil {
                    SimilarItemsSection(
                        similar: workspace.similar,
                        similarChecked: workspace.similarChecked,
                        selectedMatch: $workspace.selectedMatch,
                        reload: { Task { await workspace.loadSimilar(photo.id) } }
                    )
                }
            }

            if api.isAdmin {
                RecentUploadsSection(recent: workspace.recent) { photo in
                    workspace.batch = [photo]
                    Task { await workspace.select(photo) }
                }
            }
        }
        .disabled(workspace.working || workspace.uploadWork)
        .busyOverlay(workspace.working)
        .task { await workspace.load() }
        .refreshable { await workspace.load() }
        .sheet(item: $workspace.editor) { entry in
            ItemEditor(draft: entry.item) { await workspace.updateAfterSave() }
        }
        .sheet(isPresented: $workspace.detection) {
            if let photo = workspace.photo {
                DetectionWorkspace(
                    photo: photo, choices: workspace.choices,
                    canAnalyze: workspace.status?.vision?.configured != false,
                    initialRoom: workspace.draft.room, initialContainer: workspace.draft.container
                )
            }
        }
        .confirmationDialog("删除当前照片", isPresented: $workspace.deletePhoto, titleVisibility: .visible) {
            Button("删除", role: .destructive) { Task { await workspace.remove() } }
        } message: { Text("图片将从服务器删除。") }
        .confirmationDialog("确认移动", isPresented: Binding(
            get: { workspace.pendingMove != nil }, set: { if !$0 { workspace.pendingMove = nil } }
        ), titleVisibility: .visible, presenting: workspace.pendingMove) { move in
            Button("移动") { Task { await workspace.moveExisting(move) } }
        } message: { move in
            Text("将「\(move.item.name)」移动到「\(move.room.name)\(move.container.map { " / \($0.displayName)" } ?? "")」？")
        }
    }
}
