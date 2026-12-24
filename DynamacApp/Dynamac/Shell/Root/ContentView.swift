//
//  ContentView.swift
//  Dynamac — root view of every notch panel.
//
//  One `ContentView` is hosted per panel. It paints the notch silhouette, switches
//  between the closed layout (wings, HUDs, peeks) and the open layout (header plus
//  the Home, Intent or Shelf tab), and owns hover, click, gesture and drop handling.
//  The behaviour is split across extensions in this folder.
//

import AppKit
import Defaults
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject var vm: DynamacViewModel
    @ObservedObject var coordinator = DynamacViewCoordinator.shared
    @ObservedObject var musicManager = MusicManager.shared
    @ObservedObject var batteryModel = BatteryStatusViewModel.shared
    @ObservedObject var agentsBoard = AgentsStatusBoard.shared
    @ObservedObject var focusBoard = IntentPlanBoard.shared
    @ObservedObject var cues = ClosedCueCenter.shared
    @ObservedObject var calendarManager = CalendarManager.shared

    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Default(.dynamacGlassStyle) var dynamacGlassStyle
    @Default(.useMusicVisualizer) var useMusicVisualizer
    @Namespace var albumArtNamespace

    /// Re-evaluates "a meeting starts soon" every 30 seconds without a poll of its own.
    @State var minuteTick = Date()

    // Hover. SwiftUI fires false `.onHover` exits while the shell animates between
    // sizes, so exits are gated by these latches and re-verified with global coordinates.
    @State var isHovering = false
    @State var hoverTask: Task<Void, Never>?
    @State var ignoreHoverExitUntil: Date = .distantPast
    @State var openLatchUntil: Date = .distantPast

    /// Global click-outside monitor, installed while this root view exists.
    @State var outsideClickMonitor: Any?

    /// 0...1 progress of an in-flight pan, used to scale the shell as feedback.
    @State var gestureProgress: CGFloat = 0
    @State var hapticTick = 0

    // Delayed closes, so a newer event can supersede an older one.
    @State var pendingCloseTask: Task<Void, Never>?
    @State var dropCloseTask: Task<Void, Never>?
    @State var openedByDrag = false
    /// The open tree is built (hidden) when the pointer arrives, so opening does not pay for construction.
    @State var warmOpen = false
    @State var warmReleaseTask: Task<Void, Never>?

    let interactiveSpring = DynamacAnimations.interactive
    let openSpring = DynamacAnimations.open
    let closeSpring = DynamacAnimations.close

    var isOpen: Bool { vm.notchState == .open }

    var body: some View {
        ZStack(alignment: .top) {
            notchShell
        }
        .frame(width: windowSize.width, height: windowSize.height, alignment: .top)
        .background(alignment: .top) { closedDropReceptor }
        .preferredColorScheme(DynamacGlass.preferredScheme(for: dynamacGlassStyle))
        .onExitCommand(perform: handleExitCommand)
        .alert("Could not update item", isPresented: mutationErrorPresented) {
            Button("OK", role: .cancel) { calendarManager.mutationError = nil }
        } message: {
            Text(calendarManager.mutationError ?? "Please try again.")
        }
        .onAppear { installOutsideClickMonitor() }
        .onDisappear { teardown() }
        .onReceive(Timer.publish(every: 30, on: .main, in: .common).autoconnect()) { minuteTick = $0 }
        .onReceive(NotificationCenter.default.publisher(for: .sharingDidFinish)) { _ in
            scheduleCloseAfterSharing()
        }
        .onChange(of: vm.notchState) { _, newState in
            notchStateDidChange(to: newState)
        }
        .onChange(of: vm.isBatteryPopoverActive) { _, active in
            if !active { scheduleCloseAfterSharing() }
        }
        .onChange(of: vm.anyDropZoneTargeting) { _, targeting in
            dropTargetingDidChange(targeting)
        }
        .sensoryFeedback(.alignment, trigger: hapticTick) { _, _ in Defaults[.enableHaptics] }
        .onDrop(
            of: Self.droppableTypes,
            delegate: GeneralDropTargetDelegate(
                isTargeted: $vm.generalDropTargeting,
                isPointerEligible: {
                    // Closed: the physical housing only. Open: the open chrome only.
                    vm.notchState == .closed ? pointerOverClosedDropReceptor() : pointerOverOpenChrome()
                },
                onPerformDrop: { providers in
                    vm.dropEvent = true
                    if vm.notchState == .closed {
                        // Only a closed notch changes tab; an open one stays where the user is.
                        coordinator.currentView = .shelf
                        doOpen(requireChrome: false)
                    }
                    ShelfStateViewModel.shared.load(providers)
                }
            )
        )
    }

    // MARK: Shell

    /// The painted notch: glass fill, silhouette clip, hairline edge and gesture wiring.
    private var notchShell: some View {
        shellContent
            .padding(.horizontal, isOpen ? cornerRadiusInsets.opened.top : 0)
            .padding(.top, isOpen ? 4 : 0)
            .frame(width: shellWidth)
            .frame(maxHeight: isOpen ? vm.notchSize.height : nil, alignment: .top)
            .background {
                ZStack {
                    DynamacGlassBackground(style: dynamacGlassStyle, cornerRadius: isOpen ? 22 : 6, drawsEdge: false)
                    NowPlayingStageBackdrop()
                }
            }
            .clipShape(currentNotchShape)
            .overlay {
                currentNotchShape
                    .stroke(DynamacGlass.edgeStroke(for: dynamacGlassStyle), lineWidth: 0.6)
                    .blendMode(dynamacGlassStyle.isLiquidGlass ? .screen : .normal)
                    .opacity(isOpen ? 0.7 : 0.5)
                    .allowsHitTesting(false)
            }
            .shadow(
                color: isOpen && Defaults[.enableShadow] ? Color.black.opacity(shadowOpacity) : .clear,
                radius: Defaults[.cornerRadiusScaling] ? 10 : 6
            )
            .overlay(alignment: .bottomTrailing) {
                if isOpen {
                    DynamacGlassStyleCycleButton()
                        .padding(.trailing, 10)
                        .padding(.bottom, 7)
                }
            }
            // Open: a fixed height pinned to the top. Centre alignment clipped the header
            // when Intent or Shelf content ran taller than the footprint.
            .frame(height: isOpen ? vm.notchSize.height : nil, alignment: .top)
            .clipped()
            .animation(isOpen ? openSpring : closeSpring, value: vm.notchState)
            .animation(interactiveSpring, value: closedShellWidth)
            .scaleEffect(gestureScale, anchor: .top)
            .onHover { handleHover($0) }
            .onReceive(NotificationCenter.default.publisher(for: .dynamacPointerOverNotch)) { _ in
                // Click-through just enabled input under a stationary cursor: treat as enter.
                handleHover(true)
            }
            // Tap to open, closed only, limited to the painted shape. High priority so the
            // pan gesture does not swallow the first click.
            .conditionalModifier(!isOpen) { view in
                view
                    .contentShape(currentNotchShape)
                    .highPriorityGesture(
                        TapGesture().onEnded {
                            hoverTask?.cancel()
                            hoverTask = nil
                            doOpen(requireChrome: false)
                        }
                    )
            }
            .conditionalModifier(Defaults[.enableGestures] && !isOpen) { view in
                view.panGesture(direction: .down) { translation, phase in
                    handleDownGesture(translation: translation, phase: phase)
                }
            }
            // Swipe up to close, open body only. Simultaneous, never high priority, so the
            // tabs and gear keep working.
            .conditionalModifier(Defaults[.closeGestureEnabled] && Defaults[.enableGestures] && isOpen) { view in
                view.simultaneousGesture(
                    DragGesture(minimumDistance: 40)
                        .onChanged { value in
                            let up = -value.translation.height
                            guard up > 36 else { return }
                            handleUpGesture(translation: up, phase: .changed)
                        }
                        .onEnded { _ in
                            handleUpGesture(translation: 0, phase: .ended)
                        }
                )
            }
    }

    @ViewBuilder
    private var shellContent: some View {
        let openWidth = max(0, vm.notchSize.width - 2 * cornerRadiusInsets.opened.top)
        let openHeight = max(0, vm.notchSize.height - 4)
        return VStack(spacing: 0) {
            if !isOpen {
                closedLayout
                    // The wings leave at once as the shape starts to grow, and return once it is nearly closed.
                    .transition(.asymmetric(
                        insertion: .opacity.animation(DynamacMotion.easeOut(0.18).delay(0.14)),
                        removal: .opacity.animation(DynamacMotion.easeOut(0.07))))
            }
            // One slot for the open tree, so it keeps its identity (and its built views) from warm-up to open.
            if isOpen || warmOpen {
                // Laid out once at its final size; only the window onto it grows. Resizing the content every frame
                // of the animation is what made opening stutter.
                VStack(spacing: 0) { openLayout }
                    .frame(width: openWidth, height: openHeight, alignment: .top)
                    // The content trails the shape: it arrives after the shape is well under way and leaves first.
                    .scaleEffect(isOpen || reduceMotion ? 1 : 0.985, anchor: .top)
                    .opacity(isOpen ? 1 : 0)
                    .animation(isOpen ? DynamacMotion.easeOut(reduceMotion ? 0.12 : 0.28).delay(reduceMotion ? 0 : 0.07)
                                      : DynamacMotion.easeOut(0.09), value: isOpen)
                    .frame(width: isOpen ? openWidth : 0, height: isOpen ? openHeight : 0, alignment: .top)
                    .clipped()
                    .allowsHitTesting(isOpen)
                    .accessibilityHidden(!isOpen)
            }
        }
    }

    var currentNotchShape: NotchShape {
        let radii = Defaults[.cornerRadiusScaling] && isOpen
            ? cornerRadiusInsets.opened
            : cornerRadiusInsets.closed
        return NotchShape(topCornerRadius: radii.top, bottomCornerRadius: radii.bottom)
    }

    private var shadowOpacity: Double {
        switch dynamacGlassStyle {
        case .solidDark: 0.45
        case .liquidDark: 0.35
        default: 0.18
        }
    }

    /// Pull-down feedback grows the closed shell a touch; a swipe-up shrinks the open
    /// one, never below 60 percent.
    private var gestureScale: CGFloat {
        isOpen ? max(0.6, 1 - 0.4 * gestureProgress) : 1 + 0.06 * gestureProgress
    }

    private var shellWidth: CGFloat {
        isOpen ? vm.notchSize.width : closedShellWidth
    }

    private var mutationErrorPresented: Binding<Bool> {
        Binding(
            get: { calendarManager.mutationError != nil },
            set: { if !$0 { calendarManager.mutationError = nil } }
        )
    }

    static let droppableTypes: [UTType] = [.fileURL, .url, .utf8PlainText, .plainText, .data, .image]
}

#Preview {
    ContentView()
        .environmentObject(DynamacViewModel())
        .frame(width: windowSize.width, height: windowSize.height)
}
