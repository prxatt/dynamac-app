import Foundation

/// Device-local selection history. Labels, event titles and locations are never stored here.
enum IntentCategoryUsage {
    struct Entry: Codable, Equatable {
        var count: Int
        var lastUsed: Date
    }
    private static let key = "dynamac.categoryUsage.v1"

    static func load(defaults: UserDefaults = .standard) -> [String: Entry] {
        guard let data = defaults.data(forKey: key), data.count <= 65_536,
              let entries = try? JSONDecoder().decode([String: Entry].self, from: data) else { return [:] }
        return entries.filter { $0.key.count <= 128 && $0.value.count > 0 }
    }

    static func record(_ id: String, now: Date = Date(), defaults: UserDefaults = .standard) {
        guard !id.isEmpty, id.count <= 128 else { return }
        var entries = load(defaults: defaults)
        entries[id] = Entry(count: min(10_000, (entries[id]?.count ?? 0) + 1), lastUsed: now)
        let newest = entries.sorted { $0.value.lastUsed > $1.value.lastUsed }.prefix(256)
        if let data = try? JSONEncoder().encode(Dictionary(uniqueKeysWithValues: newest.map { ($0.key, $0.value) })) { defaults.set(data, forKey: key) }
    }

    static func ranked(_ ids: [String], relevant: String?, history: [String: Entry], existing: [String: Int] = [:], now: Date = Date()) -> [String] {
        func score(_ id: String) -> Double {
            let entry = history[id]
            let age = max(0, now.timeIntervalSince(entry?.lastUsed ?? .distantPast))
            let recent = entry == nil ? 0 : 4 * exp(-age / (7 * 86_400))
            let frequency = log2(1 + Double(max(0, existing[id] ?? 0) + max(0, entry?.count ?? 0)))
            return (id == relevant ? 6 : 0) + recent + frequency
        }
        return ids.enumerated().sorted {
            let a = score($0.element), b = score($1.element)
            return a == b ? $0.offset < $1.offset : a > b
        }.map(\.element)
    }
}
