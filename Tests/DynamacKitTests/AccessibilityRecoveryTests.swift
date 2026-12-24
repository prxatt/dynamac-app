import XCTest
@testable import DynamacKit

final class AccessibilityRecoveryTests: XCTestCase {
    func testGrantedAccessWinsOverInstallAndBuildWarnings() {
        XCTAssertEqual(AccessibilityRecoveryState.resolve(trusted: true, canonicalCopy: false, adHocSigned: true, awaitingGrant: true), .ready)
    }
    func testSignedInstalledCopyDoesNotPresumeStaleGrant() {
        let state = AccessibilityRecoveryState.resolve(trusted: false, canonicalCopy: true, adHocSigned: false, awaitingGrant: false)
        XCTAssertEqual(state, .needsPermission)
        XCTAssertFalse(state.hint.contains("Remove"))
        XCTAssertEqual(AccessibilityRecoveryState.resolve(trusted: false, canonicalCopy: true, adHocSigned: false, awaitingGrant: true), .waiting)
    }
    func testCopyAndAdHocWarningsStayDistinct() {
        XCTAssertEqual(AccessibilityRecoveryState.resolve(trusted: false, canonicalCopy: false, adHocSigned: true, awaitingGrant: false), .differentCopy)
        XCTAssertEqual(AccessibilityRecoveryState.resolve(trusted: false, canonicalCopy: true, adHocSigned: true, awaitingGrant: false), .adHocBuild)
    }
    func testSandboxRestrictionDoesNotSendUserToRenewAnImpossibleGrant() {
        let state = AccessibilityRecoveryState.resolve(trusted: true, canonicalCopy: true, adHocSigned: false, awaitingGrant: true, sandboxed: true)
        XCTAssertEqual(state, .sandboxRestricted)
        XCTAssertTrue(state.hint.contains("LIVE tasks"))
        XCTAssertFalse(state.hint.contains("enable"))
    }

}
