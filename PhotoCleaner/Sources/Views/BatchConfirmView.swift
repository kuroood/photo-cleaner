import SwiftUI

/// 一组处理完后的删除确认
struct BatchConfirmView: View {
    @EnvironmentObject private var session: CleanerSession
    @State private var detailItem: MediaItem?

    var body: some View {
        ZStack {
            Color.black.opacity(0.85).ignoresSafeArea()

            VStack(spacing: 18) {
                VStack(spacing: 6) {
                    Text("第 \(session.batchNumber) 组已处理完")
                        .font(.title3.weight(.semibold))
                    Text("共处理 \(session.batchItems.count) 项，标记删除 \(session.markedCount) 项")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 5),
                          spacing: 6) {
                    ForEach(session.batchItems) { item in
                        SquareThumb(item: item)
                            .overlay {
                                if item.isMarked {
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .strokeBorder(.red, lineWidth: 2.5)
                                        .allowsHitTesting(false)
                                }
                            }
                            .overlay(alignment: .topTrailing) {
                                Button {
                                    session.toggleMark(itemID: item.id)
                                } label: {
                                    Image(systemName: item.isMarked ? "checkmark.circle.fill" : "circle")
                                        .font(.system(size: 19, weight: .semibold))
                                        .foregroundStyle(item.isMarked ? Color.red : Color.white)
                                        .background(Circle().fill(.black.opacity(0.35)))
                                }
                                .buttonStyle(.plain)
                                .padding(4)
                            }
                            .contentShape(Rectangle())
                            .onTapGesture { detailItem = item }
                    }
                }
                .frame(maxHeight: 230)

                if session.isDeleting {
                    ProgressView("正在删除…")
                        .tint(.white)
                        .padding(.vertical, 8)
                } else {
                    VStack(spacing: 10) {
                        if session.markedCount > 0 {
                            Button {
                                Task { await session.confirmDeletion() }
                            } label: {
                                Label("删除这 \(session.markedCount) 项", systemImage: "trash")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.red)
                        } else {
                            Button {
                                session.finishBatch()
                            } label: {
                                Text("本组无需删除，继续")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                        }

                        Button {
                            session.startReviewing()
                        } label: {
                            Text("返回重选")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .tint(.white)
                    }
                }

                Text("点右上角圆圈勾选/取消，点照片可放大查看\n删除后进入「最近删除」，30 天内可恢复")
                    .font(.caption2)
                    .foregroundStyle(.gray)
                    .multilineTextAlignment(.center)
            }
            .padding(.vertical, 26)
            .padding(.horizontal, 16)
        }
        .fullScreenCover(item: $detailItem) { item in
            MediaDetailView(itemID: item.id)
        }
    }
}
