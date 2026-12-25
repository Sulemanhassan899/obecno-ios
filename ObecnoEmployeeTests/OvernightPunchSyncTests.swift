import XCTest
@testable import ObecnoEmployee

final class OvernightPunchSyncTests: XCTestCase {
    func testOvernightCheckoutUsesCheckInCalendarDay() {
        let checkIn = date(2026, 12, 25, 4, 52, 0)
        let punchAt = date(2026, 12, 26, 0, 55, 24)
        let apiAt = ClockOvernightPunch.apiCapturedAt(
            action: AttendanceAction.checkOut,
            punchAt: punchAt,
            sessionAnchor: checkIn
        )
        XCTAssertEqual(apiAt, date(2026, 12, 25, 0, 55, 24))
    }

    func testOvernightBreakUsesCheckInCalendarDay() {
        let checkIn = date(2026, 12, 25, 4, 52, 0)
        let punchAt = date(2026, 12, 26, 0, 56, 13)
        XCTAssertEqual(
            ClockOvernightPunch.apiCapturedAt(
                action: AttendanceAction.breakStart,
                punchAt: punchAt,
                sessionAnchor: checkIn
            ),
            date(2026, 12, 25, 0, 56, 13)
        )
        XCTAssertEqual(
            ClockOvernightPunch.apiCapturedAt(
                action: AttendanceAction.breakEnd,
                punchAt: punchAt,
                sessionAnchor: checkIn
            ),
            date(2026, 12, 25, 0, 56, 13)
        )
    }

    func testSameDayCheckoutKeepsPunchTime() {
        let checkIn = date(2026, 12, 25, 9, 0, 0)
        let punchAt = date(2026, 12, 25, 18, 1, 2)
        XCTAssertEqual(
            ClockOvernightPunch.apiCapturedAt(
                action: AttendanceAction.checkOut,
                punchAt: punchAt,
                sessionAnchor: checkIn
            ),
            punchAt
        )
    }

    func testCheckInIsNeverRemapped() {
        let punchAt = date(2026, 12, 26, 0, 10, 0)
        XCTAssertEqual(
            ClockOvernightPunch.apiCapturedAt(
                action: AttendanceAction.checkIn,
                punchAt: punchAt,
                sessionAnchor: date(2026, 12, 25, 4, 52, 0)
            ),
            punchAt
        )
    }

    func testConflict409IsNotTreatedAsOffline() {
        let conflict = APIError.http(status: 409, message: "Already closed", fieldErrors: nil)
        XCTAssertFalse(ClockPunchSyncPolicy.shouldQueueAsOffline(conflict))
        XCTAssertTrue(ClockPunchSyncPolicy.shouldQueueAsOffline(APIError.offline))
        XCTAssertTrue(ClockPunchSyncPolicy.shouldQueueAsOffline(APIError.unknown("timed out")))
    }

    func testConflict409DeadLettersWithoutRetryLikeFlutter() {
        let conflict = APIError.http(status: 409, message: "End your break first", fieldErrors: nil)
        XCTAssertTrue(ClockPunchSyncPolicy.shouldDeadLetter(conflict))
        XCTAssertFalse(ClockPunchSyncPolicy.shouldDeadLetter(APIError.offline))
        XCTAssertFalse(ClockPunchSyncPolicy.shouldDeadLetter(APIError.unknown("timed out")))
    }

    func testConflict409RevertsRefusedBreakPunch() {
        let conflict = APIError.http(status: 409, message: "Already on break", fieldErrors: nil)
        XCTAssertTrue(ClockPunchSyncPolicy.shouldRevertLocalPunch(action: AttendanceAction.breakStart, error: conflict))
        XCTAssertTrue(ClockPunchSyncPolicy.shouldRevertLocalPunch(action: AttendanceAction.breakEnd, error: conflict))
        XCTAssertTrue(ClockPunchSyncPolicy.shouldRevertLocalPunch(action: AttendanceAction.checkOut, error: conflict))
        XCTAssertFalse(ClockPunchSyncPolicy.shouldRevertLocalPunch(action: AttendanceAction.breakStart, error: APIError.offline))
    }

    private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int, _ min: Int, _ s: Int) -> Date {
        var c = DateComponents()
        c.year = y
        c.month = m
        c.day = d
        c.hour = h
        c.minute = min
        c.second = s
        return Calendar.current.date(from: c)!
    }
}
