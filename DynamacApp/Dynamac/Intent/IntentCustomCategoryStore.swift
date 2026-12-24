//
//  IntentCustomCategoryStore.swift
//  Persists user-created Intent categories.
//

import Foundation

enum IntentCustomCategoryStore {
    private static let fileName = "intent-custom-categories.json"

    private static var fileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = base.appendingPathComponent("Dynamac", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent(fileName)
    }

    static func load() -> [String: IntentCustomCategory] {
        guard let data = BoundedRead.data(at: fileURL, maxBytes: 1_000_000),
              let list = try? JSONDecoder().decode([IntentCustomCategory].self, from: data)
        else { return [:] }
        return Dictionary(uniqueKeysWithValues: list.map { ($0.id, $0) })
    }

    static func save(_ categories: [String: IntentCustomCategory]) {
        let list = Array(categories.values)
        guard let data = try? JSONEncoder().encode(list) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
