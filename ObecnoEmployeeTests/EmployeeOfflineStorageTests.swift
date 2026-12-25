import XCTest
@testable import ObecnoEmployee

@MainActor
final class EmployeeOfflineStorageTests: XCTestCase {
    func testHistoryStorePersistsBreakEventsAndDayFlags() throws {
        let userId = "hist-\(UUID().uuidString)"
        let store = AttendanceHistoryStore(
            path: FileManager.default.temporaryDirectory
                .appendingPathComponent("hist-\(userId).db").path
        )
        var day = AttendanceDay(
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
        day.recordId = 42
        day.isEdited = true
        day.totalBreakSeconds = 1800
        day.cachedEvents = [
            AttendanceCachedEvent(type: "check_in", time: "09:00 AM", location: "Office"),
            AttendanceCachedEvent(type: "break_start", time: "01:00 PM", location: "Office"),
            AttendanceCachedEvent(type: "break_end", time: "01:30 PM", location: "Office"),
            AttendanceCachedEvent(type: "check_out", time: "06:00 PM", location: "Office"),
        ]
        try store.saveMonth(userId: userId, yearMonth: "2026-12", days: [day])

        let loaded = try XCTUnwrap(store.loadMonth(userId: userId, yearMonth: "2026-12"))
        XCTAssertEqual(loaded.days.first?.recordId, 42)
        XCTAssertEqual(loaded.days.first?.isEdited, true)
        XCTAssertEqual(loaded.days.first?.totalBreakSeconds, 1800)
        XCTAssertEqual(loaded.days.first?.checkIn, "09:00 AM")

        let events = store.loadEvents(userId: userId, date: "2026-12-25")
        XCTAssertEqual(events.map(\.type), ["check_in", "break_start", "break_end", "check_out"])
    }

    func testReminderSettingsAreUserScoped() {
        let path = FileManager.default.temporaryDirectory
            .appendingPathComponent("rem-\(UUID().uuidString).db").path
        let store = ReminderOfflineStore(path: path)
        store.saveSetting(userId: "user-a", type: "check_in", enabled: false, remindMinutes: 15)
        store.saveSetting(userId: "user-b", type: "check_in", enabled: true, remindMinutes: 0)

        XCTAssertEqual(store.loadSetting(userId: "user-a", type: "check_in")?.enabled, false)
        XCTAssertEqual(store.loadSetting(userId: "user-a", type: "check_in")?.remindMinutes, 15)
        XCTAssertEqual(store.loadSetting(userId: "user-b", type: "check_in")?.enabled, true)
    }

    func testReminderLogoutClearsRuntimeAndKeepsSettings() {
        let path = FileManager.default.temporaryDirectory
            .appendingPathComponent("rem-wipe-\(UUID().uuidString).db").path
        let store = ReminderOfflineStore(path: path)
        store.saveSetting(userId: "user-a", type: "check_in", enabled: false, remindMinutes: 10)
        store.saveLog(
            userId: "user-a",
            date: "2026-12-25",
            type: "check_in",
            firedAt: "2026-12-25T09:00:00Z",
            title: "Check in",
            message: "Time to check in"
        )
        store.clearRuntimeKeepingSettings()

        XCTAssertEqual(store.loadSetting(userId: "user-a", type: "check_in")?.enabled, false)
        XCTAssertTrue(store.loadLogs(userId: "user-a").isEmpty)
    }

    func testClockPersistWritesFlutterDayAndActiveKeys() {
        let userId = "clock-\(UUID().uuidString)"
        let defaults = UserDefaults.standard
        let dayKey = ClockFlutterSessionStore.dayKey(userId: userId, day: Date())
        let activeKey = ClockFlutterSessionStore.activeKey(userId: userId)
        defer {
            defaults.removeObject(forKey: dayKey)
            defaults.removeObject(forKey: activeKey)
            defaults.removeObject(forKey: "clock_local_session_\(userId)")
        }

        let event = ClockEvent(
            id: "e1",
            action: AttendanceAction.checkIn,
            at: Date(),
            location: "Office"
        )
        ClockFlutterSessionStore.persist(
            userId: userId,
            events: [event],
            sessionState: ClockSessionState.checkedIn.rawValue,
            openSessionStart: event.at,
            breakStartedAt: nil
        )

        XCTAssertNotNil(defaults.data(forKey: "clock_local_session_\(userId)"))
        XCTAssertNotNil(defaults.string(forKey: activeKey))
        XCTAssertNotNil(defaults.string(forKey: dayKey))
        XCTAssertTrue(dayKey.contains("\(Calendar.current.component(.year, from: Date()))-\(Calendar.current.component(.month, from: Date()))-"))
    }

    func testClockEventStoresTrustedTimeFields() throws {
        var event = ClockEvent(
            id: "e1",
            action: AttendanceAction.checkIn,
            at: Date(timeIntervalSince1970: 1_700_000_000),
            location: "Office"
        )
        event.phoneWallClock = Date(timeIntervalSince1970: 1_700_000_010)
        event.calculatedActualTime = Date(timeIntervalSince1970: 1_700_000_000)
        event.clockDifferenceMs = 10_000
        event.timeComparison = "mismatch"
        event.monotonicMs = 1234
        event.isValidLocation = true

        let data = try JSONEncoder().encode(event)
        let decoded = try JSONDecoder().decode(ClockEvent.self, from: data)
        XCTAssertEqual(decoded.clockDifferenceMs, 10_000)
        XCTAssertEqual(decoded.timeComparison, "mismatch")
        XCTAssertEqual(decoded.monotonicMs, 1234)
        XCTAssertEqual(decoded.isValidLocation, true)
        XCTAssertNotNil(decoded.phoneWallClock)
        XCTAssertNotNil(decoded.calculatedActualTime)
    }

    func testTrustedTimeKeepsAppOpenHistoryAndLastMonotonic() {
        let userId = "tt-\(UUID().uuidString)"
        defer { UserDefaults.standard.removeObject(forKey: "trusted_time_state_\(userId)") }
        let trusted = EmployeeTrustedTime()
        trusted.initStore()
        trusted.ensureLogin(userId: userId, createIfMissing: true)
        trusted.captureAppOpen()
        trusted.captureAppClose()
        trusted.captureAppOpen()

        XCTAssertGreaterThanOrEqual(trusted.state?.appOpenAnchors?.count ?? 0, 2)
        XCTAssertGreaterThanOrEqual(trusted.state?.appCloseAnchors?.count ?? 0, 1)
        XCTAssertNotNil(trusted.state?.lastObservedMonotonic)
        XCTAssertEqual(trusted.state?.sessionActive, true)
        trusted.clear()
    }

    func testLeaveQuotaResetLabelRoundTrip() async {
        let userId = "leave-\(UUID().uuidString)"
        let store = LeaveOfflineStore.shared
        await store.saveQuotaResetLabel("Leaves quota will be reset after the leave year", userId: userId)
        let loaded = await store.loadQuotaResetLabel(userId: userId)
        XCTAssertEqual(loaded, "Leaves quota will be reset after the leave year")
        await store.clear(userId: userId)
        let cleared = await store.loadQuotaResetLabel(userId: userId)
        XCTAssertNil(cleared)
    }

    func testLegalCacheRoundTripAndClear() {
        LegalCacheStore.cache(kind: .terms, content: "Terms body", updatedAt: "2026-12-01")
        LegalCacheStore.cache(kind: .privacy, content: "Privacy body", updatedAt: "2026-12-02")
        XCTAssertEqual(LegalCacheStore.cached(kind: .terms)?.content, "Terms body")
        XCTAssertEqual(LegalCacheStore.cached(kind: .privacy)?.updatedAt, "2026-12-02")
        LegalCacheStore.clearAll()
        XCTAssertNil(LegalCacheStore.cached(kind: .terms))
        XCTAssertNil(LegalCacheStore.cached(kind: .privacy))
    }

    func testPermissionLocationCacheRoundTrip() async {
        let token = TokenService.shared
        let previous = await token.cachedPermissionLocation()
        defer {
            Task { try? await token.cachePermissionLocation(previous) }
        }
        let location = AuthLocation(
            id: "perm-1",
            name: "HQ",
            latitude: 24.8,
            longitude: 67.0,
            radiusMeters: 120,
            isDefault: true,
            isActive: true,
            coordinatesRaw: "24.8,67.0"
        )
        try? await token.cachePermissionLocation(location)
        let loaded = await token.cachedPermissionLocation()
        XCTAssertEqual(loaded?.id, "perm-1")
        XCTAssertEqual(loaded?.name, "HQ")
    }

    func testJoinInvitePersistDropsPasswordAndKeepsStatus() throws {
        var record = JoinInviteRecord(
            id: "j1",
            companyName: "Acme",
            token: "tok",
            createdAt: Date(timeIntervalSince1970: 1_700_000_000),
            contact: "a@b.c",
            password: "secret"
        )
        record.channel = "email"
        record.source = "link"
        record.status = "pendingApproval"
        record.locationId = "loc-1"
        record.locationName = "HQ"

        let encoded = try JoinInvitePersist.encodeForDisk([record])
        let decoded = try JSONDecoder().decode([JoinInviteRecord].self, from: encoded)
        XCTAssertEqual(decoded.first?.password ?? "", "")
        XCTAssertEqual(decoded.first?.contact, "a@b.c")
        XCTAssertEqual(decoded.first?.status, "pendingApproval")
        XCTAssertEqual(decoded.first?.locationName, "HQ")
        XCTAssertEqual(decoded.first?.channel, "email")
        XCTAssertEqual(decoded.first?.source, "link")
    }

    func testClockPolicyAndGeofenceKeysAreUserScoped() {
        let userA = "pol-a-\(UUID().uuidString)"
        let userB = "pol-b-\(UUID().uuidString)"
        defer {
            ClockPolicyStore.clear(userId: userA)
            ClockPolicyStore.clear(userId: userB)
        }
        ClockPolicyStore.save(
            userId: userA,
            workStart: "9:15",
            workEnd: "18:0",
            graceMinutes: 0,
            workingDays: "1,2,3,4,5",
            maxBreakMinutes: 60
        )
        ClockPolicyStore.saveGeofence(userId: userA, isInRange: true, locationName: "HQ")

        XCTAssertEqual(ClockPolicyStore.load(userId: userA)?.maxBreakMinutes, 60)
        XCTAssertNil(ClockPolicyStore.load(userId: userB))
        XCTAssertEqual(ClockPolicyStore.loadGeofence(userId: userA)?.locationName, "HQ")
        XCTAssertEqual(ClockPolicyStore.loadGeofence(userId: userA)?.isInRange, true)
    }

    func testReminderArmedFlagIsUserScoped() {
        let userA = "arm-a-\(UUID().uuidString)"
        let userB = "arm-b-\(UUID().uuidString)"
        defer {
            UserDefaults.standard.removeObject(forKey: ReminderArmStore.armedKey(userId: userA))
            UserDefaults.standard.removeObject(forKey: ReminderArmStore.armedKey(userId: userB))
        }
        ReminderArmStore.setArmed(true, userId: userA)
        XCTAssertTrue(ReminderArmStore.isArmed(userId: userA))
        XCTAssertFalse(ReminderArmStore.isArmed(userId: userB))
    }

    func testCompanyPolicyTtlIsFiveMinutes() {
        let cache = CompanyPolicyCache()
        XCTAssertFalse(cache.isFresh)
        cache.markRefreshed()
        XCTAssertTrue(cache.isFresh)
        cache.invalidate()
        XCTAssertFalse(cache.isFresh)
        XCTAssertEqual(CompanyPolicyCache.ttl, 5 * 60)
    }

    func testSessionFlagsReadKeychainAfterUserDefaultsMigrate() {
        let suite = "session-flags-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: "session_active")
        defaults.set("user-9", forKey: "session_user_id")

        let store = SessionFlagStore(defaults: defaults, keyPrefix: "test_\(suite)_")
        XCTAssertTrue(store.sessionActive)
        XCTAssertEqual(store.sessionUserId, "user-9")
        XCTAssertEqual(KeychainStore.get("test_\(suite)_session_active"), "true")
        XCTAssertEqual(KeychainStore.get("test_\(suite)_session_user_id"), "user-9")
        KeychainStore.remove("test_\(suite)_session_active")
        KeychainStore.remove("test_\(suite)_session_user_id")
    }

    func testParseUserEnvelopeReadsPermissionLocation() {
        let json: [String: Any] = [
            "success": true,
            "data": [
                "id": "u1",
                "email": "a@b.c",
                "name": "Ada",
                "permission_location": [
                    "id": "pl1",
                    "name": "Gate",
                    "lat_lon": "24.8,67.0",
                ],
            ],
        ]
        let user = AuthParsing.parseUserEnvelope(json)
        XCTAssertEqual(user?.permissionLocation?.id, "pl1")
        XCTAssertEqual(user?.permissionLocation?.name, "Gate")
    }
}
