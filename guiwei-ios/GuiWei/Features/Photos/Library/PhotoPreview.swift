import SwiftUI

struct PhotoPreview: View {
    @Environment(GuiWeiAPI.self) private var api
    let photo: Photo
    var showAssociation = false
    @State private var exported: URL?
    @State private var downloading = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                PhotoTile(photo: photo, fit: .fit, maxPixels: 2000)
                    .frame(height: 420).clipShape(.rect(cornerRadius: 12))
                Text(photo.name).font(.headline).textSelection(.enabled)
                Text("\(photo.width) × \(photo.height) · \(ByteCountFormatter.string(fromByteCount: Int64(photo.size), countStyle: .file))")
                    .font(.footnote).foregroundStyle(.secondary)
                if showAssociation, let itemId = photo.itemId {
                    NavigationLink(value: Route.item(itemId)) {
                        Label(photo.itemName ?? "查看关联物品", systemImage: "shippingbox")
                    }
                }
                if let exported {
                    ShareLink(item: exported) { Label("分享或保存原图", systemImage: "square.and.arrow.up") }
                        .buttonStyle(.bordered)
                } else if downloading {
                    ProgressView("准备原图…")
                } else {
                    Button("下载原图", systemImage: "arrow.down.circle") { Task { await prepareDownload() } }
                }
            }
            .padding()
        }
        .navigationTitle("图片预览")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear {
            if let exported {
                try? FileManager.default.removeItem(at: exported.deletingLastPathComponent())
                self.exported = nil
            }
        }
    }

    private func prepareDownload() async {
        downloading = true
        defer { downloading = false }
        do {
            let data = try await api.photoData(photo, download: true)
            let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let filename = (photo.name as NSString).lastPathComponent
            let url = folder.appending(path: filename == "." || filename == ".." ? "photo-\(photo.id).jpg" : filename)
            try data.write(to: url, options: .atomic)
            exported = url
        } catch { api.report(error) }
    }
}
