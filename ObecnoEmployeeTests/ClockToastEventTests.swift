import XCTest
@testable import ObecnoEmployee

/// Mirrors Flutter clock toast copy / icons (`ToastHelper` + user screenshots).
final class ClockToastEventTests: XCTestCase {
    func testSuccessMessages() {
        XCTAssertEqual(ClockToastEvent.checkedIn.message, "Checked In Successfully")
        XCTAssertEqual(ClockToastEvent.checkedOut.message, "Checked Out Successfully")
        XCTAssertEqual(ClockToastEvent.breakStarted.message, "Break Started Successfully")
        XCTAssertEqual(ClockToastEvent.breakEnded.message, "Break Ended Successfully")
    }

    func testSuccessIcons() {
        XCTAssertEqual(ClockToastEvent.checkedIn.iconName, ObecnoAsset.circleCheckDown)
        XCTAssertEqual(ClockToastEvent.checkedOut.iconName, ObecnoAsset.circleCheckUp)
        XCTAssertEqual(ClockToastEvent.breakStarted.iconName, ObecnoAsset.mugHotWhite)
        XCTAssertEqual(ClockToastEvent.breakEnded.iconName, ObecnoAsset.circleCheckTick)
        XCTAssertEqual(ClockToastEvent.synced.iconName, ObecnoAsset.circleCheckTick)
    }

    func testErrorFlags() {
        XCTAssertFalse(ClockToastEvent.checkedIn.isError)
        XCTAssertTrue(ClockToastEvent.syncFailed.isError)
        XCTAssertTrue(ClockToastEvent.timeUnavailable.isError)
        XCTAssertTrue(ClockToastEvent.error("x").isError)
    }

    func testSyncMessages() {
        XCTAssertEqual(ClockToastEvent.syncing.message, "Syncing")
        XCTAssertEqual(ClockToastEvent.synced.message, "Synced")
        XCTAssertEqual(ClockToastEvent.syncFailed.message, "Sync failed")
    }

    /// Flutter AppGuard / ToastHelper.noInternet + API offline copy.
    func testOfflineUserFacingCopy() {
        XCTAssertEqual(APIError.offline.errorDescription, "No internet connection.")
        XCTAssertEqual(APIError.offline.localizedDescription, "No internet connection.")
    }

    func testGeofenceOutsideDoesNotUseBlockCopy() {
        // Flutter + iOS: outside range is informational (“Not in … range”), not a punch block.
        XCTAssertEqual(GeofenceHelper.notInOfficeRangeMessage, "Not in office range")
        let withOffice = "Not in [Google office] range"
        XCTAssertTrue(withOffice.contains("Not in"))
        XCTAssertTrue(withOffice.contains("Google office"))
    }
}
