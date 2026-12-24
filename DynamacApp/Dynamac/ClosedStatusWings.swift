//
//  ClosedStatusWings.swift
//  Collapsed-notch status. The notch grows only when something needs you:
//  an agent (orb left, name and state right) or a meeting about to start.
//  Battery is not here; it gets a brief alert of its own when it runs low.
//  Rules live in ClosedStatusPolicy; this file only draws.
//

import Defaults
import SwiftUI

enum ClosedStatusStyle {
    /// Both wings share one width so the physical notch stays centered.
    /// Wide enough for the longest label shown in that mode.
    static func wingWidth(for content: ClosedStatusPolicy.Content) -> CGFloat {
        switch content {
        case .agents(let ids, _, _, _, _):
            // Exactly as wide as the orbs it holds, so nothing floats in empty space.
            let shown = max(1, min(3, ids.count))
            let cluster = CGFloat(shown * 15 - (shown - 1) * 5) + (ids.count > 3 ? 14 : 0)
            return max(46, ClosedWingMetrics.outerInset + cluster + ClosedWingMetrics.innerPad)
        case .agentDetail: return 150
        case .live, .event: return 140
        case .shelf: return 100
        case .none: return 0
        }
    }
}

struct ClosedStatusWings: View {
    let content: ClosedStatusPolicy.Content
    let closedNotchWidth: CGFloat
    let effectiveHeight: CGFloat

    @ObservedObject private var agents = AgentsStatusBoard.shared
    @ObservedObject private var board = IntentPlanBoard.shared
    @EnvironmentObject private var vm: DynamacViewModel
    @Default(.meetingProgressStyle) private var progressStyle

    /// What belongs in the wings right now. The caller uses it to size the notch.
    @MainActor
    static func content(agents: AgentsStatusBoard, board: IntentPlanBoard, eventCue: Bool, minuteTick: Date = Date(),
                        detailCue: ClosedStatusPolicy.DetailCue? = nil, shelfCount: Int? = nil) -> ClosedStatusPolicy.Content {
        let inputs = agents.displayAgents.map { snap in
            ClosedStatusPolicy.AgentInput(id: snap.id, needsYou: snap.state == .needsYou,
                                          working: snap.state == .thinking, unread: agents.hasUnviewedCompletion(for: snap))
        }
        let events = board.todayBand.events.map {
            ClosedStatusPolicy.EventInput(id: $0.id, title: $0.title, startMinutes: $0.startMinutes,
                                          endMinutes: $0.endMinutes, isAllDay: $0.isAllDay, isObservance: $0.isDayObservance)
        }
        return ClosedStatusPolicy.content(agents: inputs, events: events, nowMinutes: IntentTime.agendaNowMinutes(), eventCueEnabled: eventCue,
                                           detailCue: detailCue, shelfCueCount: shelfCount)
    }

    var body: some View {
        let width = ClosedStatusStyle.wingWidth(for: content)
        HStack(spacing: 0) {
            leading
                .padding(.leading, ClosedWingMetrics.outerInset).padding(.trailing, ClosedWingMetrics.innerPad)
                .frame(width: width, height: effectiveHeight, alignment: .center)
            PhysicalNotchPlug(width: closedNotchWidth, height: effectiveHeight)
            trailing
                .padding(.leading, ClosedWingMetrics.innerPad).padding(.trailing, ClosedWingMetrics.outerInset)
                .frame(width: width, height: effectiveHeight, alignment: .center)
        }
        .frame(height: effectiveHeight, alignment: .center)
    }

    private var agentSnap: AgentStatusSnapshot? {
        switch content {
        case .agents(let ids, _, _, _, _): return ids.first.flatMap { id in agents.displayAgents.first { $0.id == id } }
        case .agentDetail(let id, _, _): return agents.displayAgents.first { $0.id == id }
        default: return nil
        }
    }

    @ViewBuilder
    private var leading: some View {
        switch content {
        case .agents(let ids, _, _, _, _):
            // Every running agent gets its own orb, most urgent first.
            AgentOrbCluster(snaps: ids.compactMap { id in agents.displayAgents.first { $0.id == id } }, limit: 3)
        case .agentDetail:
            if let snap = agentSnap { AgentsClosedWingGem(snap: snap).frame(width: 16, height: 16) }
        case .event(_, _, let minutes):
            Button { board.jumpToIntent(); vm.open() } label: {
                HStack(spacing: 4) {
                    Image(systemName: "calendar").font(.system(size: 10, weight: .semibold))
                    Text("\(minutes)m").font(.system(size: 11, weight: .semibold, design: .rounded)).monospacedDigit()
                }
                .foregroundStyle(DynamacPalette.persimmon)
                .padding(.horizontal, 7).padding(.vertical, 3)
                .background(Capsule().fill(DynamacPalette.persimmon.opacity(0.18)))
            }
            .buttonStyle(.plain)
        case .live(let live):
            // Green from the moment it starts: a meeting under way is a different state from one approaching.
            Button { board.jumpToIntent(); vm.open() } label: { liveBadge(live) }
                .buttonStyle(.plain)
        case .shelf:
            Image(systemName: "tray.full.fill").font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
        case .none:
            EmptyView()
        }
    }

    @ViewBuilder
    private var trailing: some View {
        switch content {
        case .agentDetail(_, _, let text):
            Text(text).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white).lineLimit(1).truncationMode(.tail)
        case .live(let live):
            VStack(alignment: .trailing, spacing: 0) {
                NotchMarquee(text: live.title)
                Text(liveSubtitle(live)).font(.system(size: 10, weight: .medium)).foregroundStyle(.white.opacity(0.62))
                    .lineLimit(1).monospacedDigit()
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(live.title), in progress. \(liveSubtitle(live))")
        case .shelf(let count):
            Text(count == 1 ? "1 file" : "\(count) files").font(.system(size: 11, weight: .semibold)).foregroundStyle(.white)
        case .agents(_, let kind, let working, let needsYou, let ready):
            agentGlyph(kind: kind, count: working + needsYou + ready, snap: agentSnap)
        case .event(_, let title, let minutes):
            VStack(alignment: .trailing, spacing: 0) {
                NotchMarquee(text: title)
                Text(Self.clock(IntentTime.agendaNowMinutes() + minutes)).font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white.opacity(0.62)).lineLimit(1).monospacedDigit()
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(title) starts in \(minutes) minutes")
        case .none:
            EmptyView()
        }
    }

    @ViewBuilder
    private func liveBadge(_ live: ClosedStatusPolicy.Live) -> some View {
        if live.phase == .starting {
            // The first minutes say it plainly; after that the badge shows progress.
            Text("Now").font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(DynamacPalette.live)
                .padding(.horizontal, 8).padding(.vertical, 3)
                .background(Capsule().fill(DynamacPalette.live.opacity(0.18)))
        } else if progressStyle == .ring {
            // The ring sits around a calendar mark, so it reads as "this meeting" and not as a loose spinner.
            ZStack {
                MeetingProgressRing(progress: live.progress, size: 22)
                Image(systemName: "calendar").font(.system(size: 8, weight: .bold)).foregroundStyle(DynamacPalette.live)
            }
        } else {
            Text("\(live.minutesLeft)m").font(.system(size: 11, weight: .semibold, design: .rounded)).monospacedDigit()
                .foregroundStyle(DynamacPalette.live)
                .padding(.horizontal, 7).padding(.vertical, 3)
                .background(Capsule().fill(DynamacPalette.live.opacity(0.18)))
        }
    }

    /// What is useful once the meeting is under way: when it ends, then what follows.
    private func liveSubtitle(_ live: ClosedStatusPolicy.Live) -> String {
        switch live.phase {
        case .starting, .inSession:
            return "Until \(Self.clock(live.endMinutes))"
        case .ending:
            if let next = live.nextTitle { return "Next: \(next)" }
            return live.minutesLeft <= 1 ? "Wrapping up" : "\(live.minutesLeft) min left"
        }
    }

    /// Minutes past midnight as the user's own clock style, such as 11:30 AM or 11:30.
    static func clock(_ minutes: Int) -> String {
        let day = Calendar.current.startOfDay(for: Date())
        let date = day.addingTimeInterval(TimeInterval(minutes * 60))
        return date.formatted(date: .omitted, time: .shortened)
    }

    /// Real context remaining when the agent reports it; otherwise only what is true: working, needs you, done.
    @ViewBuilder
    private func agentGlyph(kind: ClosedStatusPolicy.AgentKind, count: Int, snap: AgentStatusSnapshot?) -> some View {
        // Only what is plainly true: working, needs you, done. Context percentages live in the open panel, labelled.
        HStack(spacing: 4) {
            switch kind {
            case .needsYou: Image(systemName: "exclamationmark").font(.system(size: 11, weight: .bold)).foregroundStyle(DynamacPalette.sunshine)
            case .resultReady: Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Color(red: 0.55, green: 0.92, blue: 0.7))
            case .working: WorkingBars()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(count) agent\(count == 1 ? "" : "s"), \(kind == .needsYou ? "needs you" : kind == .working ? "working" : "result ready")")
    }
}

/// Three small bars that rise and fall while an agent works. Still under Reduce Motion.
private struct WorkingBars: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 12, paused: reduceMotion)) { clock in
            let t = reduceMotion ? 0 : clock.date.timeIntervalSinceReferenceDate
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(0..<3, id: \.self) { i in
                    Capsule().fill(.white.opacity(0.85))
                        .frame(width: 2.5, height: 5 + 7 * CGFloat((1 + sin(t * 4 + Double(i) * 1.3)) / 2))
                }
            }.frame(height: 12, alignment: .bottom)
        }
    }
}

/// One orb per running agent, overlapped, most urgent first. Shared by the status wings and the music wings.
struct AgentOrbCluster: View {
    let snaps: [AgentStatusSnapshot]
    var limit = 3

    var body: some View {
        HStack(spacing: -5) {
            ForEach(Array(snaps.prefix(limit)), id: \.id) { snap in
                AgentsClosedWingGem(snap: snap).frame(width: 15, height: 15)
            }
            if snaps.count > limit {
                Text("+\(snaps.count - limit)").font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.8)).padding(.leading, 8)
            }
        }
    }
}

/// The other side of the notch: an agent that needs you, or one whose result is ready.
struct AgentAttentionGlyph: View {
    let kind: ClosedStatusPolicy.AgentKind

    var body: some View {
        switch kind {
        case .needsYou:
            Image(systemName: "exclamationmark").font(.system(size: 11, weight: .bold)).foregroundStyle(DynamacPalette.sunshine)
                .accessibilityLabel("An agent needs you")
        case .resultReady:
            Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Color(red: 0.55, green: 0.92, blue: 0.7))
                .accessibilityLabel("An agent finished")
        case .working:
            EmptyView()
        }
    }
}


/// While Now Playing has the whole card, the running agents wait beside the settings icon.
/// Tapping an orb brings the agent panel back with that agent selected.
struct HeaderAgentOrbs: View {
    @ObservedObject private var agents = AgentsStatusBoard.shared
    @ObservedObject private var coordinator = DynamacViewCoordinator.shared

    var body: some View {
        let rows = Array(agents.displayAgents.prefix(3))
        if !rows.isEmpty {
            HStack(spacing: -3) {
                ForEach(rows, id: \.id) { snap in
                    AgentOrbButton(snap: snap, size: 20) {
                        coordinator.agentContextSelection = snap.id
                        withAnimation(.smooth(duration: 0.3)) { Defaults[.nowPlayingOnly] = false }
                        agents.viewCompletion(for: snap)
                    }
                }
            }
            .transition(.opacity.combined(with: .scale(scale: 0.9)))
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Agents. Choose one to show the agent panel.")
        }
    }
}
