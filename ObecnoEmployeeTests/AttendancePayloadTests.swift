import XCTest
@testable import ObecnoEmployee

@MainActor
final class AttendancePayloadTests: XCTestCase {
    func testAPIJSONShapeMatchesFlutter() {
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let payload = AttendancePayload(
            action: AttendanceAction.checkIn,
            capturedAt: date,
            lat: 33.6,
            lon: 73.0,
            requestId: "req-1",
            deviceDetails: "iPhone | iOS 17.0"
        )
        let json = payload.toAPIJSON()
        XCTAssertEqual(json["action"] as? String, "checkin")
        XCTAssertEqual(json["device_details"] as? String, "iPhone | iOS 17.0")
        XCTAssertNotNil(json["datetime"] as? String)
        XCTAssertEqual(json["lat"] as? Double, 33.6)
        XCTAssertEqual(json["lon"] as? Double, 73.0)
    }

    func testDayClassificationParity() {
        let present = AttendanceDay(date: "2026-01-01", classification: .unknown, checkIn: "09:00", checkOut: "18:00")
        XCTAssertEqual(DayClassificationEngine.classify(day: present, isWeekend: false), .present)

        let leave = AttendanceDay(date: "2026-01-02", classification: .unknown, leaveType: "Annual")
        XCTAssertEqual(DayClassificationEngine.classify(day: leave, isWeekend: false), .leave)

        let weekend = AttendanceDay(date: "2026-01-03", classification: .unknown)
        XCTAssertEqual(DayClassificationEngine.classify(day: weekend, isWeekend: true), .weekend)
    }
}

/// Mirrors Flutter AttendanceMonthListFilter late/early clocks + summary counts.
final class AttendanceMonthSummaryTests: XCTestCase {
    func testLateCheckInAfterShiftStart() {
        XCTAssertTrue(MonthSummary.clockIsLateIn("09:30 AM"))
        XCTAssertFalse(MonthSummary.clockIsLateIn("09:00 AM"))
        XCTAssertFalse(MonthSummary.clockIsLateIn(nil))
        XCTAssertFalse(MonthSummary.clockIsLateIn("--:-- AM"))
    }

    func testEarlyCheckOutBeforeShiftEnd() {
        XCTAssertTrue(MonthSummary.clockIsEarlyOut("05:00 PM"))
        XCTAssertFalse(MonthSummary.clockIsEarlyOut("06:00 PM"))
        XCTAssertFalse(MonthSummary.clockIsEarlyOut(nil))
    }

    func testSummaryCountsLateFromPunchTimesNotMissingPunches() {
        let days = [
            AttendanceDay(date: "2026-12-01", classification: .present, checkIn: "09:00 AM", checkOut: "06:00 PM"),
            AttendanceDay(date: "2026-12-02", classification: .present, checkIn: "10:00 AM", checkOut: "06:00 PM"),
            AttendanceDay(date: "2026-12-03", classification: .present, checkIn: "09:00 AM", checkOut: "04:00 PM"),
            AttendanceDay(date: "2026-12-04", classification: .absent),
            AttendanceDay(date: "2026-12-05", classification: .weekend),
        ]
        let summary = MonthSummary.from(days: days)
        XCTAssertEqual(summary.workingDays, 3)
        XCTAssertEqual(summary.absentOrLeaves, 1)
        XCTAssertEqual(summary.lateCheckIns, 1)
        XCTAssertEqual(summary.lateCheckOuts, 1)
    }
}

/// Mirrors Flutter `ReminderCopy` duration options / phrases + timeline labels.
final class ReminderCopyTests: XCTestCase {
    func testDurationOptionsIncludeMinuteStepsAndHours() {
        let options = ReminderCopy.durationOptionsInMinutes
        XCTAssertTrue(options.contains(5))
        XCTAssertTrue(options.contains(30))
        XCTAssertTrue(options.contains(60))
        XCTAssertTrue(options.contains(12 * 60))
        XCTAssertTrue(options.contains(24 * 60))
        XCTAssertFalse(options.contains(15))
    }

    func testSnapDurationLegacyHours() {
        XCTAssertEqual(ReminderCopy.snapDuration(12), 12 * 60)
        XCTAssertEqual(ReminderCopy.snapDuration(720), 720)
        XCTAssertEqual(ReminderCopy.durationPhrase(60), "1 hour")
        XCTAssertEqual(ReminderCopy.durationPhrase(12), "12 hours")
        XCTAssertEqual(ReminderCopy.durationPhrase(20), "20 minutes")
    }

    func testTitlesMatchFlutter() {
        XCTAssertEqual(ReminderCopy.title(.checkIn), "Time to check in")
        XCTAssertEqual(ReminderCopy.title(.breakTime), "Break coming up")
        XCTAssertEqual(ReminderCopy.title(.veryLongAttendance), "Still working?")
        XCTAssertEqual(ReminderCopy.message(.checkIn), "Ready to start your day?")
    }

    func testReminderLogTimelineLabels() {
        let log = ReminderLog(
            id: "1",
            type: "checkInMissed",
            firedAt: Date(),
            title: "x",
            message: "y"
        )
        XCTAssertEqual(log.timelineLabel, "Check In Missed")
    }

    func testCombineClockOntoDay() {
        let day = AttendanceFormatters.parseISODate("2026-12-01")!
        let at = AttendanceFormatters.combine(day: day, clock: "09:30 AM")!
        let cal = Calendar.current
        XCTAssertEqual(cal.component(.hour, from: at), 9)
        XCTAssertEqual(cal.component(.minute, from: at), 30)
        XCTAssertNil(AttendanceFormatters.combine(day: day, clock: "--:-- AM"))
    }

    func testDisplayClockNormalizes24hTo12h() {
        XCTAssertEqual(AttendanceFormatters.displayClock("00:22"), "12:22 AM")
        XCTAssertEqual(AttendanceFormatters.displayClock("18:00"), "06:00 PM")
        XCTAssertEqual(AttendanceFormatters.displayClock("9:00 AM"), "9:00 AM")
    }

    func testTimelineAssemblerFromDay() {
        let day = AttendanceDay(
            date: "2026-12-01",
            classification: .present,
            checkIn: "09:00 AM",
            checkOut: "06:00 PM",
            checkInLocation: "HQ",
            checkOutLocation: "HQ"
        )
        let events = AttendanceTimelineAssembler.events(
            from: day,
            dayDate: AttendanceFormatters.parseISODate("2026-12-01")!
        )
        XCTAssertEqual(events.count, 2)
        XCTAssertEqual(events[0].action, AttendanceAction.checkIn)
        XCTAssertEqual(events[1].action, AttendanceAction.checkOut)
    }

    func testReminderPlanSkipsCheckOutUntilCheckedIn() {
        let now = AttendanceFormatters.parseISODate("2026-12-09")!
            .addingTimeInterval(8 * 3600) // Wed 08:00
        let cal = Calendar.current
        func time(_ h: Int, _ m: Int) -> Date {
            var c = DateComponents(); c.hour = h; c.minute = m
            return cal.date(from: c)!
        }
        let enabled = Dictionary(uniqueKeysWithValues: ReminderType.allCases.map {
            ($0, $0 == .checkIn || $0 == .checkOut)
        })
        let planned = ReminderNotificationPlan.build(
            now: now,
            enabled: enabled,
            checkInTime: time(9, 0),
            checkInMissedTime: time(9, 5),
            checkOutTime: time(18, 0),
            checkOutMissedTime: time(18, 5),
            breakTime: time(13, 25),
            breakEndedTime: time(14, 30),
            longerBreakMinutes: 60,
            longAttendanceMinutes: 720,
            events: [],
            breakStartedAt: nil
        )
        let types = Set(planned.map(\.type))
        XCTAssertTrue(types.contains(.checkIn))
        XCTAssertFalse(types.contains(.checkOut))
    }

    func testReminderPlanSchedulesCheckOutAfterCheckIn() {
        let now = AttendanceFormatters.parseISODate("2026-12-09")!
            .addingTimeInterval(10 * 3600) // Wed 10:00
        let cal = Calendar.current
        func time(_ h: Int, _ m: Int) -> Date {
            var c = DateComponents(); c.hour = h; c.minute = m
            return cal.date(from: c)!
        }
        let checkInAt = now.addingTimeInterval(-3600)
        let enabled = Dictionary(uniqueKeysWithValues: ReminderType.allCases.map {
            ($0, $0 == .checkIn || $0 == .checkOut || $0 == .breakTime)
        })
        let planned = ReminderNotificationPlan.build(
            now: now,
            enabled: enabled,
            checkInTime: time(9, 0),
            checkInMissedTime: time(9, 5),
            checkOutTime: time(18, 0),
            checkOutMissedTime: time(18, 5),
            breakTime: time(13, 25),
            breakEndedTime: time(14, 30),
            longerBreakMinutes: 60,
            longAttendanceMinutes: 720,
            events: [ClockEvent(id: "ci1", action: AttendanceAction.checkIn, at: checkInAt)],
            breakStartedAt: nil
        )
        let types = Set(planned.map(\.type))
        // 14-day lookahead still schedules future check-in reminders.
        XCTAssertFalse(planned.contains {
            $0.type == .checkIn && Calendar.current.isDate($0.fireAt, inSameDayAs: now)
        })
        XCTAssertTrue(types.contains(.checkOut))
        XCTAssertTrue(types.contains(.breakTime))
    }

    func testWeekendGroupingCollapsesEmptyWeekend() {
        let days = [
            AttendanceDay(date: "2026-12-05", classification: .present, checkIn: "09:00 AM", checkOut: "06:00 PM"),
            AttendanceDay(date: "2026-12-06", classification: .weekend),
            AttendanceDay(date: "2026-12-07", classification: .weekend),
            AttendanceDay(date: "2026-12-08", classification: .present, checkIn: "09:00 AM", checkOut: "06:00 PM"),
        ]
        let grouped = AttendanceListGrouping.groupConsecutiveWeekends(days)
        XCTAssertEqual(grouped.first?.date, "2026-12-08")
        XCTAssertTrue(grouped.contains { $0.classification == .weekend && ($0.note ?? "").contains("Weekend") })
        XCTAssertFalse(grouped.contains { $0.date == "2026-12-06" && $0.classification == .weekend && $0.note == nil })
    }

    func testWeekendBannerKeepsDistinctIdFromPunchDay() {
        let punchedSat = AttendanceDay(
            date: "2026-12-12",
            classification: .present,
            checkIn: "12:22 AM",
            checkOut: "12:23 AM"
        )
        let grouped = AttendanceListGrouping.groupConsecutiveWeekends([punchedSat])
        XCTAssertEqual(grouped.count, 2)
        let ids = Set(grouped.map(\.id))
        XCTAssertEqual(ids.count, 2, "banner + punch row must not collide in ForEach")
        XCTAssertTrue(grouped.contains { $0.classification == .present })
        XCTAssertTrue(grouped.contains { ($0.note ?? "").hasPrefix("Weekend") })
    }

    func testDisplayTimesHidesCheckoutWhileOpen() {
        let inAt = Date()
        let outAt = inAt.addingTimeInterval(3600)
        XCTAssertEqual(AttendanceDisplayTimes.displayCheckIn(firstCheckIn: inAt), inAt)
        XCTAssertNil(AttendanceDisplayTimes.displayCheckOut(dayStillOpen: true, lastCheckOut: outAt))
        XCTAssertEqual(AttendanceDisplayTimes.displayCheckOut(dayStillOpen: false, lastCheckOut: outAt), outAt)
    }

    func testBuildTimelineAttachesMissedCheckInUnderCheckInPunch() {
        let day = AttendanceFormatters.parseISODate("2026-12-01")!
        let inAt = AttendanceFormatters.combine(day: day, clock: "09:00 AM")!
        let events = [
            ClockEvent(id: "in", action: AttendanceAction.checkIn, at: inAt, location: nil)
        ]
        let logs = [
            ReminderLog(
                id: "r1",
                type: "checkInMissed",
                firedAt: inAt.addingTimeInterval(-60),
                title: "Missed",
                message: "m"
            )
        ]
        let items = buildTimeline(events: events, logs: logs, mode: .oldestFirst)
        XCTAssertEqual(items.count, 1)
        if case .punch(_, let attached) = items[0] {
            XCTAssertEqual(attached.count, 1)
        } else {
            XCTFail("expected punch with attached reminder")
        }
    }

    @MainActor
    func testParseHistoryDaysFromAttendanceDetails() async {
        let json: [String: Any] = [
            "data": [
                [
                    "date": "2026-11-05",
                    "attendance_details": [
                        ["type": "check_in", "attendance_time": "09:15:00", "current_location": "Office 5"],
                        ["type": "check_out", "attendance_time": "18:00:00", "current_location": "Office 5"],
                    ],
                ],
            ],
        ]
        let days = AttendanceViewModel.parseHistoryDays(from: json)
        XCTAssertEqual(days.count, 1)
        XCTAssertEqual(days[0].date, "2026-11-05")
        XCTAssertEqual(days[0].checkIn, "09:15:00")
        XCTAssertEqual(days[0].checkOut, "18:00:00")
        XCTAssertEqual(days[0].checkInLocation, "Office 5")
    }

    @MainActor
    func testBuildMonthDaysFillsGapsAndKeepsHistory() async {
        let history = [
            AttendanceDay(
                date: "2026-11-03",
                classification: .unknown,
                checkIn: "09:00",
                checkOut: "18:00",
                checkInLocation: "Office 5",
                checkOutLocation: "Office 5"
            ),
        ]
        // Freeze "today" indirectly: November 2026 is in the past relative to Dec 2026 user_info.
        let filled = AttendanceViewModel.buildMonthDays(
            history: history,
            calendarDays: [],
            yearMonth: "2026-11",
            joiningDateISO: "2025-01-01"
        )
        XCTAssertFalse(filled.isEmpty)
        XCTAssertEqual(filled.count, 30) // November has 30 days
        let punched = filled.first { $0.date == "2026-11-03" }
        XCTAssertEqual(punched?.checkIn, "09:00")
        XCTAssertEqual(punched?.classification, .present)
        let weekend = filled.first { $0.date == "2026-11-01" } // Sunday
        XCTAssertEqual(weekend?.classification, .weekend)
    }
}
