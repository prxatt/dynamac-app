import AppKit
import Defaults
import SwiftUI
import UniformTypeIdentifiers

/// The dashed tray that holds the shelf items (or the empty-state prompt).
struct ShelfTrayView: View {
    @EnvironmentObject private var vm: DynamacViewModel
    @ObservedObject private var state = ShelfStateViewModel.shared
    @ObservedObject private var selection = ShelfSelectionModel.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Default(.dynamacGlassStyle) private var glassStyle

    @State private var isTargeted = false
    @State private var isChoosing = false

    private let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
    private var isBusy: Bool { isChoosing || state.isLoading }
    private var panelAnimation: Animation? { reduceMotion ? nil : vm.animation }

    private var dropTypes: [UTType] {
        state.isEmpty ? ShelfView.dropTypes + [.image] : ShelfView.dropTypes
    }

    var body: some View {
        ZStack {
            if state.isEmpty {
                emptyState.transition(.opacity)
            } else {
                itemRow.transition(.opacity)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            shape
                .strokeBorder(
                    isTargeted
                        ? Color.effectiveAccent.opacity(0.9)
                        : DynamacChrome.primaryLabel(for: glassStyle).opacity(0.28),
                    style: StrokeStyle(lineWidth: 1, dash: [5]))
                .contentShape(shape)
                .onTapGesture { selection.clear() }
        }
        .overlay(alignment: .topTrailing) {
            if !state.isEmpty { addButton }
        }
        .animation(panelAnimation, value: state.isEmpty)
        .animation(panelAnimation, value: isTargeted)
        .onDrop(of: dropTypes, isTargeted: $isTargeted) { providers in
            guard !selection.isDragging, !providers.isEmpty else { return false }
            vm.dropEvent = true
            state.load(providers)
            return true
        }
        .onChange(of: isTargeted) { _, targeted in vm.dragDetectorTargeting = targeted }
        .onChange(of: state.items) { _, items in
            selection.prune(keeping: Set(items.map(\.id)))
        }
        .onChange(of: selection.selectedIDs) { _, _ in ShelfQuickLook.shared.selectionDidChange() }
    }

    // MARK: Empty

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "plus")
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(DynamacChrome.secondaryLabel(for: glassStyle))
                .accessibilityHidden(true)
            Button(action: chooseFiles) {
                Text("Drop or choose files")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(DynamacChrome.primaryLabel(for: glassStyle))
            }
            .buttonStyle(.plain)
            .disabled(isBusy)
            Text("Keep them within reach. Drag out when you're ready.")
                .font(.system(size: 11))
                .foregroundStyle(DynamacChrome.secondaryLabel(for: glassStyle))
                .multilineTextAlignment(.center)
        }
    }

    // MARK: Items

    private var itemRow: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(state.items) { item in
                    ShelfItemView(item: item)
                        .transition(.scale(scale: 0.92).combined(with: .opacity))
                }
            }
            .padding(.vertical, 2)
        }
        .scrollIndicators(.hidden)
    }

    private var addButton: some View {
        Button(action: chooseFiles) {
            Image(systemName: "plus")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(DynamacChrome.primaryLabel(for: glassStyle))
                .frame(width: 26, height: 26)
                .background(DynamacChrome.primaryLabel(for: glassStyle).opacity(0.12), in: Circle())
        }
        .buttonStyle(.plain)
        .disabled(isBusy)
        .padding(8)
        .help("Choose files to keep on Shelf")
        .accessibilityLabel("Add files to Shelf")
    }

    // MARK: Chooser

    private func chooseFiles() {
        guard !isBusy else { return }
        isChoosing = true
        SharingStateManager.shared.beginInteraction()

        let panel = NSOpenPanel()
        panel.title = "Add files to Shelf"
        panel.prompt = "Add to Shelf"
        panel.message = "Keep files within reach in DynaMac."
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        let response = panel.runModal()
        let urls = response == .OK ? panel.urls : []

        // Import before releasing the notch so the copy can use the panel's sandbox grant.
        state.load(fileURLs: urls)
        SharingStateManager.shared.endInteraction()
        isChoosing = false
        ShelfWindowFocus.restore()
    }
}
