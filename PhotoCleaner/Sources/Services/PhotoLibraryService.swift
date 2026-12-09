import AVFoundation
import Photos
import UIKit

/// 封装 PhotoKit 的读取与删除。
final class PhotoLibraryService {
    static let shared = PhotoLibraryService()

    private let manager = PHCachingImageManager()
    private let imageCache = NSCache<NSString, UIImage>()

    // MARK: - 权限

    func requestAuthorization() async -> PHAuthorizationStatus {
        await PHPhotoLibrary.requestAuthorization(for: .readWrite)
    }

    // MARK: - 读取

    /// 拉取照片与视频（含截图、连拍），按创建时间倒序。
    /// 是否“仅存于 iCloud”在展示时按需判断，避免启动时扫描整库造成卡顿。
    func fetchMedia() -> [PHAsset] {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        let result = PHAsset.fetchAssets(with: options)
        var assets: [PHAsset] = []
        assets.reserveCapacity(result.count)
        result.enumerateObjects { asset, _, _ in
            if asset.mediaType == .image || asset.mediaType == .video {
                assets.append(asset)
            }
        }
        return assets
    }

    // MARK: - 预览图

    func cachedImage(for asset: PHAsset, targetSize: CGSize) -> UIImage? {
        imageCache.object(forKey: cacheKey(asset, targetSize))
    }

    /// 只允许读取本机数据（networkAccessAllowed = false）。
    /// 返回 nil 说明该资源不在本机（仅在 iCloud），调用方应跳过。
    @discardableResult
    func loadPreview(for asset: PHAsset,
                     targetSize: CGSize,
                     completion: @escaping (UIImage?) -> Void) -> PHImageRequestID {
        let key = cacheKey(asset, targetSize)
        if let cached = imageCache.object(forKey: key) {
            completion(cached)
            return PHInvalidImageRequestID
        }

        let options = PHImageRequestOptions()
        options.isNetworkAccessAllowed = false
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .exact
        options.isSynchronous = false

        return manager.requestImage(for: asset,
                                    targetSize: targetSize,
                                    contentMode: .aspectFit,
                                    options: options) { [weak self] image, info in
            if let image {
                self?.imageCache.setObject(image, forKey: key)
                completion(image)
            } else if let info, (info[PHImageCancelledKey] as? Bool) == true {
                // 视图已切走导致取消，不当作“不在本机”
                return
            } else {
                completion(nil)
            }
        }
    }

    /// 详情页用的大图，同样只读本机数据。
    @discardableResult
    func loadFullImage(for asset: PHAsset,
                       completion: @escaping (UIImage?) -> Void) -> PHImageRequestID {
        let options = PHImageRequestOptions()
        options.isNetworkAccessAllowed = false
        options.deliveryMode = .highQualityFormat
        options.isSynchronous = false

        return manager.requestImage(for: asset,
                                    targetSize: PHImageManagerMaximumSize,
                                    contentMode: .aspectFit,
                                    options: options) { image, _ in
            completion(image)
        }
    }

    func cancelImageRequest(_ id: PHImageRequestID) {
        guard id != PHInvalidImageRequestID else { return }
        manager.cancelImageRequest(id)
    }

    // MARK: - 视频

    func loadPlayerItem(for asset: PHAsset) async -> AVPlayerItem? {
        await withCheckedContinuation { continuation in
            let options = PHVideoRequestOptions()
            options.isNetworkAccessAllowed = false
            options.deliveryMode = .automatic
            manager.requestPlayerItem(forVideo: asset, options: options) { item, _ in
                continuation.resume(returning: item)
            }
        }
    }

    // MARK: - 删除

    /// 删除后系统会自动放入「最近删除」，30 天内可恢复。
    func delete(_ assets: [PHAsset]) async throws {
        guard !assets.isEmpty else { return }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.deleteAssets(assets as NSArray)
            }, completionHandler: { success, error in
                if success {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: error ?? PhotoLibraryError.deleteFailed)
                }
            })
        }
    }

    // MARK: - 私有

    private func cacheKey(_ asset: PHAsset, _ size: CGSize) -> NSString {
        "\(asset.localIdentifier)-\(Int(size.width))x\(Int(size.height))" as NSString
    }
}

enum PhotoLibraryError: LocalizedError {
    case deleteFailed

    var errorDescription: String? {
        switch self {
        case .deleteFailed:
            return "删除失败，请稍后重试。"
        }
    }
}
