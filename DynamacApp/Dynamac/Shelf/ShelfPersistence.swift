import Foundation
import OSLog

/// Reads and writes the shelf list at `Application Support/Dynamac/Shelf/items.json`.
struct ShelfPersistence {
    let fileURL: URL

    private static let log = Logger(subsystem: "com.dynamac.app", category: "ShelfPersistence")

    static var standard: ShelfPersistence {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return ShelfPersistence(fileURL: base
            .appendingPathComponent("Dynamac", isDirectory: true)
            .appendingPathComponent("Shelf", isDirectory: true)
            .appendingPathComponent("items.json"))
    }

    private var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    /// Whole-array decode first; otherwise keep whichever elements still decode.
    func load() -> [ShelfItem] {
        guard let data = BoundedRead.data(at: fileURL, maxBytes: 20_000_000) else { return [] }
        let decoder = self.decoder
        if let all = try? decoder.decode([ShelfItem].self, from: data) { return all }
        guard let array = (try? JSONSerialization.jsonObject(with: data)) as? [Any] else { return [] }
        return array.compactMap { element in
            guard let dictionary = element as? [String: Any],
                  JSONSerialization.isValidJSONObject(dictionary),
                  let elementData = try? JSONSerialization.data(withJSONObject: dictionary)
            else { return nil }
            return try? decoder.decode(ShelfItem.self, from: elementData)
        }
    }

    func save(_ items: [ShelfItem]) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        do {
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try encoder.encode(items).write(to: fileURL, options: .atomic)
        } catch {
            Self.log.error("Could not save shelf: \(error.localizedDescription, privacy: .public)")
        }
    }
}
