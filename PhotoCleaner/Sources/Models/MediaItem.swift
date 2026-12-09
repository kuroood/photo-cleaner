import Photos

struct MediaItem: Identifiable {
    let asset: PHAsset
    var isProcessed: Bool
    var isMarked: Bool

    init(asset: PHAsset, isProcessed: Bool = false, isMarked: Bool = false) {
        self.asset = asset
        self.isProcessed = isProcessed
        self.isMarked = isMarked
    }

    var id: String { asset.localIdentifier }

    var isVideo: Bool { asset.mediaType == .video }

    /// 用于界面上标注资源类型
    var kindLabel: String {
        if asset.mediaType == .video { return "视频" }
        if asset.mediaSubtypes.contains(.photoScreenshot) { return "截图" }
        if asset.burstIdentifier != nil { return "连拍" }
        return "照片"
    }
}
