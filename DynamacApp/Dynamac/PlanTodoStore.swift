//
//  PlanTodoStore.swift
//  Local plan todos — simple JSON in Application Support.
//

import Foundation
import Combine

struct PlanTodoItem: Identifiable, Codable, Equatable {
    var id: UUID
    var title: String
    var isDone: Bool
    var createdAt: Date
    var category: String?
    var timeLabel: String?
    var dayKey: String?

    init(
        id: UUID = UUID(),
        title: String,
        isDone: Bool = false,
        createdAt: Date = Date(),
        category: String? = nil,
        timeLabel: String? = nil,
        dayKey: String? = nil
    ) {
        self.id = id
        self.title = title
        self.isDone = isDone
        self.createdAt = createdAt
        self.category = category
        self.timeLabel = timeLabel
        self.dayKey = dayKey
    }
}

@MainActor
final class PlanTodoStore: ObservableObject {
    static let shared = PlanTodoStore()

    @Published private(set) var items: [PlanTodoItem] = []

    @Published private(set) var writeError: String?
    private var readFailed = false
    private let fileURL: URL

    /// Injectable storage URL keeps regression checks away from user tasks.
    init(storageURL: URL? = nil) {
        if let storageURL { fileURL = storageURL }
        else {
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            fileURL = base.appendingPathComponent("Dynamac", isDirectory: true).appendingPathComponent("plan-todos.json")
        }
        load()
    }

    func add(_ title: String, category: String? = nil, timeLabel: String? = nil, dayKey: String? = nil) -> UUID {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let components = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        let key = dayKey ?? String(format: "%04d-%02d-%02d", components.year ?? 0, components.month ?? 0, components.day ?? 0)
        let item = PlanTodoItem(
            title: trimmed.isEmpty ? "New task" : trimmed,
            category: category,
            timeLabel: timeLabel,
            dayKey: key
        )
        var next = items
        next.insert(item, at: 0)
        commit(next)
        return item.id
    }

    func update(id: UUID, title: String, category: String? = nil, timeLabel: String? = nil, dayKey: String? = nil, isDone: Bool? = nil) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var next = items
        next[i].title = trimmed
        if let category { next[i].category = category }
        next[i].timeLabel = timeLabel
        if let isDone { next[i].isDone = isDone }
        if let dayKey { next[i].dayKey = dayKey }
        commit(next)
    }

    func toggle(_ id: UUID) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        var next = items
        next[i].isDone.toggle()
        commit(next)
    }

    func remove(_ id: UUID) {
        commit(items.filter { $0.id != id })
    }

    var openItems: [PlanTodoItem] {
        items.filter { !$0.isDone }
    }

    private func load() {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        do {
            guard let data = BoundedRead.data(at: fileURL, maxBytes: 5_000_000) else { throw CocoaError(.fileReadTooLarge) }
            items = try JSONDecoder().decode([PlanTodoItem].self, from: data)
        } catch {
            readFailed = true
            writeError = "Stored tasks could not be read. The existing file has been kept intact."
        }
    }

    /// Publish only after the complete replacement reaches disk successfully.
    private func commit(_ next: [PlanTodoItem]) {
        guard !readFailed else { return }
        do {
            let data = try JSONEncoder().encode(next)
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: fileURL, options: .atomic)
            items = next
            writeError = nil
        } catch {
            writeError = "Could not save tasks. \(error.localizedDescription)"
        }
    }
}
