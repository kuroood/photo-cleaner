import AVKit
import Photos
import SwiftUI
import UIKit

/// 单张照片/视频的详情：照片支持双指与双击放大
struct MediaDetailView: View {
    let itemID: String

    @EnvironmentObject private var session: CleanerSession
    @Environment(\.dismiss) private var dismiss
    @State private var player: AVPlayer?
    @State private var loadFailed = false

    private var item: MediaItem? {
        session.items.first { $0.id == itemID }
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if let item {
                VStack(spacing: 0) {
                    topBar(for: item)
                    if item.isVideo {
                        videoContent
                    } else {
                        ZoomablePhotoView(asset: item.asset)
                    }
                }
            } else {
                VStack(spacing: 14) {
                    Text("资源不存在")
                        .foregroundStyle(.secondary)
                    Button("关闭") { dismiss() }
                }
            }
        }
        .task {
            guard let item, item.isVideo, player == nil else { return }
            if let playerItem = await PhotoLibraryService.shared.loadPlayerItem(for: item.asset) {
                let p = AVPlayer(playerItem: playerItem)
                player = p
                p.play()
            } else {
                loadFailed = true
            }
        }
        .onDisappear {
            player?.pause()
        }
    }

    private func topBar(for item: MediaItem) -> some View {
        HStack {
            Button("关闭") { dismiss() }
                .font(.subheadline)
            Spacer()
            Text(item.kindLabel)
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Button {
                session.toggleMark(itemID: item.id)
            } label: {
                Text(item.isMarked ? "已标记删除" : "标记删除")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(item.isMarked ? Color.red : Color.white)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    @ViewBuilder
    private var videoContent: some View {
        if let player {
            VideoPlayer(player: player)
        } else if loadFailed {
            VStack(spacing: 8) {
                Image(systemName: "icloud.slash")
                Text("该视频不在本机，已跳过")
                    .font(.footnote)
            }
            .foregroundStyle(.gray)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ProgressView()
                .tint(.white)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

struct ZoomablePhotoView: UIViewRepresentable {
    let asset: PHAsset

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UIScrollView {
        let scrollView = UIScrollView()
        scrollView.backgroundColor = .black
        scrollView.delegate = context.coordinator
        scrollView.minimumZoomScale = 1
        scrollView.maximumZoomScale = 4
        scrollView.showsVerticalScrollIndicator = false
        scrollView.showsHorizontalScrollIndicator = false

        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFit
        imageView.isUserInteractionEnabled = true
        imageView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(imageView)

        NSLayoutConstraint.activate([
            imageView.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
            imageView.heightAnchor.constraint(equalTo: scrollView.frameLayoutGuide.heightAnchor),
            imageView.centerXAnchor.constraint(equalTo: scrollView.contentLayoutGuide.centerXAnchor),
            imageView.centerYAnchor.constraint(equalTo: scrollView.contentLayoutGuide.centerYAnchor)
        ])

        let doubleTap = UITapGestureRecognizer(target: context.coordinator,
                                               action: #selector(Coordinator.handleDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        imageView.addGestureRecognizer(doubleTap)

        context.coordinator.imageView = imageView
        context.coordinator.scrollView = scrollView
        context.coordinator.load(asset)
        return scrollView
    }

    func updateUIView(_ uiView: UIScrollView, context: Context) {}

    final class Coordinator: NSObject, UIScrollViewDelegate {
        weak var imageView: UIImageView?
        weak var scrollView: UIScrollView?

        func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }

        func load(_ asset: PHAsset) {
            PhotoLibraryService.shared.loadFullImage(for: asset) { [weak self] image in
                Task { @MainActor in
                    self?.imageView?.image = image
                }
            }
        }

        @objc func handleDoubleTap(_ gesture: UITapGestureRecognizer) {
            guard let scrollView else { return }
            if scrollView.zoomScale > 1 {
                scrollView.setZoomScale(1, animated: true)
            } else {
                let point = gesture.location(in: imageView)
                let size = CGSize(width: scrollView.bounds.width / 3,
                                  height: scrollView.bounds.height / 3)
                let rect = CGRect(x: point.x - size.width / 2,
                                  y: point.y - size.height / 2,
                                  width: size.width,
                                  height: size.height)
                scrollView.zoom(to: rect, animated: true)
            }
        }
    }
}
