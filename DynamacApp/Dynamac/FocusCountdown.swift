import Foundation

/// Deadline-based work clock. Optional intervals insert breaks without consuming work minutes.
struct FocusCountdown {
    enum Phase: Equatable { case work, breakTime, finished }
    struct Snapshot: Equatable {
        var phase: Phase
        var secondsRemaining: Int
        var workSecondsRemaining: Int? = nil
    }

    let workEndsAt: Date
    let breakSeconds: Int
    private let startedAt: Date
    private let workSeconds: Int
    private let interval: Int?
    private var skippedBreakSeconds = 0

    init(workSeconds: Int, breakSeconds: Int = 0, workIntervalSeconds: Int? = nil, now: Date = Date()) {
        self.workSeconds = max(0, workSeconds)
        self.startedAt = now
        workEndsAt = now.addingTimeInterval(TimeInterval(max(0, workSeconds)))
        self.breakSeconds = max(0, breakSeconds)
        interval = workIntervalSeconds.flatMap { $0 > 0 ? $0 : nil }
    }

    func snapshot(at now: Date = Date()) -> Snapshot {
        guard let interval, breakSeconds > 0 else {
            let workLeft = workEndsAt.timeIntervalSince(now)
            if workLeft > 0 { return Snapshot(phase: .work, secondsRemaining: Int(ceil(workLeft))) }
            let breakLeft = workEndsAt.addingTimeInterval(TimeInterval(breakSeconds)).timeIntervalSince(now)
            if breakSeconds > 0, breakLeft > 0 { return Snapshot(phase: .breakTime, secondsRemaining: Int(ceil(breakLeft))) }
            return Snapshot(phase: .finished, secondsRemaining: 0)
        }
        let elapsed = max(0, now.timeIntervalSince(startedAt) + Double(skippedBreakSeconds))
        let cycleLength = interval + breakSeconds
        let cycle = Int(elapsed / Double(cycleLength))
        let consumed = cycle * interval
        guard consumed < workSeconds else { return Snapshot(phase: .finished, secondsRemaining: 0, workSecondsRemaining: 0) }
        let within = elapsed - Double(cycle * cycleLength)
        let workThisCycle = min(interval, workSeconds - consumed)
        if within < Double(workThisCycle) {
            let remaining = Int(ceil(Double(workSeconds - consumed) - within))
            return Snapshot(phase: .work, secondsRemaining: remaining, workSecondsRemaining: remaining)
        }
        if workThisCycle == interval, within < Double(cycleLength) {
            return Snapshot(phase: .breakTime, secondsRemaining: Int(ceil(Double(cycleLength) - within)),
                workSecondsRemaining: workSeconds - consumed - workThisCycle)
        }
        return Snapshot(phase: .finished, secondsRemaining: 0, workSecondsRemaining: 0)
    }

    mutating func skipCurrentBreak(at now: Date = Date()) {
        let current = snapshot(at: now)
        guard current.phase == .breakTime, interval != nil else { return }
        skippedBreakSeconds += current.secondsRemaining
    }

    /// Seconds are useful only in the final five minutes; longer clocks never contain a seconds field.
    static func displayTime(seconds: Int) -> String {
        let seconds = max(0, seconds)
        if seconds <= 300 { return String(format: "%d:%02d", seconds / 60, seconds % 60) }
        let minutes = Int(ceil(Double(seconds) / 60))
        return minutes >= 60 ? "\(minutes / 60)h \(String(format: "%02d", minutes % 60))m" : "\(minutes) min"
    }
}
