import XCTest
@testable import ObecnoEmployee

@MainActor
final class EmployeeCatchUpTests: XCTestCase {
    func testReminderChipMapsEnterAndSmartToCheckIn() {
        XCTAssertEqual(ReminderAlertRouting.chip(forType: "enter_location"), .checkIn)
        XCTAssertEqual(ReminderAlertRouting.chip(forType: "enterLocation"), .checkIn)
        XCTAssertEqual(ReminderAlertRouting.chip(forType: "smart_attendance"), .checkIn)
        XCTAssertEqual(ReminderAlertRouting.chip(forType: "smartAttendance"), .checkIn)
        XCTAssertEqual(ReminderAlertRouting.chip(forType: "check_in"), .checkIn)
        XCTAssertEqual(ReminderAlertRouting.chip(forType: "checkInMissed"), .checkIn)
    }

    func testReminderChipMapsLeaveAndLongToCheckOut() {
        XCTAssertEqual(ReminderAlertRouting.chip(forType: "leave_location"), .checkOut)
        XCTAssertEqual(ReminderAlertRouting.chip(forType: "leaveLocation"), .checkOut)
        XCTAssertEqual(ReminderAlertRouting.chip(forType: "very_long_attendance"), .checkOut)
        XCTAssertEqual(ReminderAlertRouting.chip(forType: "veryLongAttendance"), .checkOut)
        XCTAssertEqual(ReminderAlertRouting.chip(forType: "check_out_missed"), .checkOut)
    }

    func testReminderChipKeepsBreakOnReminder() {
        XCTAssertEqual(ReminderAlertRouting.chip(forType: "break_time"), .reminder)
        XCTAssertEqual(ReminderAlertRouting.chip(forType: "longerBreak"), .reminder)
    }

    func testNotificationTapOpensMatchingChip() {
        XCTAssertEqual(AlertNavigation.filter(forPayload: "enter_location"), .checkIn)
        XCTAssertEqual(AlertNavigation.filter(forPayload: "smart_attendance"), .checkIn)
        XCTAssertEqual(AlertNavigation.filter(forPayload: "leave_location"), .checkOut)
        XCTAssertEqual(AlertNavigation.filter(forPayload: "very_long_attendance"), .checkOut)
        XCTAssertEqual(AlertNavigation.filter(forPayload: "smart-checkin"), .checkIn)
        XCTAssertEqual(AlertNavigation.filter(forPayload: "smart-leave"), .checkOut)
        XCTAssertEqual(AlertNavigation.filter(forPayload: "smart-checkout"), .checkOut)
        XCTAssertEqual(AlertNavigation.filter(forPayload: "check_in"), .checkIn)
    }

    func testHolidaysCalendarSwipeDelta() {
        XCTAssertEqual(HolidaysCalendarSwipe.monthDelta(primaryVelocity: -200), 1)
        XCTAssertEqual(HolidaysCalendarSwipe.monthDelta(primaryVelocity: 200), -1)
        XCTAssertEqual(HolidaysCalendarSwipe.monthDelta(primaryVelocity: -199), 0)
        XCTAssertEqual(HolidaysCalendarSwipe.monthDelta(primaryVelocity: 50), 0)
    }

    func testOvernightOpenSessionStaysUntil24h() {
        let checkIn = Date(timeIntervalSince1970: 1_767_000_000)
        let nextMorning = checkIn.addingTimeInterval(10 * 60 * 60)
        let pastLimit = checkIn.addingTimeInterval(24 * 60 * 60)
        XCTAssertTrue(ClockSessionPolicy.keepsOpenSession(checkIn: checkIn, now: nextMorning))
        XCTAssertFalse(ClockSessionPolicy.isPastLimit(checkIn: checkIn, now: nextMorning))
        XCTAssertTrue(ClockSessionPolicy.isPastLimit(checkIn: checkIn, now: pastLimit))
    }

    func testLeaveNoteUsesFirstNonEmptyAlias() {
        let json: [String: Any] = [
            "note": "",
            "employee_note": "Family visit",
            "reason": "ignored",
        ]
        XCTAssertEqual(LeaveNoteParse.firstNonEmpty(from: json), "Family visit")
    }

    func testRetainSubmittedLeaveKeepsNoteAndDocument() {
        var request = LeaveRequest(
            id: "lv_1",
            typeId: "t1",
            typeName: "Casual",
            startDate: "2026-12-01",
            endDate: "2026-12-01",
            status: .pending,
            reason: nil,
            createdAt: "2026-12-01",
            documentName: nil,
            timeline: [],
            isLocal: false
        )
        request = LeaveNoteParse.retainSubmitted(request, note: "Typed note", documentName: "scan.pdf")
        XCTAssertEqual(request.reason, "Typed note")
        XCTAssertEqual(request.documentName, "scan.pdf")
    }

    func testPendingLeaveUpdateUsesPutPath() {
        XCTAssertEqual(LeaveUpdateAPI.path(for: "42"), "/employee/leaves/42")
        XCTAssertEqual(LeaveUpdateAPI.method, "PUT")
    }

    func testFirstLoginRequiresLocationNotificationsAndMotion() {
        XCTAssertFalse(
            PermissionGate.firstLoginReady(location: true, notifications: true, motion: false)
        )
        XCTAssertTrue(
            PermissionGate.firstLoginReady(location: true, notifications: true, motion: true)
        )
    }

    func testAttendanceDayRoutingMatchesFlutter() {
        XCTAssertEqual(
            AttendanceDayRouting.destination(
                classification: .holiday,
                hasPunches: false,
                hasPendingAdd: false,
                decidedLeave: false
            ),
            .holiday
        )
        XCTAssertEqual(
            AttendanceDayRouting.destination(
                classification: .absent,
                hasPunches: false,
                hasPendingAdd: true,
                decidedLeave: false
            ),
            .details
        )
        XCTAssertEqual(
            AttendanceDayRouting.destination(
                classification: .leave,
                hasPunches: false,
                hasPendingAdd: false,
                decidedLeave: true
            ),
            .leaveDetail
        )
        XCTAssertEqual(
            AttendanceDayRouting.destination(
                classification: .absent,
                hasPunches: false,
                hasPendingAdd: false,
                decidedLeave: false
            ),
            .overview
        )
    }

    func testJoinDeepLinkIgnoresLegalURLs() {
        XCTAssertFalse(JoinDeepLink.isJoinURL(URL(string: "obecno://terms")!))
        XCTAssertFalse(JoinDeepLink.isJoinURL(URL(string: "obecno://privacy")!))
        XCTAssertTrue(JoinDeepLink.isJoinURL(URL(string: "obecno://join?token=abc&company=Acme")!))
    }

    func testAttendanceMonthCacheRoundTripSQLite() throws {
        let userId = "cache-\(UUID().uuidString)"
        let store = AttendanceHistoryStore(path: FileManager.default.temporaryDirectory
            .appendingPathComponent("attendance_offline_\(userId).db").path)
        let day = AttendanceDay(
            date: "2026-12-25",
            classification: .present,
            checkIn: "09:05 AM",
            checkOut: "06:01 PM",
            checkInLocation: "24.8,67.0",
            checkOutLocation: "Office",
            workedMinutes: 480,
            leaveType: nil,
            note: nil
        )
        try store.saveMonth(userId: userId, yearMonth: "2026-12", days: [day])
        let loaded = try store.loadMonth(userId: userId, yearMonth: "2026-12")
        XCTAssertEqual(loaded?.days.count, 1)
        XCTAssertEqual(loaded?.days.first?.checkIn, "09:05 AM")
        XCTAssertEqual(loaded?.days.first?.checkInLocation, "24.8,67.0")
        XCTAssertEqual(loaded?.days.isEmpty, false)
    }
}
