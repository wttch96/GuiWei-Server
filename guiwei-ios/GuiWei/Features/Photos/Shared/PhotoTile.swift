import SwiftUI

struct PhotoTile: View {
    @Environment(\.guiWeiPalette) private var palette
    @Environment(GuiWeiAPI.self) private var api
    let photo: Photo?
    var fit: ContentMode = .fill
    var maxPixels = 420
    @State private var image: UIImage?

    var body: some View {
        GeometryReader { proxy in
            Group {
                if let image {
                    Image(uiImage: image).resizable().aspectRatio(contentMode: fit)
                } else {
                    ZStack {
                        palette.accent.opacity(0.09)
                        Image(systemName: "photo").foregroundStyle(palette.accent)
                    }
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
        }
        .task(id: "\(photo?.id ?? 0):\(photo?.updatedAt ?? "")") {
            image = nil
            if let photo, let data = try? await api.photoData(photo, publicMaxPixels: min(maxPixels, 100)),
               !Task.isCancelled {
                image = PhotoInput.thumbnail(data, maxPixels: maxPixels)
            }
        }
        .accessibilityHidden(true)
    }
}
