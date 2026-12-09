import SwiftUI

/// 取消删除后的九宫格重选界面
struct BatchReviewView: View {
    @EnvironmentObject private var session: CleanerSession
    @State private var detailItem: MediaItem?
    @State private var showDeleteConfirm = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 10) {
                HStack {
                    Text("重选本组")
                        .font(.headline)
                    Spacer()
                    Button("完成") { session.finishReviewing() }
                        .font(.subheadline.weight(.medium))
                }
                .padding(.horizontal, 14)
                .padding(.top, 10)

                Text("点照片可放大查看细节，点左上角圆圈切换保留/删除")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)

                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 5),
                              spacing: 4) {
                        ForEach(session.batchItems) { item in
                            cell(for: item)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.top, 4)
                }

                HStack(spacing: 10) {
                    Button {
                        session.finishBatch()
                    } label: {
                        Text("本组全部保留")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(.white)

                    Button {
                        showDeleteConfirm = true
                    } label: {
                        Text("删除已选 \(session.markedCount) 项")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                    .disabled(session.markedCount == 0)
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 10)
            }
        }
        .fullScreenCover(item: $detailItem) { item in
            MediaDetailView(itemID: item.id)
        }
        .alert("确认删除？", isPresented: $showDeleteConfirm) {
            Button("删除", role: .destructive) {
                Task { await session.confirmDeletion() }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("将从相册删除 \(session.markedCount) 项，可在「最近删除」中恢复。")
        }
    }

    private func cell(for item: MediaItem) -> some View {
        ZStack(alignment: .topLeading) {
            Button {
                detailItem = item
            } label: {
                SquareThumb(item: item, targetSize: CGSize(width: 400, height: 400))
                    .overlay {
                        if item.isMarked {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(.red, lineWidth: 2.5)
                        }
                    }
            }
            .buttonStyle(.plain)

            Button {
                session.toggleMark(itemID: item.id)
            } label: {
                Image(systemName: item.isMarked ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(item.isMarked ? Color.red : Color.white)
                    .background(Circle().fill(.black.opacity(0.35)).padding(3))
            }
            .padding(5)
        }
    }
}
