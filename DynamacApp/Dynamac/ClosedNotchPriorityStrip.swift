//
//  ClosedNotchPriorityStrip.swift
//  Closed-notch routing — music / face only. Agent gems live in music wings, not here.
//

import Defaults
import SwiftUI

struct ClosedNotchRoutingLayer<Music: View, Face: View, Status: View>: View {
    let closedNotchWidth: CGFloat
    let effectiveHeight: CGFloat
    let musicPlaying: Bool
    let musicLiveEnabled: Bool
    let showFace: Bool
    var statusEnabled = false
    /// The status is urgent enough to take the notch from Now Playing (`ClosedStatusPolicy.outranksMusic`).
    var statusOutranksMusic = false
    @ViewBuilder let status: () -> Status
    @ViewBuilder let music: () -> Music
    @ViewBuilder let face: () -> Face

    @ObservedObject private var board = IntentPlanBoard.shared

    var body: some View {
        Group {
            if let focus = ClosedFocusPresentation.make(board: board) {
                ClosedFocusWings(presentation: focus, closedNotchWidth: closedNotchWidth, effectiveHeight: effectiveHeight)
            } else if statusEnabled && statusOutranksMusic {
                status()
            } else if musicPlaying && musicLiveEnabled {
                music()
                    .frame(alignment: .center)
            } else if statusEnabled {
                status()
            } else if showFace {
                face()
            } else {
                PhysicalNotchPlug(width: closedNotchWidth, height: effectiveHeight)
            }
        }
    }
}
