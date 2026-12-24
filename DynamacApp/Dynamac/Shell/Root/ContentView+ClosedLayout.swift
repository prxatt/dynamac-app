//
//  ContentView+ClosedLayout.swift
//  Dynamac — what the closed notch shows and how wide it is.
//
//  Priority of the top row: inline HUD, battery alert, inline music peek, then (when
//  no expanding view is up) focus presentation, music live activity, status wings and
//  the idle face. Peeks stack under the notch: agent cue, music line, or a HUD bar.
//

import Defaults
import SwiftUI

extension ContentView {
    // MARK: Metrics

    /// Horizontal space of one closed wing (art or spectrum), including the outer inset.
    var closedMusicWingWidth: CGFloat {
        closedWingIconSize + closedWingOuterInset + closedWingInnerPad
    }

    /// The closed silhouette's bottom flare is 14; keep icons inside both curves.
    var closedWingOuterInset: CGFloat {
        cornerRadiusInsets.closed.bottom * 0.55 + 2
    }

    var closedWingInnerPad: CGFloat { 6 }

    var closedWingIconSize: CGFloat {
        max(0, vm.effectiveClosedNotchHeight - 14)
    }

    private static let batteryAlertWingWidth: CGFloat = 96
    private static let inlineMusicWidth: CGFloat = 380
    private static let minimumPeekWidth: CGFloat = 260

    // MARK: State derived from other modules

    /// Power notices are opt-in, but a low battery earns a brief look regardless.
    var batteryAlertEnabled: Bool {
        Defaults[.showPowerStatusNotifications]
            || (Defaults[.collapsedLowBatteryAlert] && batteryModel.lowBatteryAlert)
    }

    var closedStatus: ClosedStatusPolicy.Content {
        guard Defaults[.collapsedStatusWings] else { return .none }
        let content = ClosedStatusWings.content(
            agents: agentsBoard,
            board: focusBoard,
            eventCue: Defaults[.collapsedNextEventCue],
            minuteTick: minuteTick,
            detailCue: cues.detail,
            shelfCount: cues.shelfCount
        )
        // The sentence about an agent goes under the notch (like a song); the wings stay small.
        if case .agentDetail(let id, let kind, _) = content {
            return .agents(
                ids: [id],
                kind: kind,
                working: kind == .working ? 1 : 0,
                needsYou: kind == .needsYou ? 1 : 0,
                ready: kind == .resultReady ? 1 : 0
            )
        }
        return content
    }

    /// The line shown under the closed notch when an agent needs you or finishes.
    var agentPeek: String? {
        guard vm.notchState == .closed, !vm.hideOnClosed, Defaults[.collapsedStatusWings],
              let cue = cues.detail,
              agentsBoard.displayAgents.contains(where: { $0.id == cue.id }) else { return nil }
        return cue.text
    }

    private var isClosedAndVisible: Bool {
        vm.notchState == .closed && !vm.hideOnClosed
    }

    private var hudIsInline: Bool {
        Defaults[.inlineHUD]
    }

    /// A volume/brightness-style HUD that should show on the closed notch.
    var closedHUDVisible: Bool {
        coordinator.sneakPeek.show
            && coordinator.sneakPeek.type != .music
            && vm.notchState == .closed
    }

    var inlineMusicPeekVisible: Bool {
        coordinator.expandingView.show
            && coordinator.expandingView.type == .music
            && Defaults[.sneakPeekStyles] == .inline
    }

    private var standardMusicPeekVisible: Bool {
        coordinator.sneakPeek.show
            && coordinator.sneakPeek.type == .music
            && isClosedAndVisible
            && Defaults[.sneakPeekStyles] == .standard
    }

    private var batteryAlertVisible: Bool {
        coordinator.expandingView.show
            && coordinator.expandingView.type == .battery
            && isClosedAndVisible
            && batteryAlertEnabled
    }

    // MARK: Width

    /// Closed shell width: the housing plus wings for whichever presentation is active.
    var closedShellWidth: CGFloat {
        var width = vm.closedNotchSize.width

        if closedHUDVisible && hudIsInline {
            width += 2 * 132
        } else if batteryAlertVisible {
            width += 2 * Self.batteryAlertWingWidth
        } else if inlineMusicPeekVisible && isClosedAndVisible {
            width = Self.inlineMusicWidth + 2 * closedMusicWingWidth
        } else if !coordinator.expandingView.show && isClosedAndVisible {
            if ClosedFocusPresentation.make(board: focusBoard) != nil {
                width += 2 * ClosedFocusStyle.wingWidth
            } else if musicLiveActivityActive {
                width += 2 * closedMusicWingWidth
            } else if closedStatus != .none {
                width += 2 * ClosedStatusStyle.wingWidth(for: closedStatus)
            } else if idleFaceVisible {
                width += 2 * closedMusicWingWidth
            }
        }

        // Rows under the notch need room of their own.
        if (agentPeek != nil || standardMusicPeekVisible || (closedHUDVisible && !hudIsInline)) {
            width = max(width, Self.minimumPeekWidth)
        }
        return width
    }

    var musicLiveActivityActive: Bool {
        (musicManager.isPlaying || !musicManager.isPlayerIdle) && coordinator.musicLiveActivityEnabled
    }

    var idleFaceVisible: Bool {
        !musicManager.isPlaying && musicManager.isPlayerIdle && Defaults[.showNotHumanFace]
    }

    // MARK: Layout

    @ViewBuilder
    var closedLayout: some View {
        closedTopRow
            .frame(height: vm.effectiveClosedNotchHeight)

        closedPeekRows

        if vm.chinHeight > 0 {
            // Nearly invisible, but not clear: a fully transparent strip is not hittable.
            Color.black.opacity(0.01)
                .frame(height: vm.chinHeight)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private var closedTopRow: some View {
        if vm.hideOnClosed {
            PhysicalNotchPlug(width: vm.closedNotchSize.width, height: vm.effectiveClosedNotchHeight)
        } else if closedHUDVisible && hudIsInline {
            InlineHUD(
                type: $coordinator.sneakPeek.type,
                value: $coordinator.sneakPeek.value,
                icon: $coordinator.sneakPeek.icon,
                hoverAnimation: $isHovering,
                gestureProgress: $gestureProgress
            )
        } else if batteryAlertVisible {
            batteryAlertRow
        } else if inlineMusicPeekVisible {
            ClosedMusicWings(albumArtNamespace: albumArtNamespace)
        } else if !coordinator.expandingView.show {
            ClosedNotchRoutingLayer(
                closedNotchWidth: vm.closedNotchSize.width,
                effectiveHeight: vm.effectiveClosedNotchHeight,
                musicPlaying: musicManager.isPlaying || !musicManager.isPlayerIdle,
                musicLiveEnabled: coordinator.musicLiveActivityEnabled,
                showFace: idleFaceVisible,
                statusEnabled: closedStatus != .none,
                statusOutranksMusic: ClosedStatusPolicy.outranksMusic(closedStatus),
                status: {
                    ClosedStatusWings(
                        content: closedStatus,
                        closedNotchWidth: vm.closedNotchSize.width,
                        effectiveHeight: vm.effectiveClosedNotchHeight
                    )
                },
                music: { ClosedMusicWings(albumArtNamespace: albumArtNamespace) },
                face: { ClosedIdleFace() }
            )
        } else {
            PhysicalNotchPlug(width: vm.closedNotchSize.width, height: vm.effectiveClosedNotchHeight)
        }
    }

    /// The website's charging state: a green plug on the left, the battery glyph and its number on the right.
    /// Low battery and Low Power Mode keep a short word on the left instead of the plug.
    private var batteryAlertRow: some View {
        let powered = batteryModel.isCharging || batteryModel.isPluggedIn
        let number = Int(min(max(batteryModel.levelBattery, 0), 100).rounded())
        return HStack(spacing: 0) {
            Group {
                if powered && !batteryModel.isInLowPowerMode {
                    NotchPlugGlyph()
                } else {
                    Text(batteryModel.statusText)
                        .font(.system(size: min(12, max(1, vm.effectiveClosedNotchHeight - 9)), weight: .semibold))
                        .foregroundStyle(batteryModel.isInLowPowerMode ? DynamacPalette.sunshine : .white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
            }
            .padding(.leading, ClosedWingMetrics.outerInset)
            .padding(.trailing, 6)
            .frame(width: Self.batteryAlertWingWidth, alignment: .leading)

            PhysicalNotchPlug(width: vm.closedNotchSize.width, height: vm.effectiveClosedNotchHeight)

            HStack(spacing: 7) {
                NotchBatteryGlyph(level: batteryModel.levelBattery, isCharging: batteryModel.isCharging,
                                  isPluggedIn: batteryModel.isPluggedIn, isLowPower: batteryModel.isInLowPowerMode)
                Text("\(number)")
                    .font(.system(size: 13, weight: .semibold)).monospacedDigit()
                    .foregroundStyle(powered ? DynamacPalette.live : .white)
            }
            .fixedSize()
            .scaleEffect(min(1, max(0, vm.effectiveClosedNotchHeight - 6) / 16))
            .padding(.leading, 6)
            .padding(.trailing, ClosedWingMetrics.outerInset)
            .frame(width: Self.batteryAlertWingWidth, alignment: .trailing)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Battery \(number) percent, \(batteryModel.isCharging ? "charging" : powered ? "plugged in" : "on battery")")
        }
        .opacity(vm.effectiveClosedNotchHeight > 0 ? 1 : 0)
    }

    // MARK: Peek rows

    @ViewBuilder
    private var closedPeekRows: some View {
        if let line = agentPeek {
            AgentPeekRow(text: line, kind: cues.detail?.kind ?? .resultReady)
                .padding(.bottom, 10)
                // It drops out of the notch with a little spring and leaves quickly.
                .transition(.asymmetric(
                    insertion: .scale(scale: 0.88, anchor: .top).combined(with: .opacity).combined(with: .offset(y: -6))
                        .animation(.spring(response: 0.34, dampingFraction: 0.68)),
                    removal: .opacity.animation(DynamacMotion.easeOut(0.14))))
        } else if standardMusicPeekVisible {
            MarqueeText(
                .constant(musicManager.songTitle + " - " + musicManager.artistName),
                textColor: Defaults[.playerColorTinting]
                    ? Color(nsColor: musicManager.avgColor).ensureMinimumBrightness(factor: 0.6)
                    : .gray,
                minDuration: 1,
                frameWidth: max(0, closedShellWidth - 40)
            )
            .frame(height: 22)
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
            .transition(.opacity.combined(with: .offset(y: -4)))
        } else if closedHUDVisible && !hudIsInline && !vm.hideOnClosed {
            SystemEventIndicatorModifier(
                eventType: $coordinator.sneakPeek.type,
                value: $coordinator.sneakPeek.value,
                icon: $coordinator.sneakPeek.icon,
                sendEventBack: applyHUDValue
            )
            .padding(.bottom, 8)
            .transition(.opacity.combined(with: .offset(y: -4)))
        }
    }

    /// Dragging the HUD bar sets the real level.
    private func applyHUDValue(_ value: CGFloat) {
        let writers: [SneakContentType: (CGFloat) -> Void] = [
            .volume: { VolumeManager.shared.setAbsolute(Float32($0)) },
            .brightness: { BrightnessManager.shared.setAbsolute(value: Float($0)) },
            .backlight: { KeyboardBacklightManager.shared.setAbsolute(value: Float($0)) }
        ]
        writers[coordinator.sneakPeek.type]?(value)
    }
}
