import XCTest
@testable import DynamacKit

final class FocusCountdownTests: XCTestCase {
    let start = Date(timeIntervalSince1970: 1_700_000_000)

    func testDelayedCallbackUsesElapsedTimeInsteadOfOneTick() {
        let clock = FocusCountdown(workSeconds: 1500, breakSeconds: 300, now: start)
        XCTAssertEqual(clock.snapshot(at: start).secondsRemaining, 1500)
        XCTAssertEqual(clock.snapshot(at: start.addingTimeInterval(61)).secondsRemaining, 1439)
        XCTAssertEqual(clock.snapshot(at: start.addingTimeInterval(61.2)).secondsRemaining, 1439)
    }

    func testSleepAcrossWorkBoundaryConsumesElapsedBreakTime() {
        let clock = FocusCountdown(workSeconds: 1500, breakSeconds: 300, now: start)
        XCTAssertEqual(clock.snapshot(at: start.addingTimeInterval(1500)), .init(phase: .breakTime, secondsRemaining: 300))
        XCTAssertEqual(clock.snapshot(at: start.addingTimeInterval(1560)), .init(phase: .breakTime, secondsRemaining: 240))
        XCTAssertEqual(clock.snapshot(at: start.addingTimeInterval(1800)), .init(phase: .finished, secondsRemaining: 0))
        XCTAssertEqual(clock.snapshot(at: start.addingTimeInterval(7200)).phase, .finished)
    }

    func testCustomDurationDoesNotInventBreak() {
        let clock = FocusCountdown(workSeconds: 600, now: start)
        XCTAssertEqual(clock.snapshot(at: start.addingTimeInterval(600)).phase, .finished)
        XCTAssertEqual(FocusCountdown(workSeconds: -1, now: start).snapshot(at: start).phase, .finished)
    }
    func testTwoHourWorkHasRecurringBreaksWithoutConsumingWorkMinutes() {
        let clock = FocusCountdown(workSeconds: 7200, breakSeconds: 300, workIntervalSeconds: 1500, now: start)
        XCTAssertEqual(clock.snapshot(at: start.addingTimeInterval(1500)), .init(phase: .breakTime, secondsRemaining: 300, workSecondsRemaining: 5700))
        XCTAssertEqual(clock.snapshot(at: start.addingTimeInterval(1800)), .init(phase: .work, secondsRemaining: 5700, workSecondsRemaining: 5700))
        XCTAssertEqual(clock.snapshot(at: start.addingTimeInterval(3300)), .init(phase: .breakTime, secondsRemaining: 300, workSecondsRemaining: 4200))
        XCTAssertEqual(clock.snapshot(at: start.addingTimeInterval(5400)).workSecondsRemaining, 2700)
        XCTAssertEqual(clock.snapshot(at: start.addingTimeInterval(8400)).phase, .finished)
    }

    func testSkipRestResumesWorkAndDoesNotRemoveFutureRest() {
        var clock = FocusCountdown(workSeconds: 3600, breakSeconds: 300, workIntervalSeconds: 1500, now: start)
        clock.skipCurrentBreak(at: start.addingTimeInterval(1560))
        XCTAssertEqual(clock.snapshot(at: start.addingTimeInterval(1560)).phase, .work)
        XCTAssertEqual(clock.snapshot(at: start.addingTimeInterval(1560)).secondsRemaining, 2100)
        XCTAssertEqual(clock.snapshot(at: start.addingTimeInterval(3060)).phase, .breakTime)
        let short = FocusCountdown(workSeconds: 600, breakSeconds: 300, workIntervalSeconds: 1500, now: start)
        XCTAssertEqual(short.snapshot(at: start.addingTimeInterval(600)).phase, .finished)
    }

    func testLongDisplayOmitsSecondsAndFinalFiveMinutesShowsSeconds() {
        XCTAssertEqual(FocusCountdown.displayTime(seconds: 7200), "2h 00m")
        XCTAssertEqual(FocusCountdown.displayTime(seconds: 7199), "2h 00m")
        XCTAssertEqual(FocusCountdown.displayTime(seconds: 301), "6 min")
        XCTAssertEqual(FocusCountdown.displayTime(seconds: 300), "5:00")
        XCTAssertEqual(FocusCountdown.displayTime(seconds: 59), "0:59")
    }

    func testWakeAcrossMultipleWorkAndBreakCyclesUsesCurrentPhase() {
        let clock = FocusCountdown(workSeconds: 7200, breakSeconds: 300, workIntervalSeconds: 1500, now: start)
        // Wake during the third break, then during the final work interval.
        XCTAssertEqual(clock.snapshot(at: start.addingTimeInterval(5220)), .init(phase: .breakTime, secondsRemaining: 180, workSecondsRemaining: 2700))
        XCTAssertEqual(clock.snapshot(at: start.addingTimeInterval(7500)), .init(phase: .work, secondsRemaining: 900, workSecondsRemaining: 900))
        XCTAssertEqual(clock.snapshot(at: start.addingTimeInterval(10800)), .init(phase: .finished, secondsRemaining: 0, workSecondsRemaining: 0))
    }

}
