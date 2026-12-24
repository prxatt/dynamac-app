import Combine
import Foundation

/// Short-lived reasons for the collapsed notch to grow: an agent needs you or finished, files landed on the Shelf.
/// Display only. It reads state that already exists and never changes it.
@MainActor
final class ClosedCueCenter: ObservableObject {
    static let shared = ClosedCueCenter()

    @Published private(set) var detail: ClosedStatusPolicy.DetailCue?
    @Published private(set) var shelfCount: Int?

    private var previousStates: [String: AgentRunState]?
    private var previousUnread = Set<String>()
    private var lastShelfCount: Int
    private var cancellables = Set<AnyCancellable>()
    private var detailTask: Task<Void, Never>?
    private var shelfTask: Task<Void, Never>?

    private init() {
        lastShelfCount = ShelfStateViewModel.shared.items.count
        let board = AgentsStatusBoard.shared
        board.$snapshots.combineLatest(board.$completionRevision)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.observeAgents() }
            .store(in: &cancellables)
        ShelfStateViewModel.shared.$items.map(\.count).removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] count in self?.observeShelf(count) }
            .store(in: &cancellables)
    }

    private func observeAgents() {
        let board = AgentsStatusBoard.shared
        var states: [String: AgentRunState] = [:]
        var unread = Set<String>()
        for snap in board.displayAgents {
            states[snap.id] = snap.state
            if board.hasUnviewedCompletion(for: snap) { unread.insert(snap.id) }
        }
        defer { previousStates = states; previousUnread = unread }
        // The first reading is a baseline, not news.
        guard let previous = previousStates else { return }
        for snap in board.displayAgents {
            if snap.state == .needsYou, previous[snap.id] != .needsYou {
                post(id: snap.id, kind: .needsYou, text: Self.line(snap.workDescription, fallback: "Needs you"))
                return
            }
            if unread.contains(snap.id), !previousUnread.contains(snap.id) {
                post(id: snap.id, kind: .resultReady, text: "Done · " + Self.line(snap.workDescription, fallback: snap.tool.rawValue))
                return
            }
        }
    }

    private func observeShelf(_ count: Int) {
        defer { lastShelfCount = count }
        guard count > lastShelfCount else { return }
        shelfCount = count
        shelfTask?.cancel()
        shelfTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.6))
            guard !Task.isCancelled else { return }
            self?.shelfCount = nil
        }
    }

    private func post(id: String, kind: ClosedStatusPolicy.AgentKind, text: String) {
        detail = .init(id: id, kind: kind, text: text)
        detailTask?.cancel()
        // A line is read in a glance: a finished result for 3 s, something that needs you a little longer.
        let seconds: Double = kind == .needsYou ? 4.2 : 3.0
        detailTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            self?.detail = nil
        }
    }

    private static func line(_ text: String?, fallback: String) -> String {
        let trimmed = (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !AgentsStatusBoard.isGenericStatusLabel(trimmed) else { return fallback }
        return DynamacTextSanitize.truncateAtWordBoundary(trimmed, maxChars: 30, ellipsis: true)
    }
}
