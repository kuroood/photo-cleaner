import Photos
import SwiftUI
import UIKit

/// 相册资源的缩略图/预览图，仅读取本机数据。
struct AssetPreview: View {
    let asset: PHAsset
    let targetSize: CGSize
    var onUnavailable: (() -> Void)? = nil

    @State private var image: UIImage?
    @State private var unavailable = false
    @State private var isActive = true
    @State private var requestID: PHImageRequestID = PHInvalidImageRequestID
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        ZStack {
            Color(white: 0.12)
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
            } else if unavailable {
                VStack(spacing: 6) {
                    Image(systemName: "icloud.slash")
                    Text("仅存于 iCloud，已跳过")
                        .font(.caption2)
                }
                .foregroundStyle(.gray)
            } else {
                ProgressView().tint(.white)
            }
        }
        .onAppear {
            isActive = true
            load()
        }
        .onDisappear {
            isActive = false
            PhotoLibraryService.shared.cancelImageRequest(requestID)
        }
    }

    private func load() {
        guard image == nil else { return }
        let width = max(1, min(targetSize.width, 1600))
        let height = max(1, min(targetSize.height, 1600))
        let size = CGSize(width: width * displayScale, height: height * displayScale)
        requestID = PhotoLibraryService.shared.loadPreview(for: asset, targetSize: size) { image in
            Task { @MainActor in
                guard self.isActive else { return }
                if let image {
                    self.image = image
                } else {
                    self.unavailable = true
                    self.onUnavailable?()
                }
            }
        }
    }
}

/// 九宫格用的正方形缩略图
struct SquareThumb: View {
    let item: MediaItem
    var targetSize: CGSize = CGSize(width: 300, height: 300)

    var body: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                AssetPreview(asset: item.asset, targetSize: targetSize)
            }
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}
