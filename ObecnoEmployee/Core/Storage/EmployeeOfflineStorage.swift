import Foundation
import SQLite3

/// Flutter attendance history event row (`check_in` / `break_start` / `break_end` / `check_out`).
struct AttendanceCachedEvent: Codable, Equatable {
    var type: String
    var time: String
    var location: String?
}

struct ReminderSettingRow: Equatable {
    var enabled: Bool
    var remindMinutes: Int
}

/// Flutter reminder tables on `attendance_offline.db`, keyed by `user_id`.
final class ReminderOfflineStore: @unchecked Sendable {
    static let shared = ReminderOfflineStore(path: AttendanceHistoryStore.defaultPath())

    private var db: OpaquePointer?
    private let lock = NSLock()
    private let path: String

    init(path: String) {
        self.path = path
        open()
        migrate()
    }

    deinit {
        if db != nil { sqlite3_close(db) }
    }

    func saveSetting(userId: String, type: String, enabled: Bool, remindMinutes: Int) {
        guard !userId.isEmpty else { return }
        lock.lock()
        defer { lock.unlock() }
        execBound(
            """
            INSERT OR REPLACE INTO reminder_settings (user_id, reminder_type, enabled, remind_minutes, updated_at)
            VALUES (?, ?, ?, ?, ?);
            """,
            [userId, type, enabled ? "1" : "0", String(remindMinutes), ISO8601DateFormatter().string(from: Date())]
        )
    }

    func loadSetting(userId: String, type: String) -> ReminderSettingRow? {
        lock.lock()
        defer { lock.unlock() }
        let rows = query(
            "SELECT enabled, remind_minutes FROM reminder_settings WHERE user_id = ? AND reminder_type = ?;",
            [userId, type]
        )
        guard let row = rows.first else { return nil }
        return ReminderSettingRow(
            enabled: (row.first ?? "0") == "1",
            remindMinutes: Int(row.count > 1 ? (row[1] ?? "0") : "0") ?? 0
        )
    }

    func loadSettings(userId: String) -> [String: ReminderSettingRow] {
        lock.lock()
        defer { lock.unlock() }
        let rows = query(
            "SELECT reminder_type, enabled, remind_minutes FROM reminder_settings WHERE user_id = ?;",
            [userId]
        )
        var out: [String: ReminderSettingRow] = [:]
        for row in rows where row.count >= 3 {
            guard let type = row[0] else { continue }
            out[type] = ReminderSettingRow(
                enabled: (row[1] ?? "0") == "1",
                remindMinutes: Int(row[2] ?? "0") ?? 0
            )
        }
        return out
    }

    func saveLog(userId: String, date: String, type: String, firedAt: String, title: String, message: String) {
        guard !userId.isEmpty else { return }
        lock.lock()
        defer { lock.unlock() }
        execBound(
            """
            INSERT INTO reminder_logs (user_id, date, reminder_type, fired_at, title, message)
            VALUES (?, ?, ?, ?, ?, ?);
            """,
            [userId, date, type, firedAt, title, message]
        )
        execBound(
            """
            INSERT OR IGNORE INTO reminder_notification_history (user_id, date, fired_at, reminder_type, title, message)
            VALUES (?, ?, ?, ?, ?, ?);
            """,
            [userId, date, firedAt, type, title, message]
        )
    }

    func loadLogs(userId: String) -> [(type: String, firedAt: String, title: String, message: String)] {
        lock.lock()
        defer { lock.unlock() }
        return query(
            "SELECT reminder_type, fired_at, title, message FROM reminder_logs WHERE user_id = ? ORDER BY id ASC;",
            [userId]
        ).compactMap { row in
            guard row.count >= 4, let type = row[0], let firedAt = row[1] else { return nil }
            return (type, firedAt, row[2] ?? "", row[3] ?? "")
        }
    }

    func replaceDayState(
        userId: String,
        date: String,
        clockStatus: String,
        firstCheckIn: String?,
        lastCheckOut: String?,
        breakStart: String?,
        breakEnd: String?
    ) {
        guard !userId.isEmpty else { return }
        lock.lock()
        defer { lock.unlock() }
        execBound(
            """
            INSERT OR REPLACE INTO reminder_day_state (
                user_id, date, clock_status, first_check_in, last_check_out, break_start, break_end, updated_at, synced
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, 0);
            """,
            [
                userId, date, clockStatus, firstCheckIn, lastCheckOut, breakStart, breakEnd,
                ISO8601DateFormatter().string(from: Date()),
            ]
        )
    }

    func replacePunches(userId: String, date: String, punches: [(kind: String, punchedAt: String)]) {
        guard !userId.isEmpty else { return }
        lock.lock()
        defer { lock.unlock() }
        execBound("DELETE FROM reminder_punches WHERE user_id = ? AND date = ?;", [userId, date])
        for punch in punches {
            execBound(
                """
                INSERT OR REPLACE INTO reminder_punches (user_id, date, kind, punched_at, synced)
                VALUES (?, ?, ?, ?, 0);
                """,
                [userId, date, punch.kind, punch.punchedAt]
            )
        }
    }

    /// Flutter `AttendanceDb.clearAll`: drop runtime reminder rows, keep settings and history.
    func clearRuntimeKeepingSettings() {
        lock.lock()
        defer { lock.unlock() }
        exec("DELETE FROM reminder_logs;")
        exec("DELETE FROM reminder_punches;")
        exec("DELETE FROM reminder_day_state;")
        exec("DELETE FROM reminder_deliveries;")
    }

    private func open() {
        let dir = (path as NSString).deletingLastPathComponent
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        if sqlite3_open(path, &db) != SQLITE_OK {
            db = nil
        }
    }

    private func migrate() {
        exec("""
        CREATE TABLE IF NOT EXISTS reminder_settings (
            user_id TEXT NOT NULL,
            reminder_type TEXT NOT NULL,
            enabled INTEGER NOT NULL DEFAULT 1,
            remind_minutes INTEGER,
            updated_at TEXT,
            synced INTEGER NOT NULL DEFAULT 0,
            PRIMARY KEY (user_id, reminder_type)
        );
        """)
        exec("""
        CREATE TABLE IF NOT EXISTS reminder_logs (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            user_id TEXT NOT NULL,
            date TEXT NOT NULL,
            reminder_type TEXT NOT NULL,
            fired_at TEXT NOT NULL,
            title TEXT,
            message TEXT,
            clock_status TEXT,
            delivered_at TEXT,
            synced INTEGER NOT NULL DEFAULT 0
        );
        """)
        exec("""
        CREATE TABLE IF NOT EXISTS reminder_punches (
            user_id TEXT NOT NULL,
            date TEXT NOT NULL,
            kind TEXT NOT NULL,
            punched_at TEXT NOT NULL,
            synced INTEGER NOT NULL DEFAULT 0,
            PRIMARY KEY (user_id, date, kind, punched_at)
        );
        """)
        exec("""
        CREATE TABLE IF NOT EXISTS reminder_day_state (
            user_id TEXT NOT NULL,
            date TEXT NOT NULL,
            clock_status TEXT NOT NULL,
            first_check_in TEXT,
            last_check_out TEXT,
            break_start TEXT,
            break_end TEXT,
            check_in_remind_at TEXT,
            check_out_remind_at TEXT,
            break_remind_at TEXT,
            break_end_remind_at TEXT,
            policy_check_in TEXT,
            policy_check_out TEXT,
            grace_minutes INTEGER,
            break_minutes INTEGER,
            long_attendance_hours INTEGER,
            updated_at TEXT NOT NULL,
            synced INTEGER NOT NULL DEFAULT 0,
            PRIMARY KEY (user_id, date)
        );
        """)
        exec("""
        CREATE TABLE IF NOT EXISTS reminder_deliveries (
            user_id TEXT NOT NULL,
            date TEXT NOT NULL,
            reminder_type TEXT NOT NULL,
            scheduled_at TEXT NOT NULL,
            delivered_at TEXT NOT NULL,
            clock_status TEXT,
            title TEXT,
            message TEXT,
            synced INTEGER NOT NULL DEFAULT 0,
            PRIMARY KEY (user_id, date, reminder_type, scheduled_at)
        );
        """)
        exec("""
        CREATE TABLE IF NOT EXISTS reminder_notification_history (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            user_id TEXT NOT NULL,
            date TEXT NOT NULL,
            fired_at TEXT NOT NULL,
            reminder_type TEXT NOT NULL,
            title TEXT,
            message TEXT
        );
        """)
        exec("""
        CREATE UNIQUE INDEX IF NOT EXISTS idx_reminder_history_identity
        ON reminder_notification_history(user_id, reminder_type, fired_at);
        """)
    }

    private func exec(_ sql: String) {
        var err: UnsafeMutablePointer<CChar>?
        sqlite3_exec(db, sql, nil, nil, &err)
        if err != nil { sqlite3_free(err) }
    }

    private func execBound(_ sql: String, _ values: [String?]) {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return }
        defer { sqlite3_finalize(stmt) }
        for (i, value) in values.enumerated() {
            if let value {
                sqlite3_bind_text(stmt, Int32(i + 1), value, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
            } else {
                sqlite3_bind_null(stmt, Int32(i + 1))
            }
        }
        _ = sqlite3_step(stmt)
    }

    private func query(_ sql: String, _ values: [String?]) -> [[String?]] {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(stmt) }
        for (i, value) in values.enumerated() {
            if let value {
                sqlite3_bind_text(stmt, Int32(i + 1), value, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
            } else {
                sqlite3_bind_null(stmt, Int32(i + 1))
            }
        }
        var rows: [[String?]] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            let count = Int(sqlite3_column_count(stmt))
            var cols: [String?] = []
            for i in 0..<count {
                if sqlite3_column_type(stmt, Int32(i)) == SQLITE_NULL {
                    cols.append(nil)
                } else if let c = sqlite3_column_text(stmt, Int32(i)) {
                    cols.append(String(cString: c))
                } else {
                    cols.append(nil)
                }
            }
            rows.append(cols)
        }
        return rows
    }
}

/// Flutter clock prefs: keep the existing blob and also write `clock_events_*` keys.
enum ClockFlutterSessionStore {
    static func activeKey(userId: String) -> String { "clock_events_\(userId)_active" }

    static func dayKey(userId: String, day: Date) -> String {
        let cal = Calendar.current
        return "clock_events_\(userId)_\(cal.component(.year, from: day))-\(cal.component(.month, from: day))-\(cal.component(.day, from: day))"
    }

    static func persist(
        userId: String,
        events: [ClockEvent],
        sessionState: String,
        openSessionStart: Date?,
        breakStartedAt: Date?
    ) {
        let payload = LocalClockSessionBlob(
            state: sessionState,
            events: events,
            breakStartedAt: breakStartedAt,
            openSessionStart: openSessionStart
        )
        if let data = try? JSONEncoder().encode(payload) {
            UserDefaults.standard.set(data, forKey: "clock_local_session_\(userId)")
        }
        if let json = flutterEventsJSON(events) {
            UserDefaults.standard.set(json, forKey: activeKey(userId: userId))
            let day = openSessionStart ?? events.first?.at ?? Date()
            UserDefaults.standard.set(json, forKey: dayKey(userId: userId, day: day))
        }
    }

    static func restoreEvents(userId: String) -> [ClockEvent]? {
        let defaults = UserDefaults.standard
        if let raw = defaults.string(forKey: activeKey(userId: userId)),
           let events = decodeFlutterEvents(raw) {
            return events
        }
        return nil
    }

    static func flutterEventsJSON(_ events: [ClockEvent]) -> String? {
        let rows: [[String: Any]] = events.map { event in
            var row: [String: Any] = [
                "id": event.id,
                "type": flutterType(event.action),
                "time": ISO8601DateFormatter().string(from: event.at),
                "is_valid_location": event.isValidLocation ?? true,
                "edit_requests": [],
            ]
            if let location = event.location { row["location"] = location }
            if let wall = event.phoneWallClock {
                row["phone_wall_clock"] = ISO8601DateFormatter().string(from: wall)
            }
            if let actual = event.calculatedActualTime {
                row["calculated_actual_time"] = ISO8601DateFormatter().string(from: actual)
            }
            if let changed = event.clockChanged { row["clock_changed"] = changed }
            if let diff = event.clockDifferenceMs { row["clock_difference_ms"] = diff }
            if let comparison = event.timeComparison { row["time_comparison"] = comparison }
            if let mono = event.monotonicMs { row["monotonic_ms"] = mono }
            return row
        }
        guard let data = try? JSONSerialization.data(withJSONObject: rows),
              let json = String(data: data, encoding: .utf8) else { return nil }
        return json
    }

    static func decodeFlutterEvents(_ raw: String) -> [ClockEvent]? {
        guard let data = raw.data(using: .utf8),
              let list = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return nil
        }
        let iso = ISO8601DateFormatter()
        return list.compactMap { row in
            guard let id = row["id"] as? String,
                  let type = row["type"] as? String,
                  let timeRaw = row["time"] as? String,
                  let at = iso.date(from: timeRaw) ?? ISO8601DateFormatter().date(from: timeRaw)
            else { return nil }
            var event = ClockEvent(
                id: id,
                action: nativeAction(type),
                at: at,
                location: row["location"] as? String,
                clockChanged: row["clock_changed"] as? Bool
            )
            event.isValidLocation = row["is_valid_location"] as? Bool
            event.clockDifferenceMs = row["clock_difference_ms"] as? Int
            event.timeComparison = row["time_comparison"] as? String
            event.monotonicMs = row["monotonic_ms"] as? Int
            return event
        }
    }

    private static func flutterType(_ action: String) -> String {
        switch action {
        case AttendanceAction.checkIn: return "checkIn"
        case AttendanceAction.checkOut: return "checkOut"
        case AttendanceAction.breakStart: return "breakStart"
        case AttendanceAction.breakEnd: return "breakEnd"
        default: return action
        }
    }

    private static func nativeAction(_ type: String) -> String {
        switch type {
        case "checkIn": return AttendanceAction.checkIn
        case "checkOut": return AttendanceAction.checkOut
        case "breakStart": return AttendanceAction.breakStart
        case "breakEnd": return AttendanceAction.breakEnd
        default: return type
        }
    }
}

private struct LocalClockSessionBlob: Codable {
    var state: String
    var events: [ClockEvent]
    var breakStartedAt: Date?
    var openSessionStart: Date?
}

struct ClockPolicySnapshot: Equatable {
    var workStart: String
    var workEnd: String
    var graceMinutes: Int
    var workingDays: String
    var maxBreakMinutes: Int
}

struct ClockGeofenceSnapshot: Equatable {
    var isInRange: Bool
    var locationName: String
}

enum ClockPolicyStore {
    static func save(
        userId: String,
        workStart: String,
        workEnd: String,
        graceMinutes: Int,
        workingDays: String,
        maxBreakMinutes: Int
    ) {
        let defaults = UserDefaults.standard
        defaults.set(workStart, forKey: "clock_policy_work_start_\(userId)")
        defaults.set(workEnd, forKey: "clock_policy_work_end_\(userId)")
        defaults.set(graceMinutes, forKey: "clock_policy_grace_minutes_\(userId)")
        defaults.set(workingDays, forKey: "clock_policy_working_days_\(userId)")
        defaults.set(maxBreakMinutes, forKey: "clock_policy_max_break_minutes_\(userId)")
    }

    static func load(userId: String) -> ClockPolicySnapshot? {
        let defaults = UserDefaults.standard
        guard defaults.object(forKey: "clock_policy_max_break_minutes_\(userId)") != nil else { return nil }
        return ClockPolicySnapshot(
            workStart: defaults.string(forKey: "clock_policy_work_start_\(userId)") ?? "9:15",
            workEnd: defaults.string(forKey: "clock_policy_work_end_\(userId)") ?? "18:0",
            graceMinutes: defaults.integer(forKey: "clock_policy_grace_minutes_\(userId)"),
            workingDays: defaults.string(forKey: "clock_policy_working_days_\(userId)") ?? "1,2,3,4,5",
            maxBreakMinutes: defaults.integer(forKey: "clock_policy_max_break_minutes_\(userId)")
        )
    }

    static func saveGeofence(userId: String, isInRange: Bool, locationName: String) {
        UserDefaults.standard.set(isInRange, forKey: "clock_is_in_range_\(userId)")
        UserDefaults.standard.set(locationName, forKey: "clock_selected_location_name_\(userId)")
    }

    static func loadGeofence(userId: String) -> ClockGeofenceSnapshot? {
        let defaults = UserDefaults.standard
        guard defaults.object(forKey: "clock_is_in_range_\(userId)") != nil else { return nil }
        return ClockGeofenceSnapshot(
            isInRange: defaults.bool(forKey: "clock_is_in_range_\(userId)"),
            locationName: defaults.string(forKey: "clock_selected_location_name_\(userId)") ?? ""
        )
    }

    static func clear(userId: String) {
        let defaults = UserDefaults.standard
        for key in [
            "clock_policy_work_start_\(userId)",
            "clock_policy_work_end_\(userId)",
            "clock_policy_grace_minutes_\(userId)",
            "clock_policy_working_days_\(userId)",
            "clock_policy_max_break_minutes_\(userId)",
            "clock_is_in_range_\(userId)",
            "clock_selected_location_name_\(userId)",
        ] {
            defaults.removeObject(forKey: key)
        }
    }
}

struct LegalCacheSnapshot: Equatable {
    var content: String
    var updatedAt: String?
}

enum LegalCacheStore {
    static func cache(kind: LegalKind, content: String, updatedAt: String?) {
        let keys = keys(for: kind)
        try? KeychainStore.set(content, forKey: keys.content)
        if let updatedAt, !updatedAt.isEmpty {
            try? KeychainStore.set(updatedAt, forKey: keys.updatedAt)
        } else {
            KeychainStore.remove(keys.updatedAt)
        }
    }

    static func cached(kind: LegalKind) -> LegalCacheSnapshot? {
        let keys = keys(for: kind)
        guard let content = KeychainStore.get(keys.content), !content.isEmpty else { return nil }
        return LegalCacheSnapshot(content: content, updatedAt: KeychainStore.get(keys.updatedAt))
    }

    static func clearAll() {
        for kind in [LegalKind.terms, LegalKind.privacy] {
            let keys = keys(for: kind)
            KeychainStore.remove(keys.content)
            KeychainStore.remove(keys.updatedAt)
        }
    }

    static func preload() async {
        await refresh(kind: .terms, path: APIConstants.Endpoints.termsAndConditions)
        await refresh(kind: .privacy, path: APIConstants.Endpoints.privacyPolicy)
    }

    private static func refresh(kind: LegalKind, path: String) async {
        guard let json = try? await APIClient.shared.get(path, skipAuthInterceptor: true) else { return }
        let parsed = parse(json)
        guard !parsed.content.isEmpty else { return }
        cache(kind: kind, content: parsed.content, updatedAt: parsed.updatedAt)
    }

    static func parse(_ json: [String: Any]) -> (content: String, updatedAt: String?) {
        let data = json["data"]
        var raw = ""
        var updatedAt: String?
        if let s = data as? String {
            raw = s
        } else if let map = data as? [String: Any] {
            raw = (map["content"] as? String)
                ?? (map["html"] as? String)
                ?? (map["body"] as? String)
                ?? ""
            updatedAt = map["updated_at"] as? String ?? map["updatedAt"] as? String
        }
        if raw.isEmpty {
            raw = (json["message"] as? String) ?? ""
        }
        return (HtmlPlainText.strip(raw), updatedAt)
    }

    private static func keys(for kind: LegalKind) -> (content: String, updatedAt: String) {
        switch kind {
        case .terms: return ("terms_content_v1", "terms_updated_at_v1")
        case .privacy: return ("privacy_content_v1", "privacy_updated_at_v1")
        }
    }
}

enum JoinInvitePersist {
    static func encodeForDisk(_ records: [JoinInviteRecord]) throws -> Data {
        let stripped = records.map { record -> JoinInviteRecord in
            var copy = record
            copy.password = ""
            return copy
        }
        return try JSONEncoder().encode(stripped)
    }
}

enum ReminderArmStore {
    static func armedKey(userId: String) -> String { "reminder_clock_armed_\(userId)" }

    static func isArmed(userId: String) -> Bool {
        UserDefaults.standard.bool(forKey: armedKey(userId: userId))
    }

    static func setArmed(_ value: Bool, userId: String) {
        UserDefaults.standard.set(value, forKey: armedKey(userId: userId))
    }
}

final class CompanyPolicyCache {
    static let ttl: TimeInterval = 5 * 60
    private var lastRefreshedAt: Date?

    var isFresh: Bool {
        guard let lastRefreshedAt else { return false }
        return Date().timeIntervalSince(lastRefreshedAt) < Self.ttl
    }

    func markRefreshed(at date: Date = Date()) {
        lastRefreshedAt = date
    }

    func invalidate() {
        lastRefreshedAt = nil
    }
}

/// Flutter session flags live in secure storage. Read Keychain first, then migrate UserDefaults.
final class SessionFlagStore {
    static let shared = SessionFlagStore(defaults: .standard, keyPrefix: "")

    private let defaults: UserDefaults
    private let keyPrefix: String

    init(defaults: UserDefaults, keyPrefix: String) {
        self.defaults = defaults
        self.keyPrefix = keyPrefix
    }

    var sessionActive: Bool {
        get { boolValue("session_active") }
        set { setBool(newValue, key: "session_active") }
    }

    var sessionUserId: String? {
        get { stringValue("session_user_id") }
        set { setString(newValue, key: "session_user_id") }
    }

    var sessionUserRole: String? {
        get { stringValue("session_user_role") }
        set { setString(newValue, key: "session_user_role") }
    }

    var selectedLocationId: String? {
        get { stringValue("session_selected_location_id") }
        set { setString(newValue, key: "session_selected_location_id") }
    }

    var savedLoginEmail: String? {
        get { stringValue("saved_login_email") }
        set { setString(newValue, key: "saved_login_email") }
    }

    var rememberMe: Bool {
        get {
            if let raw = stringValue("remember_me") { return raw == "true" }
            return defaults.object(forKey: "remember_me") as? Bool ?? true
        }
        set { setString(newValue ? "true" : "false", key: "remember_me") }
    }

    var onboardingCompleted: Bool {
        get { boolValue("onboarding_completed") }
        set { setBool(newValue, key: "onboarding_completed") }
    }

    var permissionsSetupCompleted: Bool {
        get { boolValue("permissions_setup_completed") }
        set { setBool(newValue, key: "permissions_setup_completed") }
    }

    var localInviteSession: Bool {
        get { boolValue("auth_local_invite_session_v1") }
        set { setBool(newValue, key: "auth_local_invite_session_v1") }
    }

    private func namespaced(_ key: String) -> String { keyPrefix + key }

    private func boolValue(_ key: String) -> Bool {
        if let raw = KeychainStore.get(namespaced(key)) {
            return raw == "true"
        }
        let value = defaults.bool(forKey: key)
        if defaults.object(forKey: key) != nil {
            try? KeychainStore.set(value ? "true" : "false", forKey: namespaced(key))
        }
        return value
    }

    private func setBool(_ value: Bool, key: String) {
        defaults.set(value, forKey: key)
        try? KeychainStore.set(value ? "true" : "false", forKey: namespaced(key))
    }

    private func stringValue(_ key: String) -> String? {
        if let raw = KeychainStore.get(namespaced(key)), !raw.isEmpty {
            return raw
        }
        let value = defaults.string(forKey: key)
        if let value, !value.isEmpty {
            try? KeychainStore.set(value, forKey: namespaced(key))
        }
        return value
    }

    private func setString(_ value: String?, key: String) {
        if let value {
            defaults.set(value, forKey: key)
            try? KeychainStore.set(value, forKey: namespaced(key))
        } else {
            defaults.removeObject(forKey: key)
            KeychainStore.remove(namespaced(key))
        }
    }
}
