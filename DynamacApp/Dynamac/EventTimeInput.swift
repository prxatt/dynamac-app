import Foundation

enum EventTimeInput {
    static func minutes(hour: String, minute: String, afternoon: Bool) -> Int? {
        guard let h = Int(hour), let m = Int(minute), (1...12).contains(h), (0...59).contains(m) else { return nil }
        return (h % 12 + (afternoon ? 12 : 0)) * 60 + m
    }
}
