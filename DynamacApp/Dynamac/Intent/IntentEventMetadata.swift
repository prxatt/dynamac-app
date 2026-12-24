//
//  IntentEventMetadata.swift
//  Stores Intent category in EventKit notes (EventKit has no category field).
//

import Foundation

enum IntentEventMetadata {
    private static let categoryPrefix = "dynamac:intent:category="

    static func notes(for category: IntentTaskCategory, existingNotes: String? = nil) -> String {
        let meta = "\(categoryPrefix)\(category.rawValue)"
        guard let existing = existingNotes?.trimmingCharacters(in: .whitespacesAndNewlines),
              !existing.isEmpty
        else { return meta }
        let stripped = stripMetadata(from: existing)
        if let stripped, !stripped.isEmpty {
            return "\(meta)\n\(stripped)"
        }
        return meta
    }

    static func category(from notes: String?, title: String, fallback: IntentTaskCategory? = nil) -> IntentTaskCategory {
        guard let notes else {
            return fallback ?? IntentCategoryResolver.resolveCategory(hint: title)
        }
        guard let range = notes.range(of: categoryPrefix) else {
            return fallback ?? IntentCategoryResolver.resolveCategory(hint: title)
        }
        let tail = notes[range.upperBound...]
        let raw = tail.split(separator: "\n", maxSplits: 1).first.map(String.init) ?? String(tail)
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return fallback ?? IntentCategoryResolver.resolveCategory(hint: title)
        }
        return IntentTaskCategory(rawValue: trimmed)
    }

    static func stripMetadata(from notes: String) -> String? {
        let lines = notes.split(separator: "\n", omittingEmptySubsequences: false)
        let kept = lines.filter { !$0.hasPrefix(categoryPrefix) }
        let joined = kept.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return joined.isEmpty ? nil : joined
    }
}
