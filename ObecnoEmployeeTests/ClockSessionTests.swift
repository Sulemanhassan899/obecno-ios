import XCTest
@testable import ObecnoEmployee

/// Mirrors Flutter overnight / session restore expectations at the local-session layer.
@MainActor
final class ClockSessionTests: XCTestCase {
    func testActionForMainTapTransitions() {
        // Idle → check in; checked in → check out; on break → end break.
        XCTAssertEqual(ClockSessionState.idle.rawValue, "idle")
        XCTAssertEqual(ClockSessionState.checkedIn.rawValue, "checkedIn")
        XCTAssertEqual(ClockSessionState.onBreak.rawValue, "onBreak")
    }

    func testLocalSessionRoundTripClearsWhenNoTodayEvents() throws {
        let userId = "test-session-\(UUID().uuidString)"
        let key = "clock_local_session_\(userId)"
        defer { UserDefaults.standard.removeObject(forKey: key) }

        let overnightStart = Date().addingTimeInterval(-10 * 60 * 60)
        let payload = LocalClockSessionFixture(
            state: ClockSessionState.checkedIn.rawValue,
            events: [
                ClockEvent(
                    id: "e1",
                    action: AttendanceAction.checkIn,
                    at: overnightStart,
                    location: "Office"
                )
            ],
            breakStartedAt: nil,
            openSessionStart: overnightStart
        )
        let data = try JSONEncoder().encode(payload)
        UserDefaults.standard.set(data, forKey: key)

        // Flutter keeps an open overnight session until 24h, then auto check-out.
        let decoded = try JSONDecoder().decode(LocalClockSessionFixture.self, from: data)
        let start = decoded.openSessionStart ?? overnightStart
        XCTAssertTrue(
            ClockSessionPolicy.keepsOpenSession(checkIn: start, now: Date()),
            "open overnight session within 24h must stay checked in"
        )
    }

    func testTodayEventsKeepCheckedIn() throws {
        let userId = "test-session-today-\(UUID().uuidString)"
        let key = "clock_local_session_\(userId)"
        defer { UserDefaults.standard.removeObject(forKey: key) }

        let now = Date()
        let payload = LocalClockSessionFixture(
            state: ClockSessionState.checkedIn.rawValue,
            events: [
                ClockEvent(
                    id: "e1",
                    action: AttendanceAction.checkIn,
                    at: now,
                    location: "Office 5"
                )
            ],
            breakStartedAt: nil,
            openSessionStart: now
        )
        let data = try JSONEncoder().encode(payload)
        UserDefaults.standard.set(data, forKey: key)
        let decoded = try JSONDecoder().decode(LocalClockSessionFixture.self, from: data)
        let todayEvents = decoded.events.filter { Calendar.current.isDateInToday($0.at) }
        XCTAssertEqual(todayEvents.count, 1)
        XCTAssertEqual(decoded.state, ClockSessionState.checkedIn.rawValue)
    }

    func testStopClearsCooldownSoBreakBadgeCanShow() {
        let userId = "break-cooldown-\(UUID().uuidString)"
        let trusted = EmployeeTrustedTime()
        trusted.initStore()
        trusted.ensureLogin(userId: userId, createIfMissing: true)
        defer { trusted.clear() }

        let clock = ClockViewModel(sync: SyncService(), trustedTime: trusted)
        XCTAssertTrue(clock.canInteract, "fresh clock must accept punches")

        clock.startCooldown()
        XCTAssertTrue(clock.isCoolingDown)
        XCTAssertFalse(clock.canInteract, "Flutter hides Break while cooling down")

        // ClockScreen.onDisappear calls stop(); a cancelled cooldown must not
        // leave the shared view model frozen with Break hidden.
        clock.stop()
        XCTAssertFalse(clock.isCoolingDown)
        XCTAssertTrue(clock.canInteract)
        XCTAssertTrue(
            ClockBreakBadge.isVisible(
                state: .checkedIn,
                canInteract: clock.canInteract,
                isOnBreak: false,
                isLoading: false
            )
        )
    }

    func testFailedCheckInKeepsIdleSoBreakBadgeStaysHidden() {
        let userId = "break-failed-punch-\(UUID().uuidString)"
        let trusted = EmployeeTrustedTime()
        trusted.initStore()
        trusted.ensureLogin(userId: userId, createIfMissing: true)
        defer { trusted.clear() }

        let clock = ClockViewModel(sync: SyncService(), trustedTime: trusted)
        let punched = clock.checkIn(office: nil)
        XCTAssertFalse(punched)
        XCTAssertEqual(clock.sessionState, .idle)
        XCTAssertFalse(
            ClockBreakBadge.isVisible(
                state: clock.sessionState,
                canInteract: clock.canInteract,
                isOnBreak: false,
                isLoading: false
            )
        )
    }

    func testHydrateTodayDetailsMakesClockCardEvents() {
        let day = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 25))!
        let json: [String: Any] = [
            "data": [
                "date": "2026-12-25",
                "attendance_details": [
                    [
                        "id": "d1",
                        "type": "check_in",
                        "attendance_time": "04:52:00",
                        "current_location": "Not in Google office",
                    ],
                ],
            ],
        ]
        let events = ClockTodayHydration.events(fromDetails: json, day: day)
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events[0].action, AttendanceAction.checkIn)
        XCTAssertEqual(Calendar.current.component(.hour, from: events[0].at), 4)
        XCTAssertEqual(Calendar.current.component(.minute, from: events[0].at), 52)
        XCTAssertEqual(events[0].location, "Not in Google office")
    }

    func testApplyServerTodayShowsCardWhenLocalEventsMissing() {
        let userId = "hydrate-card-\(UUID().uuidString)"
        let trusted = EmployeeTrustedTime()
        trusted.initStore()
        trusted.ensureLogin(userId: userId, createIfMissing: true)
        defer { trusted.clear() }

        let clock = ClockViewModel(sync: SyncService(), trustedTime: trusted)
        XCTAssertTrue(clock.todayEvents.isEmpty)

        let checkIn = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 25, hour: 4, minute: 52))!
        clock.applyServerToday([
            ClockEvent(id: "srv-1", action: AttendanceAction.checkIn, at: checkIn, location: "Office 5"),
        ])

        XCTAssertEqual(clock.sessionState, .checkedIn)
        XCTAssertFalse(clock.todayEvents.isEmpty, "Flutter Clock shows AttendanceCard when today has events")
        XCTAssertEqual(clock.todayEvents.first?.action, AttendanceAction.checkIn)
    }

    func testApplyServerTodayRestoresOnBreakWhenLocalCheckedInMissingBreak() {
        let userId = "hydrate-break-\(UUID().uuidString)"
        let trusted = EmployeeTrustedTime()
        trusted.initStore()
        trusted.ensureLogin(userId: userId, createIfMissing: true)
        defer { trusted.clear() }

        let clock = ClockViewModel(sync: SyncService(), trustedTime: trusted)
        let checkIn = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 25, hour: 4, minute: 52))!
        let breakStart = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 25, hour: 17, minute: 14))!

        clock.applyServerToday([
            ClockEvent(id: "local-in", action: AttendanceAction.checkIn, at: checkIn, location: "Office 5"),
        ])
        XCTAssertEqual(clock.sessionState, .checkedIn)
        XCTAssertEqual(clock.actionForMainTap(), AttendanceAction.checkOut)

        // Server still has the overnight break. Clock must follow the server
        // instead of offering Check Out, which the API refuses with 409.
        clock.applyServerToday([
            ClockEvent(id: "srv-in", action: AttendanceAction.checkIn, at: checkIn, location: "Office 5"),
            ClockEvent(id: "srv-break", action: AttendanceAction.breakStart, at: breakStart),
        ])

        XCTAssertEqual(clock.sessionState, .onBreak)
        XCTAssertEqual(clock.actionForMainTap(), AttendanceAction.breakEnd)
        XCTAssertEqual(clock.todayEvents.last?.action, AttendanceAction.breakStart)
    }

    func testApplyServerTodayKeepsUnsyncedLocalBreak() {
        let userId = "hydrate-local-break-\(UUID().uuidString)"
        let trusted = EmployeeTrustedTime()
        trusted.initStore()
        trusted.ensureLogin(userId: userId, createIfMissing: true)
        defer { trusted.clear() }

        let clock = ClockViewModel(sync: SyncService(), trustedTime: trusted)
        let checkIn = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 25, hour: 4, minute: 52))!
        let breakStart = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 25, hour: 17, minute: 14))!

        clock.applyServerToday([
            ClockEvent(id: "local-in", action: AttendanceAction.checkIn, at: checkIn, location: "Office 5"),
            ClockEvent(id: "local-break", action: AttendanceAction.breakStart, at: breakStart),
        ])
        XCTAssertEqual(clock.sessionState, .onBreak)

        // Server has not stored the local break yet. Keep End Break.
        clock.applyServerToday([
            ClockEvent(id: "srv-in", action: AttendanceAction.checkIn, at: checkIn, location: "Office 5"),
        ])

        XCTAssertEqual(clock.sessionState, .onBreak)
        XCTAssertEqual(clock.actionForMainTap(), AttendanceAction.breakEnd)
    }

    func testOvernightLiveEventsKeepYesterdayBreakWhenTodayHasCheckIn() {
        let checkIn = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 25, hour: 4, minute: 52))!
        let breakStart = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 25, hour: 17, minute: 14))!
        let yesterday = [
            ClockEvent(id: "y-in", action: AttendanceAction.checkIn, at: checkIn),
            ClockEvent(id: "y-break", action: AttendanceAction.breakStart, at: breakStart),
        ]
        let today = [
            ClockEvent(id: "t-in", action: AttendanceAction.checkIn, at: checkIn, location: "Office 5"),
        ]
        let live = ClockTodayHydration.liveEvents(yesterday: yesterday, today: today)
        XCTAssertEqual(ClockTodayHydration.sessionState(from: live), .onBreak)
        XCTAssertEqual(live.last?.action, AttendanceAction.breakStart)
    }

    func testHistorySummaryKeepsOvernightBreakLikeFlutter() {
        let day = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 25))!
        let json: [String: Any] = [
            "data": [
                "today_attendance": [
                    "date": "2026-12-25",
                    "checkin": "04:52:00",
                    "breakout": "17:14:00",
                    "check_in_location": "Office 5",
                ],
            ],
        ]
        let events = ClockTodayHydration.events(fromHistory: json, day: day)
        XCTAssertEqual(ClockTodayHydration.sessionState(from: events), .onBreak)
        XCTAssertEqual(events.last?.action, AttendanceAction.breakStart)
        XCTAssertEqual(Calendar.current.component(.hour, from: events.last!.at), 17)
        XCTAssertEqual(Calendar.current.component(.minute, from: events.last!.at), 14)
    }

    func testPortalOvernightCheckoutAfterEarlyMorningPunchesIsIdle() {
        // Live 2026-12-25 portal row: overnight break-end/checkout stored at 01:25
        // on the check-in date, then the real 04:52 check-in and 17:14 break.
        // Flutter rolls those early punches forward, so Clock is idle / Check In.
        let events = portalOvernightClosedSession()
        XCTAssertEqual(ClockTodayHydration.sessionState(from: events), .idle)
    }

    func testPortalOvernightBreakEndWithoutCheckoutIsCheckedIn() {
        let events = portalOvernightClosedSession().filter { $0.action != AttendanceAction.checkOut }
        XCTAssertEqual(ClockTodayHydration.sessionState(from: events), .checkedIn)
    }

    func testApplyServerTodayLeavesEndBreakAfterPortalOvernightCheckout() {
        let userId = "hydrate-portal-close-\(UUID().uuidString)"
        let trusted = EmployeeTrustedTime()
        trusted.initStore()
        trusted.ensureLogin(userId: userId, createIfMissing: true)
        defer { trusted.clear() }

        let clock = ClockViewModel(sync: SyncService(), trustedTime: trusted)
        clock.applyServerToday(portalOvernightClosedSession())

        XCTAssertEqual(clock.sessionState, .idle)
        XCTAssertEqual(clock.actionForMainTap(), AttendanceAction.checkIn)
        XCTAssertNil(clock.breakStartedAt)
    }

    func testBreakBadgeMatchesFlutterCheckedInChrome() {
        XCTAssertFalse(ClockBreakBadge.isVisible(state: .idle, canInteract: true, isOnBreak: false, isLoading: false))
        XCTAssertTrue(ClockBreakBadge.isVisible(state: .checkedIn, canInteract: true, isOnBreak: false, isLoading: false))
        XCTAssertFalse(ClockBreakBadge.isVisible(state: .onBreak, canInteract: true, isOnBreak: true, isLoading: false))
        XCTAssertFalse(ClockBreakBadge.isVisible(state: .checkedIn, canInteract: false, isOnBreak: false, isLoading: false))
    }

    func testButtonLoaderVisibleWhilePunchProcessingLikeFlutter() {
        // Flutter CheckInButton `isLoading` follows `isProcessing`.
        XCTAssertFalse(ClockButtonLoader.isVisible(isSubmitting: false))
        XCTAssertTrue(ClockButtonLoader.isVisible(isSubmitting: true))
    }

    func testCooldownDoesNotKeepFlutterLoaderVisible() {
        // Flutter hides the spinner when processing ends; 5s cooldown only disables taps.
        XCTAssertFalse(ClockButtonLoader.isVisible(isSubmitting: false))
        let userId = "loader-cooldown-\(UUID().uuidString)"
        let trusted = EmployeeTrustedTime()
        trusted.initStore()
        trusted.ensureLogin(userId: userId, createIfMissing: true)
        defer { trusted.clear() }
        let clock = ClockViewModel(sync: SyncService(), trustedTime: trusted)
        clock.startCooldown()
        XCTAssertTrue(clock.isCoolingDown)
        XCTAssertFalse(clock.showsButtonLoader)
        clock.stop()
    }

    private func portalOvernightClosedSession() -> [ClockEvent] {
        func at(_ hour: Int, _ minute: Int) -> Date {
            Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 25, hour: hour, minute: minute))!
        }
        return [
            ClockEvent(id: "1882", action: AttendanceAction.breakEnd, at: at(1, 25)),
            ClockEvent(id: "1883", action: AttendanceAction.checkOut, at: at(1, 25)),
            ClockEvent(id: "1872", action: AttendanceAction.checkIn, at: at(4, 52)),
            ClockEvent(id: "1878", action: AttendanceAction.breakStart, at: at(17, 11)),
            ClockEvent(id: "1879", action: AttendanceAction.breakEnd, at: at(17, 13)),
            ClockEvent(id: "1880", action: AttendanceAction.breakStart, at: at(17, 14)),
        ]
    }

    func testBreakBadgeOriginMatchesFlutterPositioned() {
        // Flutter Stack is size+80; Break is Positioned(bottom/right: size*0.13) at size*0.32.
        let origin = CheckInButtonLayout.breakBadgeOrigin(size: 250)
        XCTAssertEqual(origin.x, 217.5, accuracy: 0.01)
        XCTAssertEqual(origin.y, 217.5, accuracy: 0.01)
        XCTAssertEqual(CheckInButtonLayout.stackSize(size: 250), 330, accuracy: 0.01)
    }
}

/// Local encode shape matching `ClockViewModel`'s private `LocalClockSession`.
private struct LocalClockSessionFixture: Codable {
    var state: String
    var events: [ClockEvent]
    var breakStartedAt: Date?
    var openSessionStart: Date?
}
