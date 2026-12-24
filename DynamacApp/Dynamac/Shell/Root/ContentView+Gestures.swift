//
//  ContentView+Gestures.swift
//  Dynamac — pull down to open, swipe up to close.
//

import AppKit
import Defaults
import SwiftUI

extension ContentView {
    /// Accumulated downward pan while closed. Opens once it passes `gestureSensitivity`.
    func handleDownGesture(translation: CGFloat, phase: NSEvent.Phase) {
        guard vm.notchState == .closed else { return }

        if phase == .ended {
            withAnimation(interactiveSpring) { gestureProgress = 0 }
            return
        }

        let sensitivity = max(1, Defaults[.gestureSensitivity])
        withAnimation(interactiveSpring) {
            gestureProgress = min(1, max(0, translation / sensitivity))
        }
        if translation > sensitivity {
            hapticTick += 1
            withAnimation(interactiveSpring) { gestureProgress = 0 }
            doOpen(requireChrome: true)
        }
    }

    /// Upward drag on the open body. Closes once the distance passes `gestureSensitivity`,
    /// unless the calendar is hovered or a share is in progress.
    func handleUpGesture(translation: CGFloat, phase: NSEvent.Phase) {
        guard vm.notchState == .open,
              Defaults[.closeGestureEnabled], Defaults[.enableGestures] else { return }

        guard !vm.isHoveringCalendar, !SharingStateManager.shared.preventNotchClose else {
            withAnimation(interactiveSpring) { gestureProgress = 0 }
            return
        }

        if phase == .ended {
            withAnimation(interactiveSpring) { gestureProgress = 0 }
            return
        }

        let sensitivity = max(1, Defaults[.gestureSensitivity])
        withAnimation(interactiveSpring) {
            gestureProgress = min(1, max(0, translation / sensitivity))
        }
        if translation > sensitivity {
            hapticTick += 1
            withAnimation(closeSpring) {
                gestureProgress = 0
                vm.close()
            }
        }
    }
}
