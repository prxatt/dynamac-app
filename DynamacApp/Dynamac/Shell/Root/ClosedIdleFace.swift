//
//  ClosedIdleFace.swift
//  Dynamac — the Dynamac mark shown beside the closed notch when idle.
//

import SwiftUI

struct ClosedIdleFace: View {
    @EnvironmentObject private var vm: DynamacViewModel

    var body: some View {
        let markSize = max(0, vm.effectiveClosedNotchHeight - 12)
        HStack(spacing: 0) {
            Color.clear.frame(maxWidth: .infinity)
            PhysicalNotchPlug(width: vm.closedNotchSize.width, height: vm.effectiveClosedNotchHeight)
            Image("DynamacMenuBar")
                .resizable()
                .renderingMode(.template)
                .scaledToFit()
                .foregroundStyle(.white)
                .frame(width: markSize, height: markSize)
                .frame(maxWidth: .infinity)
                .accessibilityLabel("DynaMac")
        }
        .frame(height: vm.effectiveClosedNotchHeight)
    }
}
