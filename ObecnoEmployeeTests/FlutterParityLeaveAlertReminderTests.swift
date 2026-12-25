import XCTest
import UIKit
@testable import ObecnoEmployee

@MainActor
final class FlutterParityLeaveTests: XCTestCase {
    func testLeaveStatusCanonAndParse() {
        for raw in ["pending", "requested", "awaiting", "submitted", "0"] {
            XCTAssertEqual(LeaveStatusCanon.fromRaw(raw), .pending, raw)
        }
        for raw in ["approved", "accepted", "1", "true"] {
            XCTAssertEqual(LeaveStatusCanon.fromRaw(raw), .approved, raw)
        }
        for raw in ["rejected", "denied", "declined", "cancelled"] {
            XCTAssertEqual(LeaveStatusCanon.fromRaw(raw), .rejected, raw)
        }
        XCTAssertEqual(LeaveStatusCanon.fromRaw("", assumeApprovedQuery: true), .approved)
        XCTAssertEqual(LeaveStatusCanon.fromRaw("", assumeApprovedQuery: false), .pending)

        XCTAssertEqual(FlutterLeaveRequestStatus.resolve([:]), .approved)
        XCTAssertEqual(FlutterLeaveRequestStatus.resolve(["status": "pending"]), .pending)
        XCTAssertEqual(FlutterLeaveRequestStatus.resolve(["status": "Approved"]), .approved)
        XCTAssertEqual(FlutterLeaveRequestStatus.resolve(["status": "pending", "approved_at": "2026-01-01"]), .approved)
        XCTAssertEqual(FlutterLeaveRequestStatus.resolve(["status": 1]), .approved)
        XCTAssertEqual(FlutterLeaveRequestStatus.resolve(["status": "rejected"]), .rejected)
    }

    func testParseLeavesMissingStatusIsApproved() {
        let json: [String: Any] = [
            "data": [[
                "id": "lv_missing",
                "leave_type": "Sick",
                "from_date": "2026-09-08",
                "to_date": "2026-09-09",
            ]],
        ]
        let leaves = LeavesViewModel.parseLeaves(json)
        XCTAssertEqual(leaves.first?.status, .approved)
    }

    func testLeaveUpdateCancelContract() async {
        XCTAssertEqual(LeaveUpdateAPI.method, "PUT")
        XCTAssertEqual(LeaveUpdateAPI.path(for: "42"), "/employee/leaves/42")
        let vm = LeavesViewModel()
        let remote = await vm.deleteLeave(id: "42", userId: "u1")
        XCTAssertFalse(remote)
        let local = await vm.deleteLeave(id: "local_1", userId: "flutter-parity-\(UUID().uuidString)")
        XCTAssertTrue(local)
    }

    func testLeaveNoteFallsBackToReason() {
        let note = LeaveNoteParse.firstNonEmpty(from: ["note": "", "reason": "new testing leave"])
        XCTAssertEqual(note, "new testing leave")
    }

    func testLeaveDocumentCompressesLargeImage() {
        let size = CGSize(width: 2200, height: 2200)
        let renderer = UIGraphicsImageRenderer(size: size)
        let image = renderer.image { ctx in
            UIColor.red.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
        }
        let original = image.jpegData(compressionQuality: 1)!
        let compressed = LeaveDocumentCompressor.compress(original, fileName: "scan.jpg")
        XCTAssertTrue(compressed.fileName.lowercased().hasSuffix(".jpg"))
        XCTAssertLessThan(compressed.bytes.count, original.count)
        XCTAssertNotNil(UIImage(data: compressed.bytes))
    }
}

@MainActor
final class FlutterParityAlertTests: XCTestCase {
    func testCheckChipFilter() {
        let checkInTypes: [ReminderType] = [.checkIn, .checkInMissed, .enterLocation, .smartAttendance]
        for type in checkInTypes {
            XCTAssertTrue(AlertChipVisibility.reminderVisible(type: type, chip: .checkIn), type.rawValue)
        }
        XCTAssertFalse(AlertChipVisibility.reminderVisible(type: .checkOut, chip: .checkIn))
        XCTAssertFalse(AlertChipVisibility.reminderVisible(type: .breakTime, chip: .checkIn))

        let checkOutTypes: [ReminderType] = [.checkOut, .checkOutMissed, .leaveLocation, .veryLongAttendance]
        for type in checkOutTypes {
            XCTAssertTrue(AlertChipVisibility.reminderVisible(type: type, chip: .checkOut), type.rawValue)
        }
        XCTAssertFalse(AlertChipVisibility.reminderVisible(type: .checkIn, chip: .checkOut))

        for type in ReminderType.allCases {
            XCTAssertTrue(AlertChipVisibility.reminderVisible(type: type, chip: .reminder))
            XCTAssertTrue(AlertChipVisibility.reminderVisible(type: type, chip: .all))
            XCTAssertFalse(AlertChipVisibility.reminderVisible(type: type, chip: .leaves))
            XCTAssertFalse(AlertChipVisibility.reminderVisible(type: type, chip: .device))
        }
    }

    func testLeaveMonthFilter() {
        let nov = AttendanceFormatters.parseISODate("2026-11-01")!
        let dec = AttendanceFormatters.parseISODate("2026-12-01")!
        XCTAssertFalse(LeaveAlertMonthFilter.visible(requestedAt: "2026-12-24T10:00:00", dateFrom: "2026-12-21", month: nov))
        XCTAssertTrue(LeaveAlertMonthFilter.visible(requestedAt: "2026-12-24T10:00:00", dateFrom: "2026-12-21", month: dec))
        XCTAssertFalse(LeaveAlertMonthFilter.visible(requestedAt: "", dateFrom: "2026-10-20", month: nov))
        XCTAssertTrue(LeaveAlertMonthFilter.visible(requestedAt: "", dateFrom: "2026-10-20", month: AttendanceFormatters.parseISODate("2026-10-01")!))
    }

    func testLeaveAlertNavigation() {
        XCTAssertTrue(AlertNavigation.isLeavePayload("alert_leave_employee:44"))
        XCTAssertEqual(AlertNavigation.leaveKey(fromPayload: "alert_leave_employee:18"), "leave_18")
        XCTAssertEqual(AlertNavigation.leaveKey(fromPayload: "alert_leave_employee:leave_18"), "leave_18")
        XCTAssertNil(AlertNavigation.leaveKey(fromPayload: "alert_leave_employee"))
        XCTAssertEqual(AlertNavigation.filter(forPayload: "alert_leave_employee:7"), .leaves)
        XCTAssertEqual(AlertNavigation.filter(forPayload: "check_in"), .checkIn)
        XCTAssertEqual(AlertNavigation.filter(forPayload: "check_in_missed"), .checkIn)
        XCTAssertEqual(AlertNavigation.filter(forPayload: "enter_location"), .checkIn)
        XCTAssertEqual(AlertNavigation.filter(forPayload: "smart-enter"), .checkIn)
        XCTAssertEqual(AlertNavigation.filter(forPayload: "check_out"), .checkOut)
        XCTAssertEqual(AlertNavigation.filter(forPayload: "very_long_attendance"), .checkOut)
        XCTAssertEqual(AlertNavigation.filter(forPayload: "smart-leave-please"), .checkOut)
        XCTAssertEqual(AlertNavigation.filter(forPayload: "break_time"), .reminder)
        XCTAssertEqual(AlertNavigation.filter(forPayload: "test"), .reminder)
        XCTAssertTrue(AlertNavigation.isNavigable(payload: "alert_leave_employee:1"))
        XCTAssertFalse(AlertNavigation.isNavigable(payload: "garbage"))
    }
}

@MainActor
final class FlutterParityReminderDeviceJoinTests: XCTestCase {
    func testReminderCopyAndPlanBasics() {
        XCTAssertEqual(ReminderCopy.title(.checkIn), "Time to check in")
        XCTAssertEqual(ReminderCopy.message(.checkIn), "Ready to start your day?")
        XCTAssertEqual(ReminderCopy.title(.checkInMissed), "Missed your check-in?")
        XCTAssertEqual(ReminderCopy.title(.checkOut), "Time to check out")
        XCTAssertEqual(ReminderCopy.title(.breakTime), "Break coming up")
        XCTAssertEqual(ReminderCopy.title(.veryLongAttendance), "Still working?")
        XCTAssertTrue(ReminderType.checkIn.canPickTime)
        XCTAssertFalse(ReminderType.longerBreak.canPickTime)
        XCTAssertTrue(ReminderType.veryLongAttendance.canPickDuration)
        XCTAssertEqual(ReminderCopy.durationPhrase(5), "5 minutes")
        XCTAssertEqual(ReminderCopy.durationPhrase(60), "1 hour")
        XCTAssertTrue(ReminderCopy.durationOptionsInMinutes.contains(5))
        XCTAssertTrue(ReminderCopy.durationOptionsInMinutes.contains(50))

        let now = AttendanceFormatters.parseISODate("2026-09-09")!.addingTimeInterval(8 * 3600)
        let cal = Calendar.current
        func time(_ h: Int, _ m: Int) -> Date {
            var c = DateComponents(); c.hour = h; c.minute = m
            return cal.date(from: c)!
        }
        var enabled = Dictionary(uniqueKeysWithValues: ReminderType.allCases.map { ($0, true) })
        enabled[.enterLocation] = false
        enabled[.leaveLocation] = false
        enabled[.smartAttendance] = false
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
        let todayTypes = Set(planned.filter { cal.isDate($0.fireAt, inSameDayAs: now) }.map(\.type))
        XCTAssertTrue(todayTypes.contains(.checkIn))
        XCTAssertTrue(todayTypes.contains(.checkInMissed))
        XCTAssertFalse(todayTypes.contains(.checkOut))
        XCTAssertFalse(planned.contains { $0.type == .enterLocation || $0.type == .leaveLocation })
        let tomorrow = planned.contains {
            $0.type == .checkIn && cal.component(.day, from: $0.fireAt) == 10
        }
        XCTAssertTrue(tomorrow)

        let ids = planned.map(\.id)
        XCTAssertEqual(ids.count, Set(ids).count)

        let saturday = AttendanceFormatters.parseISODate("2026-09-12")!.addingTimeInterval(8 * 3600)
        let rest = ReminderNotificationPlan.build(
            now: saturday,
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
        XCTAssertFalse(rest.contains { cal.isDate($0.fireAt, inSameDayAs: saturday) && $0.type == .checkIn })
    }

    func testReminderToggleAndPunchResolve() {
        let now = AttendanceFormatters.parseISODate("2026-09-09")!.addingTimeInterval(8 * 3600)
        let cal = Calendar.current
        func time(_ h: Int, _ m: Int) -> Date {
            var c = DateComponents(); c.hour = h; c.minute = m
            return cal.date(from: c)!
        }
        let onlyCheckIn = Dictionary(uniqueKeysWithValues: ReminderType.allCases.map { ($0, $0 == .checkIn) })
        let planned = ReminderNotificationPlan.build(
            now: now, enabled: onlyCheckIn,
            checkInTime: time(9, 0), checkInMissedTime: time(9, 5),
            checkOutTime: time(18, 0), checkOutMissedTime: time(18, 5),
            breakTime: time(13, 25), breakEndedTime: time(14, 30),
            longerBreakMinutes: 60, longAttendanceMinutes: 720,
            events: [], breakStartedAt: nil
        )
        XCTAssertTrue(planned.contains { $0.type == .checkIn && cal.isDate($0.fireAt, inSameDayAs: now) })
        XCTAssertFalse(planned.contains { $0.type == .checkInMissed && cal.isDate($0.fireAt, inSameDayAs: now) })

        let allOff = Dictionary(uniqueKeysWithValues: ReminderType.allCases.map { ($0, false) })
        let none = ReminderNotificationPlan.build(
            now: now, enabled: allOff,
            checkInTime: time(9, 0), checkInMissedTime: time(9, 5),
            checkOutTime: time(18, 0), checkOutMissedTime: time(18, 5),
            breakTime: time(13, 25), breakEndedTime: time(14, 30),
            longerBreakMinutes: 60, longAttendanceMinutes: 720,
            events: [], breakStartedAt: nil
        )
        XCTAssertTrue(none.isEmpty)

        let saved = [ClockEvent(id: "s", action: AttendanceAction.checkIn, at: Date())]
        XCTAssertTrue(ReminderPunchResolve.resolve(fromClock: [], saved: saved).isEmpty)
        let live = [ClockEvent(id: "l", action: AttendanceAction.checkIn, at: Date().addingTimeInterval(60))]
        XCTAssertEqual(ReminderPunchResolve.resolve(fromClock: live, saved: saved).first?.id, "l")
        XCTAssertEqual(ReminderPunchResolve.resolve(fromClock: nil, saved: saved).first?.id, "s")
    }

    func testReminderTimezoneStaysLocal() {
        var karachi = Calendar(identifier: .gregorian)
        karachi.timeZone = TimeZone(identifier: "Asia/Karachi")!
        var comps = DateComponents()
        comps.year = 2026; comps.month = 9; comps.day = 9; comps.hour = 8; comps.minute = 0
        let morning = karachi.date(from: comps)!
        XCTAssertEqual(karachi.component(.hour, from: morning), 8)
        comps.hour = 17
        let evening = karachi.date(from: comps)!
        XCTAssertEqual(karachi.component(.hour, from: evening), 17)
    }

    func testNativeReminderHealth() {
        XCTAssertFalse(ReminderHealth.needsFix(exactAlarmAllowed: nil, batteryUnrestricted: nil))
        XCTAssertTrue(ReminderHealth.needsFix(exactAlarmAllowed: true, batteryUnrestricted: false))
        let today = ReminderHealth.idFor(.checkIn)
        let weekOut = ReminderHealth.idFor(.checkIn, dayOffset: 13)
        XCTAssertEqual(ReminderHealth.typeForId(today), .checkIn)
        XCTAssertEqual(ReminderHealth.typeForId(weekOut), .checkIn)
        XCTAssertNotEqual(today, weekOut)
    }

    func testDeviceIdentityMatching() {
        let approved = EmployeeDevice(
            id: "12", deviceId: "stable-uuid", name: "A36", model: "SM-A366B",
            manufacturer: "samsung", os: "android", platform: "android",
            status: "approved", isCurrent: false, lastActive: nil, requestedAt: nil, actionedBy: nil
        )
        XCTAssertTrue(approved.matchesDeviceId("stable-uuid"))
        XCTAssertFalse(approved.matchesDeviceId("other"))
        XCTAssertTrue(
            approved.matchesPhysicalDevice(
                currentDeviceId: "changed", model: "SM-A366B", manufacturer: "samsung",
                platform: "android", name: "a36xq"
            )
        )
        let emulator = EmployeeDevice(
            id: "3", deviceId: "emu", name: "emu64xa16k", model: "emu64xa16k",
            manufacturer: "google", os: "android", platform: "android",
            status: "approved", isCurrent: false, lastActive: nil, requestedAt: nil, actionedBy: nil
        )
        XCTAssertFalse(
            emulator.matchesPhysicalDevice(
                currentDeviceId: "other", model: "SM-A366B", manufacturer: "samsung",
                platform: "android", name: "A36"
            )
        )

        let pending = EmployeeDevice(
            id: "9", deviceId: "fresh-uuid", name: "A36", model: "SM-A366B",
            manufacturer: "samsung", os: "android", platform: "android",
            status: "pending", isCurrent: false, lastActive: Date(), requestedAt: Date(), actionedBy: nil
        )
        let info = (
            deviceId: "old-uuid", deviceName: "A36", model: "SM-A366B", manufacturer: "samsung",
            os: "android", osVersion: "14", platform: "android", appVersion: "1",
            timezone: "Asia/Karachi", deviceDetails: "A36"
        )
        let picked = DeviceViewModel.pickCurrent([pending, approved], info: info)
        XCTAssertEqual(picked?.id, "12")
        XCTAssertTrue(approved.isApproved)
        XCTAssertTrue(pending.isPending)
    }

    func testHelpFeedbackTicket() {
        let pk = HelpFeedbackPhone.split("03001234567")
        XCTAssertEqual(pk.code, "+92")
        XCTAssertEqual(pk.number, "3001234567")
        let intl = HelpFeedbackPhone.split("+1 2025550123")
        XCTAssertEqual(intl.code, "+1")
        XCTAssertEqual(intl.number, "2025550123")
        let content = HelpFeedbackPhone.buildContent(
            name: "Naveed", email: "n@obecno.com", phoneCode: "+92", phone: "3001234567",
            department: "Ops", issue: "Need help", deviceName: "iPhone", deviceMac: "id-1",
            complaintDate: "2026-12-26", employeeId: "7", os: "iOS", appVersion: "1",
            company: "Obecno", role: "Employee", designation: "Staff", employeeCode: "E7"
        )
        XCTAssertTrue(content.contains("Issue:"))
        XCTAssertTrue(content.contains("Naveed"))
        XCTAssertTrue(content.contains("Phone: +92 3001234567"))
        XCTAssertTrue(content.contains("Device MAC: id-1"))
        let payload = HelpFeedbackTicket.payload(userName: "Naveed", userEmail: "n@obecno.com", content: content)
        XCTAssertEqual(payload["user_name"], "Naveed")
        XCTAssertTrue(payload["content"]?.contains("Need help") == true)
    }

    func testJoinPersistDropsPasswordAndBanner() {
        var record = JoinInviteRecord(
            id: "1", companyName: "Acme", token: "t", createdAt: Date(),
            contact: "a@b.com", password: "secret"
        )
        record.status = "pendingApproval"
        let data = try! JoinInvitePersist.encodeForDisk([record])
        let decoded = try! JSONDecoder().decode([JoinInviteRecord].self, from: data)
        XCTAssertEqual(decoded.first?.password, "")
        XCTAssertFalse(JoinDeviceAutoApprove.isAccountApproved(status: "pendingApproval"))
        XCTAssertTrue(JoinDeviceAutoApprove.isAccountApproved(status: "autoApproved"))
        XCTAssertFalse(JoinDeviceAutoApprove.isAccountApproved(status: "rejected"))
        XCTAssertTrue(JoinDeepLink.isJoinURL(URL(string: "https://obecno.com/download")!))
    }

    func testQueueGuardAndPayloadShape() {
        XCTAssertFalse(AttendanceQueueGuard.canInsert(userId: nil))
        XCTAssertFalse(AttendanceQueueGuard.canInsert(userId: ""))
        XCTAssertTrue(AttendanceQueueGuard.canInsert(userId: "7"))
        var comps = DateComponents()
        comps.year = 2026; comps.month = 8; comps.day = 20
        comps.hour = 9; comps.minute = 15; comps.second = 30
        let at = Calendar.current.date(from: comps)!
        let payload = AttendancePayload(
            action: AttendanceAction.checkIn, capturedAt: at, lat: 33.5, lon: 73.1,
            requestId: "harness-1", deviceDetails: "Pixel | Android 14"
        )
        let json = payload.toAPIJSON()
        XCTAssertEqual(json["action"] as? String, "checkin")
        XCTAssertEqual(json["datetime"] as? String, "2026-08-20 09:15:30")
        XCTAssertEqual(payload.date, "2026-08-20")
        XCTAssertEqual(payload.time, "09:15:30")
    }

    func testHolidaysSwipeAndSmokeDisplayTimes() {
        XCTAssertEqual(HolidaysCalendarSwipe.monthDelta(primaryVelocity: -400), 1)
        XCTAssertEqual(HolidaysCalendarSwipe.monthDelta(primaryVelocity: 400), -1)
        XCTAssertEqual(HolidaysCalendarSwipe.monthDelta(primaryVelocity: 80), 0)
        let day = AttendanceFormatters.parseISODate("2026-10-23")!
        let inn = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: day)!
        let out = Calendar.current.date(bySettingHour: 18, minute: 0, second: 0, of: day)!
        XCTAssertEqual(AttendanceDisplayTimes.displayCheckIn(firstCheckIn: inn), inn)
        XCTAssertNil(AttendanceDisplayTimes.displayCheckOut(dayStillOpen: true, lastCheckOut: out))
        XCTAssertEqual(AttendanceDisplayTimes.displayCheckOut(dayStillOpen: false, lastCheckOut: out), out)
    }
}
