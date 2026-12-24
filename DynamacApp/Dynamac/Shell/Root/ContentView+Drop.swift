//
//  ContentView+Drop.swift
//  Dynamac — dropping files, links and text onto the notch opens the Shelf.
//

import Defaults
import SwiftUI

extension ContentView {
    /// A nearly transparent target exactly over the closed housing (a little wider and
    /// taller). Kept tight so a distant file drag never lands here.
    @ViewBuilder
    var closedDropReceptor: some View {
        if Defaults[.dynamacShelf] && vm.notchState == .closed {
            Color.black.opacity(0.001)
                .frame(
                    width: max(vm.closedNotchSize.width + 16, 1),
                    height: max(vm.effectiveClosedNotchHeight + 8, 1)
                )
                .accessibilityHidden(true)
                .onDrop(of: Self.droppableTypes, isTargeted: $vm.dragDetectorTargeting) { providers in
                    guard pointerOverClosedDropReceptor() else { return false }
                    coordinator.currentView = .shelf
                    vm.dropEvent = true
                    ShelfStateViewModel.shared.load(providers)
                    doOpen(requireChrome: false)
                    return true
                }
                .onChange(of: vm.dragDetectorTargeting) { _, targeted in
                    if targeted, pointerOverClosedDropReceptor(), let window = windowForThisNotch() {
                        NotchClickThrough.shared.forceAccept(window: window, for: 0.55, allowWhileClosed: true)
                    }
                }
        }
    }

    /// Reacts to any of the three targeting flags turning on or off.
    func dropTargetingDidChange(_ targeting: Bool) {
        dropCloseTask?.cancel()
        dropCloseTask = nil

        if targeting {
            // A new drag starts clean; an earlier drop must not keep this one open.
            vm.dropEvent = false
            // Only open from a real hit on the housing, never because a distant drag
            // grazed an oversized targeting flag.
            guard vm.notchState == .closed, pointerOverClosedDropReceptor() else { return }
            coordinator.currentView = .shelf
            openedByDrag = true
            doOpen(requireChrome: false)
            if let window = windowForThisNotch() {
                NotchClickThrough.shared.forceAccept(window: window, for: 0.55, allowWhileClosed: true)
            }
            return
        }

        guard openedByDrag else { return }
        dropCloseTask = Task {
            try? await Task.sleep(for: .milliseconds(350))
            await MainActor.run {
                guard !Task.isCancelled else { return }
                dropCloseTask = nil
                openedByDrag = false
                // A drop landed: stay open.
                if vm.dropEvent {
                    vm.dropEvent = false
                    return
                }
                // The drag left without dropping: close if nothing else holds it open.
                guard !SharingStateManager.shared.preventNotchClose,
                      !pointerOverOpenChrome() else { return }
                withAnimation(interactiveSpring) {
                    vm.close()
                }
            }
        }
    }
}
