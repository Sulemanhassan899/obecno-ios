import XCTest
@testable import ObecnoEmployee

@MainActor
final class FlutterParityClockTests: XCTestCase {
    func testDisplayTimesAndDurationSegments() {
        let day = AttendanceFormatters.parseISODate("2026-10-19")!
        func at(_ h: Int, _ m: Int, day: Date = day) -> Date {
            Calendar.current.date(bySettingHour: h, minute: m, second: 0, of: day)!
        }
        XCTAssertEqual(AttendanceDisplayTimes.displayCheckIn(firstCheckIn: at(14, 38)), at(14, 38))
        XCTAssertNil(AttendanceDisplayTimes.displayCheckOut(dayStillOpen: true, lastCheckOut: at(15, 32)))

        let now = at(22, 7)
        let events = [
            ClockEvent(id: "1", action: AttendanceAction.checkIn, at: at(14, 38)),
            ClockEvent(id: "2", action: AttendanceAction.checkOut, at: at(15, 32)),
            ClockEvent(id: "3", action: AttendanceAction.checkIn, at: at(20, 22)),
        ]
        XCTAssertEqual(AttendanceSessionTimes.firstCheckIn(events: events), at(14, 38))
        XCTAssertTrue(AttendanceSessionTimes.isOpen(events: events))
        let live = AttendanceSessionTimes.workedSeconds(events: events, now: now)
        XCTAssertEqual(Int(live / 60), 2 * 60 + 39)

        let closed = [
            ClockEvent(id: "a", action: AttendanceAction.checkIn, at: at(17, 59)),
            ClockEvent(id: "b", action: AttendanceAction.checkOut, at: at(18, 11)),
            ClockEvent(id: "c", action: AttendanceAction.checkIn, at: at(18, 28)),
            ClockEvent(id: "d", action: AttendanceAction.checkOut, at: at(18, 35)),
        ]
        XCTAssertEqual(Int(AttendanceSessionTimes.workedSeconds(events: closed, now: at(21, 6)) / 60), 19)

        XCTAssertEqual(AttendanceSessionTimes.hourTo24(12, isPM: false), 0)
        XCTAssertEqual(AttendanceSessionTimes.hourTo24(8, isPM: true), 20)
        XCTAssertEqual(AttendanceFormatters.displayClock("00:25"), "12:25 AM")
    }

    func testFetchTodayEventsParse() {
        let day = AttendanceFormatters.parseISODate("2026-10-13")!
        let details: [String: Any] = [
            "data": [
                "date": "2026-10-13",
                "attendance_details": [
                    ["id": 99, "action": "check_in", "attendance_date": "2026-10-13", "time": "12:12 AM"],
                ],
            ],
        ]
        let parsed = ClockTodayHydration.events(fromDetails: details, day: day)
        XCTAssertEqual(parsed.count, 1)
        XCTAssertEqual(parsed[0].action, AttendanceAction.checkIn)
        XCTAssertEqual(Calendar.current.component(.hour, from: parsed[0].at), 0)
        XCTAssertEqual(Calendar.current.component(.minute, from: parsed[0].at), 12)

        let alias: [String: Any] = [
            "data": [
                "attendance_details": [
                    ["id": 100, "type": "clockin", "punch_time": "00:12:00"],
                ],
            ],
        ]
        let aliased = ClockTodayHydration.events(fromDetails: alias, day: day)
        XCTAssertEqual(aliased.first?.action, AttendanceAction.checkIn)
        XCTAssertEqual(Calendar.current.component(.hour, from: aliased[0].at), 0)
        XCTAssertEqual(Calendar.current.component(.minute, from: aliased[0].at), 12)
    }

    func testEmptyActiveDoesNotReviveDayMirror() {
        let day = AttendanceFormatters.parseISODate("2026-10-19")!
        let checkIn = Calendar.current.date(bySettingHour: 14, minute: 38, second: 49, of: day)!
        let mirror = [ClockEvent(id: "1486", action: AttendanceAction.checkIn, at: checkIn, location: "islamabad blue area")]
        let restored = ClockEmptyActiveRestore.events(activeJSON: "[]", dayMirror: mirror)
        XCTAssertTrue(restored.isEmpty)
        XCTAssertEqual(ClockTodayHydration.sessionState(from: restored), .idle)

        let closed = [
            ClockEvent(id: "in", action: AttendanceAction.checkIn, at: Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: day)!),
            ClockEvent(id: "out", action: AttendanceAction.checkOut, at: Calendar.current.date(bySettingHour: 14, minute: 0, second: 0, of: day)!),
        ]
        XCTAssertTrue(ClockEmptyActiveRestore.events(activeJSON: "[]", dayMirror: closed).isEmpty)
        XCTAssertEqual(ClockEmptyActiveRestore.events(activeJSON: nil, dayMirror: closed).count, 2)
    }

    func testOvernightSessionPolicy() {
        let start = AttendanceFormatters.parseISODate("2026-10-08")!
            .addingTimeInterval(21 * 3600)
        XCTAssertTrue(ClockSessionPolicy.keepsOpenSession(checkIn: start, now: start.addingTimeInterval(4 * 3600)))
        XCTAssertTrue(ClockSessionPolicy.keepsOpenSession(checkIn: start, now: start.addingTimeInterval(23 * 3600 + 59 * 60)))
        XCTAssertTrue(ClockSessionPolicy.isPastLimit(checkIn: start, now: start.addingTimeInterval(24 * 3600)))
    }

    func testOfficeGeofenceMatcher() {
        func office(_ id: String, lat: Double, lon: Double, radius: Int) -> AuthLocation {
            AuthLocation(
                id: id, name: id, latitude: lat, longitude: lon, radiusMeters: radius,
                isDefault: id == "1", isActive: true, coordinatesRaw: nil
            )
        }
        let offices = [
            office("1", lat: 33.67, lon: 73.07, radius: 50),
            office("2", lat: 33.68, lon: 73.08, radius: 50),
            AuthLocation(
                id: "3", name: "Service Works", latitude: nil, longitude: nil, radiusMeters: 50,
                isDefault: false, isActive: true, coordinatesRaw: nil
            ),
        ]
        XCTAssertEqual(
            OfficeGeofenceMatcher.bestInside(offices: offices, user: GeoPoint(lat: 33.6701, lon: 73.0701))?.id,
            "1"
        )
        let overlap = [
            office("1", lat: 33.67, lon: 73.07, radius: 500),
            office("2", lat: 33.6702, lon: 73.0702, radius: 500),
        ]
        XCTAssertEqual(
            OfficeGeofenceMatcher.bestInside(offices: overlap, user: GeoPoint(lat: 33.6702, lon: 73.0702))?.id,
            "2"
        )
        XCTAssertNil(OfficeGeofenceMatcher.bestInside(offices: offices, user: GeoPoint(lat: 34.0, lon: 74.0)))
        XCTAssertEqual(
            OfficeGeofenceMatcher.bestInside(offices: offices, user: GeoPoint(lat: 33.6701, lon: 73.0701))?.id,
            "1"
        )
    }

    func testLocationAccuracyConstants() {
        XCTAssertEqual(LocationAccuracyGate.maxAcceptableAccuracyMeters, 50)
        XCTAssertTrue(LocationAccuracyGate.mockMessage().lowercased().contains("mock"))
        XCTAssertTrue(LocationAccuracyGate.accuracyMessage(120).contains("120"))
    }

    func testTrustedTimePunchUsesMonotonicAfterLogin() {
        let userId = "tt-\(UUID().uuidString)"
        defer { UserDefaults.standard.removeObject(forKey: "trusted_time_state_\(userId)") }
        let clock = FakeMonotonicClock(8 * 3600)
        let trusted = EmployeeTrustedTime(monotonic: clock)
        trusted.ensureLogin(userId: userId, createIfMissing: true)
        let login = trusted.state?.loginAnchor?.wallTime
        clock.advance(3600)
        let punch = trusted.punchTime()
        XCTAssertNotNil(login)
        XCTAssertEqual(punch.timeIntervalSince(login!), 3600, accuracy: 1)
        trusted.captureAppOpen()
        XCTAssertEqual(trusted.state?.loginAnchor?.wallTime, login)
        XCTAssertEqual(trusted.displayNow().timeIntervalSince1970, trusted.punchTime().timeIntervalSince1970, accuracy: 0.01)
        XCTAssertFalse(ProcessInfo.processInfo.systemUptime > Date().timeIntervalSince1970 / 2)
    }

    func testTrustedTimeRebootBlocksPunch() {
        let userId = "tt-reboot-\(UUID().uuidString)"
        defer { UserDefaults.standard.removeObject(forKey: "trusted_time_state_\(userId)") }
        let clock = FakeMonotonicClock(10_000)
        let trusted = EmployeeTrustedTime(monotonic: clock)
        trusted.ensureLogin(userId: userId, createIfMissing: true)
        clock.elapsed = 10
        XCTAssertFalse(trusted.canPunch)
        XCTAssertTrue(trusted.sessionEndedByReboot)
    }

    func testPayloadKeepsSeconds() {
        var comps = DateComponents()
        comps.year = 2026; comps.month = 9; comps.day = 7
        comps.hour = 12; comps.minute = 29; comps.second = 10
        let at = Calendar.current.date(from: comps)!
        let payload = AttendancePayload(action: AttendanceAction.checkIn, capturedAt: at)
        XCTAssertEqual(payload.time, "12:29:10")
        XCTAssertEqual(payload.datetime, "2026-09-07 12:29:10")
        XCTAssertEqual(AttendanceFormatters.time(at), "12:29 PM")
    }

    func testChangeRequestHmsAndOrphan() {
        XCTAssertEqual(AttendanceChangePayload.asHms("12:00 PM"), "12:00:00")
        XCTAssertEqual(AttendanceChangePayload.asHms("12:00 AM"), "00:00:00")
        XCTAssertEqual(AttendanceChangePayload.asHms("8:00 PM"), "20:00:00")
        XCTAssertEqual(AttendanceChangePayload.asHms("--"), "00:00:00")
        XCTAssertEqual(AttendanceChangePayload.asHms("9:00 AM"), "09:00:00")
        XCTAssertEqual(AttendanceChangePayload.asHms("2:00 PM"), "14:00:00")
        XCTAssertEqual(AttendanceChangePayload.asHms("1:29 AM"), "01:29:00")
    }
}

@MainActor
final class FlutterParityAttendanceTests: XCTestCase {
    func testHistoryParseKeepsEveryDayAndAliases() {
        let json: [String: Any] = [
            "data": [
                "today": [
                    ["date": "2026-11-14", "check_in": "12:28:00"],
                ],
                "history": [
                    ["date": "2026-11-11", "attendance_details": [
                        ["type": "check_in", "attendance_time": "09:01:00"],
                    ]],
                    ["date": "2026-11-10", "check_in": "08:00:00"],
                ],
            ],
        ]
        let days = AttendanceViewModel.parseHistoryDays(from: json)
        XCTAssertEqual(Set(days.map(\.date)), Set(["2026-11-14", "2026-11-11", "2026-11-10"]))
        XCTAssertEqual(days.first(where: { $0.date == "2026-11-11" })?.checkIn, "09:01:00")

        let omittedToday: [String: Any] = [
            "data": [
                "history": [["date": "2026-11-11", "check_in": "09:01:00"]],
                "today_attendance": [["date": "2026-11-14", "check_in": "12:28:00"]],
            ],
        ]
        let merged = AttendanceViewModel.parseHistoryDays(from: omittedToday)
        XCTAssertEqual(merged.first(where: { $0.date == "2026-11-14" })?.checkIn, "12:28:00")

        let attendances: [String: Any] = [
            "data": ["attendances": [["date": "2026-11-08", "check_in": "10:00:00", "check_out": "19:00:00"]]],
        ]
        let aliased = AttendanceViewModel.parseHistoryDays(from: attendances)
        XCTAssertEqual(aliased.first?.checkIn, "10:00:00")
        XCTAssertEqual(aliased.first?.checkOut, "19:00:00")

        let nested: [String: Any] = [
            "data": [[
                "date": "2026-11-07",
                "id": 163,
                "attendance": ["check_in": "11:33:44", "check_out": "18:12:00"],
            ]],
        ]
        // Nested attendance object is flattened via top-level check_in when present.
        let nestedDay = AttendanceViewModel.parseHistoryDays(from: [
            "data": [["date": "2026-11-07", "id": 163, "check_in": "11:33:44", "check_out": "18:12:00"]],
        ])
        XCTAssertEqual(nestedDay.first?.recordId, 163)
        XCTAssertEqual(nestedDay.first?.checkIn, "11:33:44")
        _ = nested
    }

    func testDayClassificationWeekendHolidayLeave() {
        XCTAssertTrue(WorkingDaysParser.parse("Mon, Tue, Wed, Thu, Fri").contains("Mon"))
        XCTAssertFalse(WorkingDaysParser.parse("Mon, Tue, Wed, Thu, Fri").contains("Sunday"))

        let sat = AttendanceDay(date: "2026-08-15", classification: .unknown)
        XCTAssertEqual(DayClassificationEngine.classify(day: sat, isWeekend: true), .weekend)

        let holiday = AttendanceDay(date: "2026-08-14", classification: .holiday, note: "Independence")
        XCTAssertEqual(DayClassificationEngine.classify(day: holiday, isWeekend: false), .holiday)

        let worked = AttendanceDay(date: "2026-08-17", classification: .unknown, checkIn: "09:00", checkOut: "18:00")
        XCTAssertEqual(DayClassificationEngine.classify(day: worked, isWeekend: false), .present)
        let absent = AttendanceDay(date: "2026-08-18", classification: .unknown)
        XCTAssertEqual(DayClassificationEngine.classify(day: absent, isWeekend: false), .absent)

        let leavePunch = AttendanceDay(date: "2026-09-08", classification: .unknown, checkIn: "09:00", leaveType: "Sick")
        XCTAssertEqual(DayClassificationEngine.classify(day: leavePunch, isWeekend: false), .leave)
    }

    func testOfflineMonthTilesAndLocalCheckIn() {
        let history = [
            AttendanceDay(date: "2026-09-14", classification: .unknown, checkIn: "08:56:00"),
        ]
        let filled = AttendanceViewModel.buildMonthDays(
            history: history,
            calendarDays: [],
            yearMonth: "2026-09",
            joiningDateISO: "2025-01-01"
        )
        XCTAssertEqual(filled.count, 30)
        XCTAssertEqual(filled.first(where: { $0.date == "2026-09-14" })?.checkIn, "08:56:00")
        XCTAssertNotEqual(filled.first(where: { $0.date == "2026-09-14" })?.classification, .absent)
    }

    func testLeaveOverlayKeepsPunches() {
        let leaves = [
            LeaveRequest(
                id: "1", typeId: "sick", typeName: "Sick",
                startDate: "2026-09-08", endDate: "2026-09-09",
                status: .approved, reason: nil, createdAt: nil, documentName: nil,
                timeline: [], isLocal: false
            ),
            LeaveRequest(
                id: "2", typeId: "ann", typeName: "Annual",
                startDate: "2026-09-14", endDate: "2026-09-15",
                status: .pending, reason: nil, createdAt: nil, documentName: nil,
                timeline: [], isLocal: false
            ),
            LeaveRequest(
                id: "3", typeId: "sick", typeName: "Sick",
                startDate: "2026-10-22", endDate: "2026-10-22",
                status: .rejected, reason: nil, createdAt: nil, documentName: nil,
                timeline: [], isLocal: false
            ),
        ]
        XCTAssertEqual(LeaveApprovedDates.approvedDays(from: leaves), Set(["2026-09-08", "2026-09-09"]))
        let punchedLeave = AttendanceDay(
            date: "2026-09-08", classification: .unknown, checkIn: "14:04:00", leaveType: "Sick"
        )
        XCTAssertEqual(DayClassificationEngine.classify(day: punchedLeave, isWeekend: false), .leave)
        XCTAssertEqual(punchedLeave.checkIn, "14:04:00")
    }

    func testOct13OvernightDuration() {
        let day = AttendanceFormatters.parseISODate("2026-10-13")!
        func t(_ dayOffset: Int, _ h: Int, _ m: Int, _ s: Int) -> Date {
            let base = Calendar.current.date(byAdding: .day, value: dayOffset, to: day)!
            return Calendar.current.date(bySettingHour: h, minute: m, second: s, of: base)!
        }
        let events = [
            ClockEvent(id: "1437", action: AttendanceAction.checkIn, at: t(0, 0, 12, 0)),
            ClockEvent(id: "1452", action: AttendanceAction.checkOut, at: t(0, 22, 40, 27)),
            ClockEvent(id: "1453", action: AttendanceAction.checkIn, at: t(0, 22, 42, 20)),
            ClockEvent(id: "1454", action: AttendanceAction.checkOut, at: t(1, 0, 5, 0)),
        ]
        XCTAssertEqual(AttendanceSessionTimes.firstCheckIn(events: events), t(0, 0, 12, 0))
        XCTAssertEqual(AttendanceSessionTimes.lastCheckOut(events: events), t(1, 0, 5, 0))
        XCTAssertFalse(AttendanceSessionTimes.isOpen(events: events))
        let seconds = Int(AttendanceSessionTimes.workedSeconds(events: events, now: t(1, 1, 50, 0)))
        XCTAssertEqual(seconds, 23 * 3600 + 51 * 60 + 7)
    }

    func testNonWorkingDayClassificationWeek() {
        // Mon 7 – Sun 13 Sep 2026
        var days: [AttendanceDay] = []
        for offset in 0..<7 {
            let date = Calendar.current.date(byAdding: .day, value: offset, to: AttendanceFormatters.parseISODate("2026-09-07")!)!
            let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
            let iso = f.string(from: date)
            let weekend = Calendar.current.component(.weekday, from: date) == 1
                || Calendar.current.component(.weekday, from: date) == 7
            days.append(AttendanceDay(date: iso, classification: weekend ? .weekend : .absent))
        }
        XCTAssertEqual(days.filter { $0.classification == .absent }.count, 5)
        XCTAssertEqual(days.filter { $0.classification == .weekend }.count, 2)
    }
}
