import Defaults
import SwiftUI
import UniformTypeIdentifiers

/// One cell in the tray. All pointer handling lives in `ShelfCellSurface`.
struct ShelfItemView: View {
    let item: ShelfItem

    @EnvironmentObject private var vm: DynamacViewModel
    @ObservedObject private var selection = ShelfSelectionModel.shared
    @ObservedObject private var state = ShelfStateViewModel.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Default(.dynamacGlassStyle) private var glassStyle

    @State private var presentation: ShelfItemPresentation?
    @State private var finderIcon: NSImage?
    @State private var thumbnail: NSImage?
    @State private var dragImage: NSImage?
    @State private var isDropTargeted = false
    @State private var debouncedTargeted = false
    @State private var debounce: Task<Void, Never>?

    private var isSelected: Bool { selection.isSelected(item.id) }
    private var accent: Color { .effectiveAccent }

    private var cellAnimation: Animation? {
        reduceMotion ? nil : .easeInOut(duration: 0.1)
    }

    var body: some View {
        VStack(spacing: 6) {
            iconArea
                .frame(width: 100, height: 88)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .shadow(color: .black.opacity(0.22), radius: 4, y: 2)

            Text(presentation?.name ?? "")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(DynamacChrome.primaryLabel(for: glassStyle))
                .multilineTextAlignment(.center)
                .truncationMode(.middle)
                .lineLimit(2)
                .frame(width: 100)

            Text(presentation?.caption ?? "")
                .font(.system(size: 10))
                .foregroundStyle(DynamacChrome.secondaryLabel(for: glassStyle))
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 5)
        .frame(width: 112)
        .background(cellFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerSize: CGSize(width: 12, height: 12), style: .continuous)
                .strokeBorder(accent, lineWidth: strokeWidth)
                .opacity(strokeWidth > 0 ? 1 : 0)
        }
        .animation(cellAnimation, value: isSelected)
        .animation(cellAnimation, value: debouncedTargeted)
        .overlay { ShelfCellSurface(item: item, dragImage: dragImage) }
        .onDrop(of: ShelfView.dropTypes, isTargeted: $isDropTargeted) { providers in
            if selection.isDragging { return false }
            vm.dropEvent = true
            state.load(providers)
            return true
        }
        .onChange(of: isDropTargeted) { _, targeted in
            debounce?.cancel()
            debounce = Task {
                try? await Task.sleep(for: .milliseconds(50))
                guard !Task.isCancelled else { return }
                debouncedTargeted = targeted
                vm.dragDetectorTargeting = targeted
            }
        }
        .task(id: item) { await load() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityName)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(named: "Open") {
            ShelfActions(items: [item], anchor: nil).open()
        }
        .accessibilityAction(named: "Remove") { state.remove(item) }
    }

    private var accessibilityName: Text {
        let name = presentation?.name ?? ""
        let caption = presentation?.caption ?? ""
        return Text(name.isEmpty ? caption : "\(name), \(caption)")
    }

    private var strokeWidth: CGFloat {
        if debouncedTargeted { return 3 }
        return isSelected ? 2 : 0
    }

    private var cellFill: Color {
        if debouncedTargeted { return accent.opacity(0.25) }
        if isSelected { return accent.opacity(0.15) }
        return DynamacChrome.primaryLabel(for: glassStyle).opacity(0.05)
    }

    // MARK: Icon

    @ViewBuilder
    private var iconArea: some View {
        switch item.kind {
        case .file:
            if let image = thumbnail ?? finderIcon {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFit()
                    .padding(4)
            } else {
                placeholder(symbol: "questionmark")
            }
        case .text:
            placeholder(symbol: "text.alignleft")
        case .link:
            placeholder(symbol: "link")
        }
    }

    private func placeholder(symbol: String) -> some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(.white)
            .frame(width: 64, height: 80)
            .overlay {
                Image(systemName: symbol)
                    .font(.system(size: 24, weight: .regular))
                    .foregroundStyle(Color.black.opacity(0.55))
            }
            .frame(width: 100, height: 88)
    }

    // MARK: Loading

    private func load() async {
        let url = item.isFile ? state.resolveFileURL(for: item) : nil
        let made = ShelfItemPresentation.make(for: item, fileURL: url)
        presentation = made
        guard let url else {
            finderIcon = nil
            thumbnail = nil
            dragImage = nil
            return
        }
        finderIcon = NSWorkspace.shared.icon(forFile: url.path)
        thumbnail = nil
        refreshDragImage(name: made.name)
        if let image = await ShelfThumbnailStore.shared.thumbnail(for: url), !Task.isCancelled {
            thumbnail = image
            refreshDragImage(name: made.name)
        }
    }

    private func refreshDragImage(name: String) {
        let source: NSImage? = thumbnail ?? finderIcon
        if let source { dragImage = DragPreviewView.render(icon: source, name: name) }
    }
}
