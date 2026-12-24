//
//  GeneralDropTargetDelegate.swift
//  Dynamac — the drop target that covers the whole notch layout.
//

import SwiftUI
import UniformTypeIdentifiers

/// Accepts drops only while the pointer is eligible (closed: over the housing; open:
/// over the open chrome). Otherwise it cancels the proposal and never reports targeted.
struct GeneralDropTargetDelegate: DropDelegate {
    @Binding var isTargeted: Bool
    var isPointerEligible: () -> Bool
    var onPerformDrop: (([NSItemProvider]) -> Void)? = nil

    static let acceptedTypes: [UTType] = ContentView.droppableTypes

    func dropEntered(info: DropInfo) {
        isTargeted = isPointerEligible()
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        let eligible = isPointerEligible()
        isTargeted = eligible
        return DropProposal(operation: eligible ? .copy : .cancel)
    }

    func dropExited(info: DropInfo) {
        isTargeted = false
    }

    func validateDrop(info: DropInfo) -> Bool {
        isPointerEligible()
    }

    func performDrop(info: DropInfo) -> Bool {
        isTargeted = false
        guard isPointerEligible() else { return false }
        let providers = info.itemProviders(for: Self.acceptedTypes)
        guard !providers.isEmpty else { return false }
        onPerformDrop?(providers)
        return true
    }
}
