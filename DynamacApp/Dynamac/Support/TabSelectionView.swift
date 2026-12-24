import Defaults
import SwiftUI

/// The three-tab switcher in the open notch header.
struct TabSelectionView: View {
    @EnvironmentObject private var vm: DynamacViewModel
    @ObservedObject private var coordinator = DynamacViewCoordinator.shared
    @Default(.dynamacGlassStyle) private var glassStyle
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var selectionNamespace

    private let tabs: [TabModel] = [
        TabModel(id: "home", label: "Now Playing", icon: "", view: .home),
        TabModel(id: "intent", label: "Intent", icon: "", view: .intent),
        TabModel(id: "shelf", label: "Shelf", icon: "", view: .shelf)
    ]

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(tabs.enumerated()), id: \.element.id) { index, tab in
                pill(for: tab, shortcut: index)
            }
        }
        .padding(2)
        .background(Capsule().fill(DynamacChrome.tabBarTrack(for: glassStyle)))
        .zIndex(100)
        .allowsHitTesting(true)
    }

    private func pill(for tab: TabModel, shortcut index: Int) -> some View {
        let isCurrent = coordinator.currentView == tab.view
        let accent = DynamacTabAccent.forView(tab.view)
        return Button {
            select(tab)
        } label: {
            Text(tab.label)
                .font(.system(size: 11, weight: isCurrent ? .semibold : .medium))
                .foregroundStyle(isCurrent ? accent.activeText : accent.inactiveText)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background {
                    if isCurrent {
                        Capsule()
                            .fill(accent.fill)
                            .matchedGeometryEffect(id: "selectedTab", in: selectionNamespace)
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(DynamacPressStyle(scale: 0.95))
        .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
        .help(tab.label)
        .accessibilityLabel(tab.label)
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }

    private func select(_ tab: TabModel) {
        guard vm.notchState == .open else { return }
        if coordinator.currentView == tab.view {
            vm.applyOpenSizeForCurrentView()
            pinWindowToDisplayTop()
            return
        }
        if reduceMotion {
            coordinator.currentView = tab.view
        } else {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.86)) {
                coordinator.currentView = tab.view
            }
        }
        vm.applyOpenSizeForCurrentView()
        pinWindowToDisplayTop()
    }

    /// The panel's height changes with the tab; ask the window layer to re-glue it to the top.
    private func pinWindowToDisplayTop() {
        DispatchQueue.main.async {
            (NSApp.delegate as? AppDelegate)?.adjustWindowPosition()
        }
    }
}
