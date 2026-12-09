import Photos
import SwiftUI

struct SwipeDeckView: View {
    @EnvironmentObject private var session: CleanerSession
    @State private var dragOffset: CGSize = .zero
    @State private var isAnimatingOut = false

    var body: some View {
        VStack(spacing: 10) {
            header

            GeometryReader { geo in
                ZStack {
                    if let item = session.currentItem {
                        DeckCard(item: item, size: geo.size) {
                            session.skipUnavailableCurrent()
                        }
                        .id(item.id)
                        .offset(dragOffset)
                        .rotationEffect(.degrees(Double(dragOffset.width / 40)))
                        .gesture(dragGesture)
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
    }

    // MARK: - 头部

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text("第 \(session.batchNumber) 组")
                    .font(.headline)
                Text("本组已处理 \(session.batchIndices.count)/\(CleanerSession.batchSize)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text("剩余 \(session.remainingCount) 项")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var footer: some View {
        Text("上滑删除 · 左滑下一张 · 右滑上一张")
            .font(.caption2)
            .foregroundStyle(.gray)
            .frame(maxWidth: .infinity)
    }

    // MARK: - 手势

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 10)
            .onChanged { value in
                guard !isAnimatingOut else { return }
                dragOffset = value.translation
            }
            .onEnded { value in
                guard !isAnimatingOut else { return }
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
    let onUnavailable: () -> Void

    var body: some View {
        ZStack(alignment: .topLeading) {
            AssetPreview(asset: item.asset, targetSize: size, onUnavailable: onUnavailable)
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
