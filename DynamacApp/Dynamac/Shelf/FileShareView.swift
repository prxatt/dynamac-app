import AppKit
import Defaults
import SwiftUI

/// The square Quick Share tile: click to pick files, or drop files to share them right away.
struct FileShareView: View {
    @EnvironmentObject private var vm: DynamacViewModel
    @ObservedObject private var service = QuickShareService.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Default(.quickShareProvider) private var providerID

    @State private var isTargeted = false
    @State private var isPreparing = false
    @State private var anchor = ViewAnchor.Box()

    private var provider: QuickShareProvider {
        service.availableProviders.first { $0.id == providerID } ?? .airDrop
    }

    private var isBusy: Bool { isPreparing || service.isPickerOpen }
    private let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)

    var body: some View {
        Button(action: choose) {
            ZStack {
                shape.fill(LinearGradient(
                    colors: [DynamacPalette.cobalt, Color(red: 0.03, green: 0.14, blue: 0.46)],
                    startPoint: .topLeading, endPoint: .bottomTrailing))

                VStack(spacing: 6) {
                    icon
                        .frame(width: 54, height: 54)
                        .scaleEffect(isTargeted && !reduceMotion ? 1.06 : 1)
                        .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.7), value: isTargeted)
                    Text(provider.id)
                        .font(.system(size: 15, weight: .semibold))
                        .lineLimit(1)
                    Text(isTargeted ? "Release to share" : "Drop or choose files")
                        .font(.system(size: 11))
                        .opacity(0.82)
                        .multilineTextAlignment(.center)
                }
                .foregroundStyle(.white)
                .padding(10)

                if isBusy {
                    shape.fill(.black.opacity(0.35))
                    ProgressView().controlSize(.small).tint(.white)
                }
            }
            .overlay { shape.strokeBorder(isTargeted ? Color.effectiveAccent : .white.opacity(0.14), lineWidth: 1) }
            .shadow(color: .black.opacity(0.28), radius: 8, y: 3)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .disabled(isBusy)
        .background(ViewAnchor(box: anchor))
        .task { await service.ensureDiscovered() }
        .onDrop(of: ShelfView.dropTypes + [.image], isTargeted: $isTargeted) { providers in
            guard !ShelfSelectionModel.shared.isDragging, !providers.isEmpty else { return false }
            vm.dropEvent = true
            share(dropped: providers)
            return true
        }
        .onChange(of: isTargeted) { _, targeted in vm.dropZoneTargeting = targeted }
        .help(provider.isAirDrop
              ? "Drop files to AirDrop them, or click to pick files"
              : "Drop files to share them, or click to pick files")
        .accessibilityLabel(provider.isAirDrop ? "Choose files to AirDrop" : "Choose files to share")
    }

    @ViewBuilder
    private var icon: some View {
        if let data = provider.imageData, let image = NSImage(data: data) {
            Image(nsImage: image)
                .renderingMode(.original)
                .resizable()
                .scaledToFit()
        } else {
            Image(systemName: provider.isAirDrop ? "airplayaudio" : "square.and.arrow.up")
                .font(.system(size: 44, weight: .light))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func choose() {
        let target = anchor.view
        let chosen = provider
        Task { await service.showFilePicker(for: chosen, from: target) }
    }

    private func share(dropped providers: [NSItemProvider]) {
        let target = anchor.view
        let chosen = provider
        isPreparing = true
        Task {
            await service.shareDroppedFiles(providers, using: chosen, from: target)
            isPreparing = false
        }
    }
}

/// Gives SwiftUI code a handle on the AppKit view behind it, for anchoring the share picker.
struct ViewAnchor: NSViewRepresentable {
    final class Box {
        weak var view: NSView?
    }

    let box: Box

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        box.view = view
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        box.view = view
    }
}
