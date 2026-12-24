//
//  ContentView+OpenLayout.swift
//  Dynamac — the open notch: header on top, then the selected tab.
//

import SwiftUI

extension ContentView {
    @ViewBuilder
    var openLayout: some View {
        // Tabs on the left, controls on the right; no centre plug in the open state.
        DynamacHeader()
            // The notch's top corners curve inward; keep the tabs and the battery clear of them.
            .padding(.horizontal, 12)
            .frame(height: max(40, vm.effectiveClosedNotchHeight + 8), alignment: .center)
            .zIndex(50)
            .allowsHitTesting(true)
            .contentShape(Rectangle())

        if coordinator.helloAnimationRunning {
            HelloAnimation {
                vm.closeHello()
            }
            .frame(maxWidth: 260, maxHeight: .infinity)
            .padding(.bottom, 10)
        } else {
            openTabContent
        }
    }

    /// One small builder per tab; the intent and shelf panels read the view model from the environment.
    @ViewBuilder
    private func openTabBody(for tab: NotchViews) -> some View {
        if tab == .home {
            NotchHomeView(albumArtNamespace: albumArtNamespace)
        } else if tab == .intent {
            IntentPanelView().environmentObject(vm)
        } else {
            ShelfView().environmentObject(vm)
        }
    }

    private var openTabContent: some View {
        VStack(spacing: 0) {
            TabContentSwitcher(current: coordinator.currentView) {
                openTabBody(for: coordinator.currentView)
            }
        }
        // Keep tab content inside the notch silhouette; it must never spill past it.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .clipped()
        .padding(.horizontal, 8)
        .padding(.bottom, 10)
        .transition(DynamacMotion.panelReveal(reduceMotion: reduceMotion))
    }
}
