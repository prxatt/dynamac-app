import Foundation

extension CalendarSelectionState {
    /// Resolves the persisted choice against the calendars that currently exist.
    /// Unknown identifiers are dropped; an explicit empty set stays empty.
    func resolvedIDs(knownIDs: Set<String>) -> Set<String> {
        switch self {
        case .all: knownIDs
        case .selected(let ids): ids.intersection(knownIDs)
        }
    }

    /// The state after switching one calendar on or off.
    func toggling(_ id: String, on: Bool, knownIDs: Set<String>) -> CalendarSelectionState {
        var ids: Set<String>
        switch self {
        case .all:
            guard !on else { return .all }
            ids = knownIDs
            ids.remove(id)
        case .selected(let current):
            ids = current
            if on { ids.insert(id) } else { ids.remove(id) }
        }
        return !ids.isEmpty && ids == knownIDs ? .all : .selected(ids)
    }
}
