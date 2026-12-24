//
//  WorkoutSessionManager.swift
//  Dynamac — Focus timer.
//

import Combine
import Foundation

@MainActor
final class WorkoutSessionManager: ObservableObject {
    static let shared = WorkoutSessionManager()

    @Published private(set) var isActive = false
    @Published private(set) var isPostRun = false
    @Published var postRunNotes = ""

    private(set) var startedAt: Date?
    private(set) var endedElapsedSeconds: Int = 0
    private(set) var targetDurationSeconds: Int?
    private var autoEndTask: Task<Void, Never>?

    func start(minutes: Int? = nil) {
        guard !isActive else {
            if let minutes, minutes > 0 {
                targetDurationSeconds = minutes * 60
                scheduleAutoEnd()
            }
            return
        }
        isActive = true
        isPostRun = false
        startedAt = Date()
        endedElapsedSeconds = 0
        postRunNotes = ""
        if let minutes, minutes > 0 {
            targetDurationSeconds = minutes * 60
        } else {
            targetDurationSeconds = nil
        }
        scheduleAutoEnd()
    }

    private func scheduleAutoEnd() {
        autoEndTask?.cancel()
        guard let targetDurationSeconds, let startedAt else { return }
        let remaining = TimeInterval(targetDurationSeconds) - Date().timeIntervalSince(startedAt)
        guard remaining > 0 else {
            stop()
            return
        }
        autoEndTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(remaining))
            guard !Task.isCancelled else { return }
            await MainActor.run { self?.stop() }
        }
    }

    func stop() {
        guard isActive else { return }
        endedElapsedSeconds = currentElapsedSeconds
        autoEndTask?.cancel()
        autoEndTask = nil
        targetDurationSeconds = nil
        isActive = false
        isPostRun = true
        startedAt = nil
        objectWillChange.send()
    }

    func reset() {
        autoEndTask?.cancel()
        autoEndTask = nil
        targetDurationSeconds = nil
        isActive = false
        startedAt = nil
        endedElapsedSeconds = 0
        isPostRun = false
        postRunNotes = ""
    }

    var currentElapsedSeconds: Int {
        if isActive, let startedAt {
            return max(0, Int(Date().timeIntervalSince(startedAt)))
        }
        return endedElapsedSeconds
    }

    var elapsedSeconds: Int { currentElapsedSeconds }

    var formattedElapsed: String {
        Self.format(seconds: currentElapsedSeconds)
    }

    static func format(seconds: Int) -> String {
        let clamped = max(0, seconds)
        let hours = clamped / 3600
        let minutes = (clamped % 3600) / 60
        let secs = clamped % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%02d:%02d", minutes, secs)
    }
}
