//
//  DynamacTextSanitize.swift
//  Word-safe truncation for agent labels and UI text.
//

import Foundation

enum DynamacTextSanitize {
    static func truncateAtWordBoundary(_ raw: String, maxChars: Int, ellipsis: Bool = true) -> String {
        let s = raw
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard maxChars > 0, s.count > maxChars else { return s }

        let end = s.index(s.startIndex, offsetBy: maxChars)
        var cut = s[..<end]
        if let lastSpace = cut.lastIndex(where: { $0.isWhitespace || $0 == "·" || $0 == "—" || $0 == "-" }) {
            cut = cut[..<lastSpace]
        }
        var out = String(cut).trimmingCharacters(in: .whitespacesAndNewlines)
        while let last = out.last, ".,;:".contains(last) {
            out.removeLast()
        }
        if out.isEmpty {
            out = String(s.prefix(max(4, maxChars - 1)))
        }
        if ellipsis, out.count < s.count {
            out += "…"
        }
        return out
    }
}
