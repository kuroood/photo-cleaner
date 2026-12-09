import Photos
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
    @Published private(set) var cursor = 0
    /// 本批次已处理（上滑标记或左滑跳过）的条目下标；回看不重复计数。
    @Published private(set) var batchIndices: [Int] = []
    @Published private(set) var finishedBatches = 0
    @Published private(set) var totalDeleted = 0
    @Published private(set) var isDeleting = false
    @Published var errorMessage: String?

    private let service = PhotoLibraryService.shared

    // MARK: - 计算属性

    var currentItem: MediaItem? {
        guard cursor >= 0, cursor < items.count else { return nil }
        return items[cursor]
    }

    var remainingCount: Int { max(0, items.count - cursor) }

    var batchNumber: Int { finishedBatches + 1 }

    var batchItems: [MediaItem] { batchIndices.compactMap { items[safe: $0] } }

    var markedCount: Int { batchItems.filter(\.isMarked).count }

    // MARK: - 加载

    func load() async {
        phase = .loading
        let status = await service.requestAuthorization()
        switch status {
        case .authorized, .limited:
            let assets = service.fetchMedia()
            items = assets.map { MediaItem(asset: $0) }
            cursor = 0
            batchIndices = []
            finishedBatches = 0
            totalDeleted = 0
            phase = items.isEmpty ? .finished : .swiping
        default:
            phase = .denied
        }
    }

    // MARK: - 浏览

    /// 上滑：标记删除并前进
    func markCurrent() {
        guard phase == .swiping, cursor < items.count else { return }
        items[cursor].isMarked = true
        registerCurrent()
        cursor += 1
        evaluatePhase()
    }

    /// 左滑：不删除，直接前进
    func skipCurrent() {
        guard phase == .swiping, cursor < items.count else { return }
        registerCurrent()
        cursor += 1
        evaluatePhase()
    }

    /// 右滑：回看本批次上一张（不改变计数）
    func goBack() {
        guard phase == .swiping else { return }
        guard let target = batchIndices.filter({ $0 < cursor }).last else { return }
        cursor = target
    }

    /// 本机取不到预览（仅存于 iCloud）：跳过且不计入批次
    func skipUnavailableCurrent() {
        guard phase == .swiping, cursor < items.count else { return }
        cursor += 1
        evaluatePhase()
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

    /// 本组不删除（或无标记）直接进入下一组
    func finishBatch() {
        batchIndices = []
        finishedBatches += 1
        evaluatePhase()
    }

    // MARK: - 内部

    private func registerCurrent() {
        guard cursor < items.count, !batchIndices.contains(cursor) else { return }
        batchIndices.append(cursor)
        items[cursor].isProcessed = true
    }

    private func evaluatePhase() {
        if cursor >= items.count {
            phase = batchIndices.isEmpty ? .finished : .confirming
        } else if batchIndices.count >= Self.batchSize {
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
