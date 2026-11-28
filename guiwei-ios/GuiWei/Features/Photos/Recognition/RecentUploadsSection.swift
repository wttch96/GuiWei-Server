import SwiftUI

struct RecentUploadsSection: View {
    let recent: [Photo]
    let select: (Photo) -> Void

    var body: some View {
        Section("最近上传") {
            ForEach(recent) { photo in
                Button {
                    select(photo)
                } label: {
                    HStack(spacing: 10) {
                        PhotoTile(photo: photo).frame(width: 42, height: 42).clipShape(.rect(cornerRadius: 7))
                        Text(photo.name).lineLimit(1).foregroundStyle(.primary)
                        Spacer()
                        if photo.hasAiResult == true { StatusPill(title: "已识别") }
                    }
                }
            }
            if recent.isEmpty { Text("暂无上传记录").foregroundStyle(.secondary) }
        }
    }
}
