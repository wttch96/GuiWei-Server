import SwiftUI

struct RecognitionPhotoSection: View {
    @Environment(\.guiWeiPalette) private var palette
    @Environment(GuiWeiAPI.self) private var api
    @Binding var batch: [Photo]
    let photo: Photo?
    let upload: ([Data], Bool) async -> Void
    let select: (Photo) async -> Void
    let reset: () -> Void
    let requestDeletion: () -> Void

    var body: some View {
        Section("上传照片") {
            PhotoButtons(includeMultiCamera: true) { images, multi in await upload(images, multi) }
            if let photo {
                NavigationLink {
                    PhotoPreview(photo: photo)
                } label: {
                    PhotoTile(photo: photo, fit: .fit, maxPixels: 1000)
                        .frame(height: 210).clipShape(.rect(cornerRadius: 10))
                }
                Label(photo.name, systemImage: "photo").font(.footnote).foregroundStyle(.secondary)
                if batch.count > 1 {
                    ScrollView(.horizontal) {
                        HStack(spacing: 10) {
                            ForEach(batch) { row in
                                Button { Task { await select(row) } } label: {
                                    PhotoTile(photo: row)
                                        .frame(width: 58, height: 58)
                                        .clipShape(.rect(cornerRadius: 8))
                                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(
                                            row.id == photo.id ? palette.accent : .clear, lineWidth: 2
                                        ))
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(row.id == photo.id ? "当前照片" : row.name)
                                .contextMenu {
                                    if row.id != photo.id {
                                        Button("移出本批次", systemImage: "minus.circle") { batch.removeAll { $0.id == row.id } }
                                    }
                                }
                            }
                        }.padding(3)
                    }.scrollIndicators(.hidden)
                }
                Button("更换照片", systemImage: "arrow.clockwise") { reset() }
                if api.isAdmin {
                    Button("删除当前照片", systemImage: "trash", role: .destructive) { requestDeletion() }
                }
            }
        }
    }
}
