import XCTest
@testable import ObecnoEmployee

@MainActor
final class EmployeeParityTests: XCTestCase {
    func testSplashResolveTimeoutIsFourSeconds() {
        XCTAssertEqual(SplashTimeouts.resolveSeconds, 4)
    }

    func testSplashFailSafeTimeoutIsFiveSeconds() {
        XCTAssertEqual(SplashTimeouts.failSafeSeconds, 5)
    }

    func testSplashFallbackPrefersAuthenticatedEmployeeHome() {
        XCTAssertEqual(
            SplashTimeouts.fallbackRoute(isAuthenticated: true, onboardingCompleted: true),
            .employeeTabs
        )
    }

    func testSplashFallbackGoesToLoginWhenOnboardingDone() {
        XCTAssertEqual(
            SplashTimeouts.fallbackRoute(isAuthenticated: false, onboardingCompleted: true),
            .loginEmail
        )
    }

    func testSplashFallbackGoesToOnboardingWhenNotCompleted() {
        XCTAssertEqual(
            SplashTimeouts.fallbackRoute(isAuthenticated: false, onboardingCompleted: false),
            .onboarding
        )
    }

    func testSkipEnablePermissionsWhenSetupAlreadyDone() {
        XCTAssertTrue(
            PermissionGate.shouldSkipEnableScreen(
                setupDone: true,
                location: false,
                notifications: false,
                motion: false
            )
        )
    }

    func testSkipEnablePermissionsWhenOsAlreadyGranted() {
        XCTAssertTrue(
            PermissionGate.shouldSkipEnableScreen(
                setupDone: false,
                location: true,
                notifications: true,
                motion: true
            )
        )
    }

    func testDoNotSkipEnablePermissionsWhenMotionMissing() {
        XCTAssertFalse(
            PermissionGate.shouldSkipEnableScreen(
                setupDone: false,
                location: true,
                notifications: true,
                motion: false
            )
        )
    }

    func testJoinDeepLinkAcceptsHttpsDownload() {
        XCTAssertTrue(JoinDeepLink.isJoinURL(URL(string: "https://obecno.com/download")!))
        XCTAssertTrue(JoinDeepLink.isJoinURL(URL(string: "https://www.obecno.com/download?token=abc")!))
        XCTAssertTrue(JoinDeepLink.isJoinURL(URL(string: "http://obecno.com/download")!))
    }

    func testJoinDeepLinkRejectsOtherHttpsHosts() {
        XCTAssertFalse(JoinDeepLink.isJoinURL(URL(string: "https://example.com/download")!))
        XCTAssertFalse(JoinDeepLink.isJoinURL(URL(string: "https://obecno.com/about")!))
    }

    func testDownloadLinkRoutesHomeWhenAuthenticated() {
        XCTAssertEqual(
            JoinDeepLink.routeAfterDownload(isAuthenticated: true),
            .employeeTabs
        )
    }

    func testDownloadLinkRoutesLoginWhenSignedOut() {
        XCTAssertEqual(
            JoinDeepLink.routeAfterDownload(isAuthenticated: false),
            .loginEmail
        )
    }

    func testDebugLocalInviteAllowedOnlyOutsideRelease() {
        XCTAssertEqual(DebugLocalInvite.isAllowed, true)
    }

    func testLocalInviteMatcherRejectsEmptyPassword() {
        let records = [
            JoinInviteRecord(
                id: "1",
                companyName: "Acme",
                token: "t",
                createdAt: Date(),
                contact: "join@acme.test",
                password: ""
            )
        ]
        XCTAssertNil(
            DebugLocalInvite.match(records: records, contact: "join@acme.test", password: "")
        )
    }

    func testLocalInviteMatcherFindsContactAndPassword() {
        let records = [
            JoinInviteRecord(
                id: "1",
                companyName: "Acme",
                token: "t",
                createdAt: Date(),
                contact: "join@acme.test",
                password: "secret1"
            )
        ]
        let match = DebugLocalInvite.match(
            records: records,
            contact: " Join@Acme.Test ",
            password: "secret1"
        )
        XCTAssertEqual(match?.id, "1")
    }

    func testClockPermissionPollIsEightSeconds() {
        XCTAssertEqual(ClockPollIntervals.permissionSeconds, 8)
    }

    func testClockStatusSyncIsThirtySeconds() {
        XCTAssertEqual(ClockPollIntervals.statusSyncSeconds, 30)
    }

    func testDeviceStatusPollIsTenSeconds() {
        XCTAssertEqual(ClockPollIntervals.devicePollSeconds, 10)
    }

    func testUnregisteredToastOnlyOnAppStartAndLogin() {
        XCTAssertTrue(
            UnregisteredDeviceAlert.shouldToast(source: "APP_START", state: .unregistered)
        )
        XCTAssertTrue(
            UnregisteredDeviceAlert.shouldToast(source: "LOGIN", state: .pending)
        )
        XCTAssertFalse(
            UnregisteredDeviceAlert.shouldToast(source: "BACKGROUND", state: .unregistered)
        )
        XCTAssertFalse(
            UnregisteredDeviceAlert.shouldToast(source: "APP_START", state: .approved)
        )
    }

    func testClockChangedWhenWallAndMonoDivergeByMoreThanTwoMinutes() {
        XCTAssertFalse(ClockChangeDetect.changed(wallElapsed: 120, monoElapsed: 0))
        XCTAssertTrue(ClockChangeDetect.changed(wallElapsed: 121, monoElapsed: 0))
        XCTAssertTrue(ClockChangeDetect.changed(wallElapsed: 0, monoElapsed: 121))
    }

    func testClockEventPersistsClockChangedFlag() throws {
        let event = ClockEvent(
            id: "e1",
            action: AttendanceAction.checkIn,
            at: Date(timeIntervalSince1970: 1_767_000_000),
            location: "Office",
            clockChanged: true
        )
        let data = try JSONEncoder().encode(event)
        let decoded = try JSONDecoder().decode(ClockEvent.self, from: data)
        XCTAssertEqual(decoded.clockChanged, true)
    }

    func testStartForNewUserClearsPreviousEmployeeClockEvents() throws {
        let userA = "parity-a-\(UUID().uuidString)"
        let userB = "parity-b-\(UUID().uuidString)"
        let keyA = "clock_local_session_\(userA)"
        defer { UserDefaults.standard.removeObject(forKey: keyA) }

        let now = Date()
        let payload = LocalClockSessionFixture(
            state: ClockSessionState.checkedIn.rawValue,
            events: [
                ClockEvent(
                    id: "e1",
                    action: AttendanceAction.checkIn,
                    at: now,
                    location: "Office"
                )
            ],
            breakStartedAt: nil,
            openSessionStart: now
        )
        UserDefaults.standard.set(try JSONEncoder().encode(payload), forKey: keyA)

        let trusted = EmployeeTrustedTime()
        trusted.initStore()
        trusted.ensureLogin(userId: userA, createIfMissing: true)
        defer { trusted.clear() }

        let clock = ClockViewModel(sync: SyncService(), trustedTime: trusted)
        clock.start(userId: userA)
        XCTAssertFalse(clock.todayEvents.isEmpty)
        XCTAssertEqual(clock.sessionState, .checkedIn)

        clock.start(userId: userB)
        XCTAssertTrue(clock.todayEvents.isEmpty)
        XCTAssertEqual(clock.sessionState, .idle)
        clock.stop()
    }

    func testRetryDeadLetterRestoresPendingForSameUser() {
        let userId = "dead-\(UUID().uuidString)"
        let queue = AttendanceQueueStore.shared
        let payload = AttendancePayload(action: AttendanceAction.checkIn, lat: 1, lon: 2)
        XCTAssertTrue(queue.insert(payload, userId: userId))
        let item = queue.pending(userId: userId).first
        XCTAssertNotNil(item)
        queue.markDeadLetter(id: item!.id)
        XCTAssertEqual(queue.deadLetterCount(userId: userId), 1)
        XCTAssertTrue(queue.pending(userId: userId).isEmpty)

        XCTAssertTrue(queue.retryDeadLetter(id: item!.id, userId: userId))
        XCTAssertEqual(queue.deadLetterCount(userId: userId), 0)
        XCTAssertEqual(queue.pending(userId: userId).count, 1)
        queue.markSynced(id: item!.id)
    }

    func testLogoutWipeClearsUnscopedEmployeeStores() throws {
        let defaults = UserDefaults.standard
        defaults.set(Data("alerts".utf8), forKey: "alerts_items_employee_v2")
        defaults.set(["seen"], forKey: "alerts_seen_ids_v1")
        defaults.set(Data("logs".utf8), forKey: "reminder_logs_v1")
        defaults.set(Data("edits".utf8), forKey: AppPreferenceKey.attendanceEditRequests)

        let history = AttendanceHistoryStore(
            path: FileManager.default.temporaryDirectory
                .appendingPathComponent("wipe-\(UUID().uuidString).db").path
        )
        let userId = "wipe-\(UUID().uuidString)"
        try history.saveMonth(
            userId: userId,
            yearMonth: "2026-12",
            days: [
                AttendanceDay(
                    date: "2026-12-25",
                    classification: .present,
                    checkIn: "09:00 AM",
                    checkOut: "06:00 PM",
                    checkInLocation: "Office",
                    checkOutLocation: "Office",
                    workedMinutes: 480,
                    leaveType: nil,
                    note: nil
                )
            ]
        )
        history.clearAll()
        EmployeeSessionCleanup.wipeUnscopedKeys()

        XCTAssertNil(defaults.data(forKey: "alerts_items_employee_v2"))
        XCTAssertNil(defaults.stringArray(forKey: "alerts_seen_ids_v1"))
        XCTAssertNil(defaults.data(forKey: "reminder_logs_v1"))
        XCTAssertNil(defaults.data(forKey: AppPreferenceKey.attendanceEditRequests))
        XCTAssertNil(try history.loadMonth(userId: userId, yearMonth: "2026-12"))
    }
}

/// Local encode shape matching `ClockViewModel`'s private `LocalClockSession`.
private struct LocalClockSessionFixture: Codable {
    var state: String
    var events: [ClockEvent]
    var breakStartedAt: Date?
    var openSessionStart: Date?
}
