import AVKit
import Photos
import SwiftUI
import UIKit

/// 单张照片/视频的详情：照片支持双指与双击放大，整屏居中显示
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
        ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()

            if let item {
                Group {
                    if item.isVideo {
                        videoContent
                    } else {
                        ZoomablePhotoView(asset: item.asset)
                    }
                }
                .ignoresSafeArea()

                topBar(for: item)
            } else {
                VStack(spacing: 14) {
                    Text("资源不存在")
                        .foregroundStyle(.secondary)
                    Button("关闭") { dismiss() }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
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
        .background(
            LinearGradient(colors: [Color.black.opacity(0.6), Color.clear],
                           startPoint: .top,
                           endPoint: .bottom)
        )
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
        // 避免安全区自动内边距导致图片偏移
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.showsVerticalScrollIndicator = false
        scrollView.showsHorizontalScrollIndicator = false

        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFit
        imageView.isUserInteractionEnabled = true
        imageView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(imageView)

        NSLayoutConstraint.activate([
            imageView.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            imageView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            imageView.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            imageView.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
            imageView.heightAnchor.constraint(equalTo: scrollView.frameLayoutGuide.heightAnchor)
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

        /// 缩放后把内容重新居中
        func scrollViewDidZoom(_ scrollView: UIScrollView) {
            let horizontal = max((scrollView.bounds.width - scrollView.contentSize.width) / 2, 0)
            let vertical = max((scrollView.bounds.height - scrollView.contentSize.height) / 2, 0)
            scrollView.contentInset = UIEdgeInsets(top: vertical,
                                                   left: horizontal,
                                                   bottom: vertical,
                                                   right: horizontal)
        }

        func load(_ asset: PHAsset) {
            PhotoLibraryService.shared.loadFullImage(for: asset) { [weak self] image in
                Task { @MainActor in
                    guard let self, let image else { return }
                    self.imageView?.image = image
                    if let scrollView = self.scrollView {
                        self.scrollViewDidZoom(scrollView)
                    }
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
