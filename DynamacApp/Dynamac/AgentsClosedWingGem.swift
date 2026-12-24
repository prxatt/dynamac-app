//
//  AgentsClosedWingGem.swift
//  Minimal Bauhaus agent markers for closed-notch wings — inside housing only.
//

import SwiftUI

/// Single agent marker for a closed-notch wing (liquid orb — dim idle, animated live).
struct AgentsClosedWingGem: View {
    let snap: AgentStatusSnapshot
    @EnvironmentObject private var vm: DynamacViewModel

    var body: some View {
        AgentOrbButton(
            snap: snap,
            size: AgentsBauhausStyle.closedGlyphSize
        ) {
            let coordinator = DynamacViewCoordinator.shared
            coordinator.currentView = .home
            coordinator.agentContextSelection = snap.id
            AgentsStatusBoard.shared.viewCompletion(for: snap)
            vm.open()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .accessibilityLabel("\(snap.tool.rawValue), \(snap.state.label)")
    }
}

/// Picks up to two actively working agents for left/right closed wings.
enum AgentsClosedWingLayout {
    struct Pair {
        let left: AgentStatusSnapshot?
        let right: AgentStatusSnapshot?
    }

    @MainActor
    static func wingPair(from board: AgentsStatusBoard = .shared, musicMode: Bool = false) -> Pair {
        let live = board.runningAgents
        guard !live.isEmpty else { return Pair(left: nil, right: nil) }
        if live.count >= 2 {
            return Pair(left: live[0], right: live[1])
        }
        if musicMode {
            // Music keeps album art on the left; single live agent sits on the right wing.
            return Pair(left: nil, right: live[0])
        }
        return Pair(left: live[0], right: nil)
    }
}
