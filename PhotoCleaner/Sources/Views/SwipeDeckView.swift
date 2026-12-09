import Photos
import SwiftUI

struct SwipeDeckView: View {
    @EnvironmentObject private var session: CleanerSession
    @State private var dragOffset: CGSize = .zero
    @State private var isAnimatingOut = false

    // 双指缩放
    @State private var zoomScale: CGFloat = 1
    @State private var pinchBaseScale: CGFloat = 1
    @State private var panOffset: CGSize = .zero
    @State private var panBase: CGSize = .zero
    @State private var isPinching = false

    var body: some View {
        VStack(spacing: 10) {
            header

            GeometryReader { geo in
                ZStack {
                    if let item = session.currentItem {
                        DeckCard(item: item,
                                 size: geo.size,
                                 zoomScale: zoomScale,
                                 panOffset: panOffset) {
                            session.skipUnavailableCurrent()
                        }
                        .id(item.id)
                        .offset(dragOffset)
                        .rotationEffect(.degrees(Double(dragOffset.width / 40)))
                        .gesture(dragGesture(cardSize: geo.size))
                        .simultaneousGesture(magnifyGesture)
                    } else {
                        Text("没有可处理的照片")
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            footer
        }
        .padding(.horizontal, 14)
        .padding(.top, 10)
        .padding(.bottom, 12)
        .onChange(of: session.currentItem?.id) { _ in
            resetZoom()
        }
    }

    // MARK: - 头部/底部

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text("第 \(session.batchNumber) 组")
                    .font(.headline)
                Text("本组已处理 \(session.viewedCount)/\(session.batchCount)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text("候选池 \(session.remainingCount) 项")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var footer: some View {
        Text("上滑删除 · 左右切换 · 双指放大")
            .font(.caption2)
            .foregroundStyle(.gray)
            .frame(maxWidth: .infinity)
    }

    // MARK: - 缩放手势

    private var magnifyGesture: some Gesture {
        MagnificationGesture()
            .onChanged { value in
                isPinching = true
                zoomScale = min(4, max(1, pinchBaseScale * value))
            }
            .onEnded { value in
                zoomScale = min(4, max(1, pinchBaseScale * value))
                pinchBaseScale = zoomScale
                if zoomScale <= 1.001 {
                    zoomScale = 1
                    panOffset = .zero
                    panBase = .zero
                }
                isPinching = false
            }
    }

    private func resetZoom() {
        zoomScale = 1
        pinchBaseScale = 1
        panOffset = .zero
        panBase = .zero
    }

    // MARK: - 拖拽手势

    private func dragGesture(cardSize: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 10)
            .onChanged { value in
                guard !isAnimatingOut, !isPinching else { return }
                if zoomScale > 1.01 {
                    // 放大状态下拖动图片查看细节
                    let target = CGSize(width: panBase.width + value.translation.width,
                                        height: panBase.height + value.translation.height)
                    panOffset = clampedPan(target,
                                           scale: zoomScale,
                                           size: cardSize)
                } else {
                    dragOffset = value.translation
                }
            }
            .onEnded { value in
                guard !isAnimatingOut, !isPinching else { return }

                if zoomScale > 1.01 {
                    panBase = panOffset
                    return
                }

                let t = value.translation
                if t.height < -110, abs(t.width) < 130 {
                    animateOut(to: CGSize(width: 0, height: -900)) { session.markCurrent() }
                } else if t.width < -80 {
                    animateOut(to: CGSize(width: -800, height: 0)) { session.skipCurrent() }
                } else if t.width > 80 {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        dragOffset = .zero
                    }
                    session.goBack()
                } else {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        dragOffset = .zero
                    }
                }
            }
    }

    private func clampedPan(_ offset: CGSize, scale: CGFloat, size: CGSize) -> CGSize {
        let maxX = max(0, size.width * (scale - 1) / 2)
        let maxY = max(0, size.height * (scale - 1) / 2)
        return CGSize(width: min(max(offset.width, -maxX), maxX),
                      height: min(max(offset.height, -maxY), maxY))
    }

    private func animateOut(to target: CGSize, action: @escaping @MainActor () -> Void) {
        isAnimatingOut = true
        withAnimation(.easeOut(duration: 0.2)) {
            dragOffset = target
        }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 210_000_000)
            action()
            dragOffset = .zero
            isAnimatingOut = false
        }
    }
}

private struct DeckCard: View {
    let item: MediaItem
    let size: CGSize
    let zoomScale: CGFloat
    let panOffset: CGSize
    let onUnavailable: () -> Void

    var body: some View {
        ZStack(alignment: .topLeading) {
            ZStack {
                Color.black
                AssetPreview(asset: item.asset, targetSize: size, onUnavailable: onUnavailable)
                    .scaleEffect(zoomScale)
                    .offset(panOffset)
            }
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))

            HStack(spacing: 6) {
                badge(item.kindLabel)
                if item.isMarked {
                    badge("已标记删除", color: .red)
                }
                Spacer()
                if item.isVideo {
                    badge(durationText)
                }
            }
            .padding(12)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(item.isMarked ? Color.red : Color.white.opacity(0.08),
                              lineWidth: item.isMarked ? 2 : 1)
        }
    }

    private var durationText: String {
        let total = Int(item.asset.duration.rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    private func badge(_ text: String, color: Color = .black.opacity(0.55)) -> some View {
        Text(text)
            .font(.caption2.weight(.medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(color, in: Capsule())
    }
}
