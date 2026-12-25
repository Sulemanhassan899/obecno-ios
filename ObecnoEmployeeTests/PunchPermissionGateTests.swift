import XCTest
@testable import ObecnoEmployee

final class PunchPermissionGateTests: XCTestCase {
    func testGrantedPermissionsPunchImmediately() {
        XCTAssertEqual(
            PunchPermissionGate.action(
                locationGranted: true,
                locationDenied: false,
                motionGranted: true,
                motionDenied: false
            ),
            .punch
        )
    }

    func testNeverAskedShowsSystemDialog() {
        XCTAssertEqual(
            PunchPermissionGate.action(
                locationGranted: false,
                locationDenied: false,
                motionGranted: true,
                motionDenied: false
            ),
            .requestSystem
        )
        XCTAssertEqual(
            PunchPermissionGate.action(
                locationGranted: true,
                locationDenied: false,
                motionGranted: false,
                motionDenied: false
            ),
            .requestSystem
        )
    }

    func testDeniedOpensPermissionDialogAgain() {
        XCTAssertEqual(
            PunchPermissionGate.action(
                locationGranted: false,
                locationDenied: true,
                motionGranted: true,
                motionDenied: false
            ),
            .showDeniedDialog
        )
        XCTAssertEqual(
            PunchPermissionGate.action(
                locationGranted: true,
                locationDenied: false,
                motionGranted: false,
                motionDenied: true
            ),
            .showDeniedDialog
        )
    }

    func testNeverAskedStillShowsSystemDialogWhenOtherPermissionIsDenied() {
        XCTAssertEqual(
            PunchPermissionGate.action(
                locationGranted: false,
                locationDenied: false,
                motionGranted: false,
                motionDenied: true
            ),
            .requestSystem
        )
    }
}
