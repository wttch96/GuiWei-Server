import PhotosUI
import SwiftUI

struct PhotoButtons: View {
    @Environment(GuiWeiAPI.self) private var api
    var includeMultiCamera = false
    var receive: ([Data], Bool) async -> Void
    @State private var selected: [PhotosPickerItem] = []
    @State private var camera = false
    @State private var multi = false
    @State private var loading = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if includeMultiCamera {
                Picker("识别模式", selection: $multi) {
                    Text("单件").tag(false)
                    Text("多件").tag(true)
                }
                .pickerStyle(.segmented)
            }
            Button(action: showCamera) {
                Label("拍照", systemImage: "camera")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            PhotosPicker(selection: $selected, maxSelectionCount: includeMultiCamera && multi ? 1 : 20, matching: .images) {
                Label("从相册选取", systemImage: "photo.on.rectangle")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            if loading { ProgressView("上传照片…").font(.footnote) }
        }
        .disabled(loading)
        .fullScreenCover(isPresented: $camera) {
            CameraCapture { data in
                camera = false
                guard let data else { return }
                let detectMultiple = includeMultiCamera && multi
                loading = true
                Task {
                    defer { loading = false }
                    await receive([data], detectMultiple)
                }
            }
            .ignoresSafeArea()
        }
        .onChange(of: selected) { _, picks in
            guard !picks.isEmpty else { return }
            let detectMultiple = includeMultiCamera && multi
            loading = true
            Task {
                defer {
                    selected = []
                    loading = false
                }
                do {
                    var images: [Data] = []
                    for pick in picks {
                        guard let data = try await pick.loadTransferable(type: Data.self) else {
                            throw APIError(message: "无法读取所选照片")
                        }
                        images.append(data)
                    }
                    await receive(images, detectMultiple)
                } catch { api.report(error) }
            }
        }
    }

    private func showCamera() {
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
            api.alert = "本设备的摄像头不可用，可从相册选取照片"
            return
        }
        camera = true
    }
}
