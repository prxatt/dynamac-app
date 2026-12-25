// swift-tools-version: 5.9
// Test harness for Dynamac pure-logic modules.

import PackageDescription

let package = Package(
    name: "DynamacKit",
    platforms: [.macOS(.v14)],
    targets: [
        .target(
            name: "DynamacKit",
            path: "DynamacApp/Dynamac",
            sources: [
                "DynamacTextSanitize.swift",
                "Media/AlbumPalette.swift",
                "AuraPalette.swift",
                "WorkoutSessionManager.swift",
                "AgentStatusPayload.swift",
                "AgentCompletionLedger.swift",
                "CodexSessionContext.swift",
                "CodexAccountUsagePayload.swift",
                "PlanTodoStore.swift",
                "FocusCountdown.swift",
                "FocusDurationControl.swift",
                "FocusMinuteBlocks.swift",
                "IntentCategoryUsage.swift",
                "EventTimeInput.swift",
                "LyricsTimeline.swift",
                "AccessibilityRecovery.swift",
                "AgentWindowBridgePayload.swift",
                "ClosedStatusPolicy.swift",
                "WeatherModel.swift",
                "NowPlayingEmptyState.swift",
                "ClaudeContextWindow.swift",
                "LyricsMatching.swift",
                "CalendarOccurrence.swift",
                "BoundedRead.swift",
                "AgentTranscriptActivity.swift",
                "Onboarding/OnboardingStep.swift",
                "Onboarding/OnboardingFlow.swift",
                "Settings/AccentPalette.swift",
            ]
        ),
        .testTarget(
            name: "DynamacKitTests",
            dependencies: ["DynamacKit"],
            path: "Tests/DynamacKitTests"
        ),
        .target(
            name: "ShelfStorageKit",
            path: "DynamacApp/Dynamac/Shelf",
            sources: ["ShelfFileInbox.swift", "ShelfTemporaryFiles.swift", "ShelfArchive.swift"]
        ),
        .testTarget(
            name: "ShelfStorageKitTests",
            dependencies: ["ShelfStorageKit"],
            path: "Tests/ShelfStorageKitTests"
        ),
        .target(
            name: "MusicPlaybackKit",
            path: "DynamacApp/models",
            sources: ["PlaybackState.swift"]
        ),
        .testTarget(
            name: "MusicPlaybackKitTests",
            dependencies: ["MusicPlaybackKit"],
            path: "Tests/MusicPlaybackKitTests"
        ),
        .target(
            name: "SharingLifecycleKit",
            path: "DynamacApp/Dynamac/Shell/Models",
            sources: ["SharingStateManager.swift", "SharingLifecycleDelegate.swift"]
        ),
        .testTarget(
            name: "SharingLifecycleKitTests",
            dependencies: ["SharingLifecycleKit"],
            path: "Tests/SharingLifecycleKitTests"
        ),
    ]
)
