import XCTest
@testable import DynamacKit

final class ClosedStatusPolicyTests: XCTestCase {
    typealias P = ClosedStatusPolicy
    private func agent(_ id: String, needs: Bool = false, working: Bool = false, unread: Bool = false) -> P.AgentInput {
        .init(id: id, needsYou: needs, working: working, unread: unread)
    }
    private func event(_ id: String, start: Int, end: Int = 0, allDay: Bool = false, observance: Bool = false) -> P.EventInput {
        .init(id: id, title: id, startMinutes: start, endMinutes: end, isAllDay: allDay, isObservance: observance)
    }
    private func content(_ agents: [P.AgentInput] = [], _ events: [P.EventInput] = [], now: Int = 600, cue: Bool = true,
                         detail: P.DetailCue? = nil, shelf: Int? = nil) -> P.Content {
        P.content(agents: agents, events: events, nowMinutes: now, eventCueEnabled: cue, detailCue: detail, shelfCueCount: shelf)
    }

    func testEveryRunningAgentGetsAnOrbMostUrgentFirst() {
        let result = content([agent("a", unread: true), agent("b", working: true), agent("c", needs: true), agent("d", working: true)])
        XCTAssertEqual(result, .agents(ids: ["c", "b", "d", "a"], kind: .needsYou, working: 2, needsYou: 1, ready: 1))
    }

    func testIdleAgentsShowNothing() {
        XCTAssertEqual(content([agent("a")]), .none)
    }

    func testDetailCueExplainsAStateChangeOnlyForAKnownAgent() {
        let cue = P.DetailCue(id: "a", kind: .resultReady, text: "Fixed notch clipping")
        XCTAssertEqual(content([agent("a", unread: true)], detail: cue), .agentDetail(id: "a", kind: .resultReady, text: "Fixed notch clipping"))
        XCTAssertEqual(content([agent("b", working: true)], detail: cue), .agents(ids: ["b"], kind: .working, working: 1, needsYou: 0, ready: 0))
    }

    func testShelfCueYieldsToAnAgentThatNeedsYouButBeatsOtherWork() {
        XCTAssertEqual(content([agent("a", working: true)], shelf: 3), .shelf(count: 3))
        XCTAssertEqual(content([agent("a", needs: true)], shelf: 3), .agents(ids: ["a"], kind: .needsYou, working: 0, needsYou: 1, ready: 0))
        XCTAssertEqual(content(shelf: 0), .none)
    }

    func testLiveMeetingStaysForItsWholeLengthWithPhases() {
        let meeting = [event("m", start: 600, end: 660)]
        func live(_ left: Int, _ phase: P.Live.Phase) -> P.Content {
            .live(P.Live(id: "m", title: "m", startMinutes: 600, endMinutes: 660, minutesLeft: left, phase: phase, nextTitle: nil))
        }
        XCTAssertEqual(content([], meeting, now: 601), live(59, .starting))
        XCTAssertEqual(content([], meeting, now: 630), live(30, .inSession))
        XCTAssertEqual(content([], meeting, now: 656), live(4, .ending))
        XCTAssertEqual(content([], meeting, now: 660), .none)
    }

    func testLiveMeetingProgressAndBackToBackNext() {
        let meetings = [event("m", start: 600, end: 660), event("n", start: 665, end: 700), event("later", start: 720, end: 750)]
        guard case .live(let live) = content([], meetings, now: 645) else { return XCTFail("expected live") }
        XCTAssertEqual(live.progress, 0.75, accuracy: 0.001)
        XCTAssertEqual(live.nextTitle, "n")
        guard case .live(let alone) = content([], [event("m", start: 600, end: 660), event("later", start: 720, end: 750)], now: 645)
        else { return XCTFail("expected live") }
        XCTAssertNil(alone.nextTitle)
    }

    func testUpcomingMeetingRespectsWindowSettingAllDayAndObservances() {
        XCTAssertEqual(content([], [event("soon", start: 610, end: 640)]), .event(id: "soon", title: "soon", minutesAway: 10))
        XCTAssertEqual(content([], [event("far", start: 616, end: 640)]), .none)
        XCTAssertEqual(content([], [event("day", start: 605, allDay: true), event("holiday", start: 605, observance: true)]), .none)
        XCTAssertEqual(content([], [event("soon", start: 605, end: 640)], cue: false), .none)
    }

    func testFocusUntilNextEventRoundsDownAndIgnoresTooCloseEvents() {
        typealias F = FocusUntilPolicy
        XCTAssertEqual(F.suggestion(events: [event("review", start: 647)], nowMinutes: 600), F.Suggestion(title: "review", startMinutes: 647, minutes: 45))
        XCTAssertNil(F.suggestion(events: [event("soon", start: 608)], nowMinutes: 600))
        XCTAssertEqual(F.suggestion(events: [event("late", start: 1200)], nowMinutes: 600)?.minutes, 240)
        XCTAssertNil(F.suggestion(events: [event("day", start: 700, allDay: true), event("holiday", start: 700, observance: true)], nowMinutes: 600))
    }

    func testBatteryTones() {
        XCTAssertEqual(P.batteryTone(level: 15, isCharging: false, isPluggedIn: false, isLowPowerMode: false), .low)
        XCTAssertEqual(P.batteryTone(level: 15, isCharging: true, isPluggedIn: true, isLowPowerMode: false), .charging)
        XCTAssertEqual(P.batteryTone(level: 15, isCharging: false, isPluggedIn: false, isLowPowerMode: true), .lowPower)
        XCTAssertEqual(P.batteryTone(level: 100, isCharging: false, isPluggedIn: false, isLowPowerMode: false), .full)
    }

    func testOnlyUrgentStatusTakesTheNotchFromMusic() {
        XCTAssertTrue(P.outranksMusic(content([], [event("soon", start: 610, end: 640)])))
        XCTAssertTrue(P.outranksMusic(content([agent("a", needs: true)])))
        XCTAssertFalse(P.outranksMusic(content([agent("a", working: true)])))
        XCTAssertTrue(P.outranksMusic(content([], [event("m", start: 600, end: 660)], now: 601)))
        XCTAssertFalse(P.outranksMusic(content([], [event("m", start: 600, end: 660)], now: 630)))
        XCTAssertTrue(P.outranksMusic(content([], [event("m", start: 600, end: 660)], now: 657)))
        XCTAssertFalse(P.outranksMusic(.none))
    }
}
