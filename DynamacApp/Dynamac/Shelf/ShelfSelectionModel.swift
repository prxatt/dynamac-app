import Combine
import Foundation

/// Process-wide selection over shelf item ids, with an anchor for shift-range selection.
@MainActor
final class ShelfSelectionModel: ObservableObject {
    static let shared = ShelfSelectionModel()

    @Published private(set) var selectedIDs: Set<UUID> = []
    /// True while a drag out of the shelf is in progress.
    @Published private(set) var isDragging = false

    private var anchorID: UUID?

    init() {}

    func isSelected(_ id: UUID) -> Bool { selectedIDs.contains(id) }

    func select(only id: UUID) {
        selectedIDs = [id]
        anchorID = id
    }

    func toggle(_ id: UUID) {
        if selectedIDs.contains(id) { selectedIDs.remove(id) } else { selectedIDs.insert(id) }
        anchorID = id
    }

    /// Selects everything between the anchor and `id` in `orderedIDs`; single-selects if the anchor is gone.
    func selectRange(to id: UUID, in orderedIDs: [UUID]) {
        guard let anchor = anchorID,
              let from = orderedIDs.firstIndex(of: anchor),
              let to = orderedIDs.firstIndex(of: id)
        else {
            select(only: id)
            return
        }
        selectedIDs = Set(orderedIDs[min(from, to)...max(from, to)])
    }

    func clear() {
        selectedIDs = []
        anchorID = nil
    }

    func prune(keeping validIDs: Set<UUID>) {
        let kept = selectedIDs.intersection(validIDs)
        if kept != selectedIDs { selectedIDs = kept }
        if let anchor = anchorID, !validIDs.contains(anchor) { anchorID = nil }
    }

    func setDragging(_ value: Bool) {
        if isDragging != value { isDragging = value }
    }

    func selectedItems(in items: [ShelfItem]) -> [ShelfItem] {
        items.filter { selectedIDs.contains($0.id) }
    }
}
