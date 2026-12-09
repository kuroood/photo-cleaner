import SwiftUI

@MainActor
final class CleanerSession: ObservableObject {
    enum Phase: Equatable {
        case loading
        case swiping
        case confirming
        case reviewing
        case finished
        case denied
    }

    static let batchSize = 10

    @Published private(set) var phase: Phase = .loading
    @Published private(set) var items: [MediaItem] = []
    /// 本次会话中尚未被抽到过的候选下标
    @Published private(set) var pool: [Int] = []
    /// 当前这一组，随机抽取的下标（最多 10 个）
    @Published private(set) var batch: [Int] = []
    /// 当前在 batch 中浏览到的位置
    @Published private(set) var position = 0
    @Published private(set) var finishedBatches = 0
    @Published private(set) var totalDeleted = 0
    @Published private(set) var isDeleting = false
    @Published var errorMessage: String?

    private let service = PhotoLibraryService.shared

    // MARK: - 计算属性

    var currentItem: MediaItem? {
        guard batch.indices.contains(position) else { return nil }
        return items[safe: batch[position]]
    }

    var batchItems: [MediaItem] { batch.compactMap { items[safe: $0] } }

    var batchCount: Int { batch.count }

    var viewedCount: Int { min(position, batch.count) }

    /// 还没被抽到过的数量
    var remainingCount: Int { pool.count }

    var batchNumber: Int { finishedBatches + 1 }

    var markedCount: Int { batchItems.filter(\.isMarked).count }

    // MARK: - 加载

    func load() async {
        phase = .loading
        let status = await service.requestAuthorization()
        switch status {
        case .authorized, .limited:
            let assets = service.fetchMedia()
            items = assets.map { MediaItem(asset: $0) }
            pool = Array(items.indices)
            batch = []
            position = 0
            finishedBatches = 0
            totalDeleted = 0
            startNextBatch()
        default:
            phase = .denied
        }
    }

    /// 从候选池中随机抽取下一组（不放回）
    private func startNextBatch() {
        batch = []
        position = 0
        guard !pool.isEmpty else {
            phase = .finished
            return
        }

        let take = min(Self.batchSize, pool.count)
        var picked: [Int] = []
        picked.reserveCapacity(take)
        for _ in 0..<take {
            picked.append(pool.remove(at: Int.random(in: 0..<pool.count)))
        }
        batch = picked
        phase = .swiping
    }

    // MARK: - 浏览

    /// 上滑：标记删除并前进
    func markCurrent() {
        guard phase == .swiping, batch.indices.contains(position) else { return }
        let index = batch[position]
        items[index].isMarked = true
        items[index].isProcessed = true
        position += 1
        evaluate()
    }

    /// 左滑：不删除，直接前进
    func skipCurrent() {
        guard phase == .swiping, batch.indices.contains(position) else { return }
        items[batch[position]].isProcessed = true
        position += 1
        evaluate()
    }

    /// 右滑：回看本组上一张
    func goBack() {
        guard phase == .swiping, position > 0 else { return }
        position -= 1
    }

    /// 本机取不到预览（仅存于 iCloud）：从本组剔除，并尽量补抽一张
    func skipUnavailableCurrent() {
        guard phase == .swiping, batch.indices.contains(position) else { return }
        batch.remove(at: position)
        if !pool.isEmpty {
            batch.append(pool.remove(at: Int.random(in: 0..<pool.count)))
        }
        evaluate()
    }

    // MARK: - 批次

    func startReviewing() {
        guard phase == .confirming else { return }
        phase = .reviewing
    }

    func finishReviewing() {
        guard phase == .reviewing else { return }
        phase = .confirming
    }

    func toggleMark(at index: Int) {
        guard items.indices.contains(index) else { return }
        items[index].isMarked.toggle()
        items[index].isProcessed = true
    }

    func toggleMark(itemID: String) {
        guard let index = items.firstIndex(where: { $0.id == itemID }) else { return }
        toggleMark(at: index)
    }

    func confirmDeletion() async {
        guard !isDeleting else { return }
        let marked = batchItems.filter(\.isMarked)
        guard !marked.isEmpty else {
            finishBatch()
            return
        }

        isDeleting = true
        defer { isDeleting = false }
        do {
            try await service.delete(marked.map(\.asset))
            totalDeleted += marked.count
            finishBatch()
        } catch {
            errorMessage = "删除失败：\(error.localizedDescription)"
        }
    }

    /// 本组结束（删除完成或全部保留），随机抽下一组
    func finishBatch() {
        batch = []
        position = 0
        finishedBatches += 1
        startNextBatch()
    }

    // MARK: - 内部

    private func evaluate() {
        if batch.isEmpty {
            startNextBatch()
        } else if position >= batch.count {
            phase = .confirming
        } else {
            phase = .swiping
        }
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
