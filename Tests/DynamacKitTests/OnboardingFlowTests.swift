import XCTest
@testable import DynamacKit

final class OnboardingFlowTests: XCTestCase {
    func testStepOrderAndSetupNumbers() {
        XCTAssertEqual(OnboardingStep.allCases.count, 12)
        XCTAssertEqual(OnboardingStep.cameraPermission.setupNumber, 1)
        XCTAssertEqual(OnboardingStep.musicPermission.setupNumber, 7)
        XCTAssertNil(OnboardingStep.welcome.setupNumber)
        XCTAssertNil(OnboardingStep.finished.setupNumber)
    }

    func testForwardAndBackAcrossAllSteps() {
        var flow = OnboardingFlow()
        XCTAssertFalse(flow.canGoBack)
        for expected in OnboardingStep.allCases.dropFirst() {
            flow.advance()
            XCTAssertEqual(flow.step, expected)
            XCTAssertTrue(flow.canGoBack)
        }
        flow.advance()
        XCTAssertEqual(flow.step, .finished)
        while flow.canGoBack { flow.goBack() }
        XCTAssertEqual(flow.step, .welcome)
    }

    func testFailedOrThrownRequestDoesNotAdvance() {
        var flow = OnboardingFlow(step: .cameraPermission)
        flow.apply(.notGranted)
        XCTAssertEqual(flow.step, .cameraPermission)
        XCTAssertEqual(flow.footnote, OnboardingFlow.notGrantedMessage)
        flow.apply(.failed("boom"))
        XCTAssertEqual(flow.step, .cameraPermission)
        XCTAssertEqual(flow.footnote, "boom")
        flow.apply(.granted)
        XCTAssertEqual(flow.step, .calendarPermission)
        XCTAssertNil(flow.footnote)
    }

    func testFlowStartedAtMusicHasNoBackAndReviewDoesNoRealWork() {
        let flow = OnboardingFlow(step: .musicPermission, isReview: true)
        XCTAssertFalse(flow.canGoBack)
        XCTAssertFalse(flow.performsRealWork)
        XCTAssertTrue(OnboardingFlow().performsRealWork)
    }
}

final class AccentPaletteTests: XCTestCase {
    func testPresetRoundTripAndMatch() throws {
        let preset = AccentPalette.presets[3]
        let data = try XCTUnwrap(AccentPalette.archive(preset.nsColor))
        let restored = try XCTUnwrap(AccentPalette.unarchive(data))
        XCTAssertEqual(AccentPalette.matchingPreset(for: restored), 3)
    }

    func testCorruptBlobFallsBackToNil() {
        XCTAssertNil(AccentPalette.unarchive(Data([1, 2, 3])))
        XCTAssertNil(AccentPalette.unarchive(nil))
    }
}
