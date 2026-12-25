import Foundation
import SQLite3

/// Flutter `attendance_offline.db` month cache (`attendance_days` / `events` / `month_meta`).
/// Punch queue stays on `obecno_attendance_queue.db`. This store is the history cache.
final class AttendanceHistoryStore: @unchecked Sendable {
    static let shared = AttendanceHistoryStore(path: AttendanceHistoryStore.defaultPath())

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

    static func defaultPath() -> String {
        let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url.appendingPathComponent("attendance_offline.db").path
    }

    func saveMonth(userId: String, yearMonth: String, days: [AttendanceDay]) throws {
        lock.lock()
        defer { lock.unlock() }
        exec("BEGIN IMMEDIATE;")
        let nextMonth = Self.nextMonthKey(yearMonth)
        execBound(
            "DELETE FROM attendance_events WHERE user_id = ? AND date >= ? AND date < ?;",
            [userId, "\(yearMonth)-01", "\(nextMonth)-01"]
        )
        execBound(
            "DELETE FROM attendance_days WHERE month = ? AND user_id = ?;",
            [yearMonth, userId]
        )
        for day in days {
            insertDay(userId: userId, yearMonth: yearMonth, day: day)
            insertEvents(userId: userId, day: day)
        }
        execBound(
            """
            INSERT OR REPLACE INTO attendance_month_meta (month, user_id, is_empty, synced_at)
            VALUES (?, ?, ?, ?);
            """,
            [yearMonth, userId, days.isEmpty ? "1" : "0", ISO8601DateFormatter().string(from: Date())]
        )
        exec("COMMIT;")
    }

    func loadMonth(userId: String, yearMonth: String) throws -> AttendanceMonthCache? {
        lock.lock()
        defer { lock.unlock() }
        let meta = query(
            "SELECT is_empty, synced_at FROM attendance_month_meta WHERE month = ? AND user_id = ?;",
            [yearMonth, userId]
        )
        guard let metaRow = meta.first else { return nil }
        let days = loadDaysLocked(userId: userId, yearMonth: yearMonth)
        let fetched = ISO8601DateFormatter().date(from: metaRow[1] ?? "") ?? Date()
        return AttendanceMonthCache(yearMonth: yearMonth, days: days, fetchedAt: fetched)
    }

    func clearAll() {
        lock.lock()
        defer { lock.unlock() }
        exec("DELETE FROM attendance_events;")
        exec("DELETE FROM attendance_days;")
        exec("DELETE FROM attendance_month_meta;")
    }

    private func loadDaysLocked(userId: String, yearMonth: String) -> [AttendanceDay] {
        let rows = query(
            """
            SELECT date, classification, first_check_in, last_check_out,
                   check_in_location, check_out_location, worked_minutes, leave_type, note,
                   record_id, is_edited, total_break_duration
            FROM attendance_days
            WHERE user_id = ? AND month = ?
            ORDER BY date ASC;
            """,
            [userId, yearMonth]
        )
        return rows.compactMap { cols in
            guard cols.count >= 9, let date = cols[0] else { return nil }
            let classification = DayClassification(rawValue: cols[1] ?? "") ?? .unknown
            let minutes = cols[6].flatMap { Int($0) }
            var day = AttendanceDay(
                date: date,
                classification: classification,
                checkIn: nonempty(cols[2]),
                checkOut: nonempty(cols[3]),
                checkInLocation: nonempty(cols[4]),
                checkOutLocation: nonempty(cols[5]),
                workedMinutes: minutes,
                leaveType: nonempty(cols[7]),
                note: nonempty(cols[8])
            )
            if cols.count > 9 { day.recordId = cols[9].flatMap { Int($0) } }
            if cols.count > 10 { day.isEdited = (cols[10] ?? "0") == "1" }
            if cols.count > 11 { day.totalBreakSeconds = cols[11].flatMap { Int($0) } }
            day.cachedEvents = loadEventsLocked(userId: userId, date: date)
            return day
        }
    }

    func loadEvents(userId: String, date: String) -> [AttendanceCachedEvent] {
        lock.lock()
        defer { lock.unlock() }
        return loadEventsLocked(userId: userId, date: date)
    }

    private func loadEventsLocked(userId: String, date: String) -> [AttendanceCachedEvent] {
        let rows = query(
            """
            SELECT type, timestamp, location FROM attendance_events
            WHERE user_id = ? AND date = ?
            ORDER BY timestamp ASC;
            """,
            [userId, date]
        )
        return rows.compactMap { cols in
            guard cols.count >= 2, let type = cols[0], let stamp = cols[1] else { return nil }
            return AttendanceCachedEvent(
                type: type,
                time: Self.displayTime(from: stamp, date: date),
                location: nonempty(cols.count > 2 ? cols[2] : nil)
            )
        }
    }

    private func insertDay(userId: String, yearMonth: String, day: AttendanceDay) {
        execBound(
            """
            INSERT OR REPLACE INTO attendance_days (
                date, user_id, month, first_check_in, last_check_out,
                check_in_location, check_out_location, worked_minutes,
                classification, is_leave, is_holiday, holiday_name, leave_type, note,
                record_id, is_edited, total_break_duration
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
            """,
            [
                day.date,
                userId,
                yearMonth,
                day.checkIn,
                day.checkOut,
                day.checkInLocation,
                day.checkOutLocation,
                day.workedMinutes.map(String.init),
                day.classification.rawValue,
                day.classification == .leave ? "1" : "0",
                day.classification == .holiday ? "1" : "0",
                day.classification == .holiday ? day.note : nil,
                day.leaveType,
                day.note,
                day.recordId.map(String.init),
                (day.isEdited ?? false) ? "1" : "0",
                day.totalBreakSeconds.map(String.init),
            ]
        )
    }

    private func insertEvents(userId: String, day: AttendanceDay) {
        var index = 0
        func insert(_ type: String, _ time: String?, _ location: String?) {
            guard let time, !time.isEmpty else { return }
            let id = "\(day.date)_\(type)_\(index)"
            index += 1
            execBound(
                """
                INSERT OR REPLACE INTO attendance_events (id, user_id, date, type, timestamp, location)
                VALUES (?, ?, ?, ?, ?, ?);
                """,
                [id, userId, day.date, type, Self.sortableTimestamp(date: day.date, time: time), location]
            )
        }
        if let cached = day.cachedEvents, !cached.isEmpty {
            for event in cached {
                insert(event.type, event.time, event.location)
            }
            return
        }
        insert("check_in", day.checkIn, day.checkInLocation)
        insert("check_out", day.checkOut, day.checkOutLocation)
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
        CREATE TABLE IF NOT EXISTS attendance_days (
            date TEXT NOT NULL,
            user_id TEXT NOT NULL,
            month TEXT NOT NULL,
            first_check_in TEXT,
            last_check_out TEXT,
            check_in_location TEXT,
            check_out_location TEXT,
            worked_minutes INTEGER,
            classification TEXT,
            is_leave INTEGER NOT NULL DEFAULT 0,
            is_holiday INTEGER NOT NULL DEFAULT 0,
            holiday_name TEXT,
            leave_type TEXT,
            note TEXT,
            record_id INTEGER,
            is_edited INTEGER NOT NULL DEFAULT 0,
            total_break_duration INTEGER NOT NULL DEFAULT 0,
            PRIMARY KEY (date, user_id)
        );
        """)
        exec("CREATE INDEX IF NOT EXISTS idx_attendance_days_month ON attendance_days(user_id, month);")
        addColumn("attendance_days", "record_id", "INTEGER")
        addColumn("attendance_days", "is_edited", "INTEGER NOT NULL DEFAULT 0")
        addColumn("attendance_days", "total_break_duration", "INTEGER NOT NULL DEFAULT 0")
        exec("""
        CREATE TABLE IF NOT EXISTS attendance_events (
            id TEXT NOT NULL,
            user_id TEXT NOT NULL,
            date TEXT NOT NULL,
            type TEXT NOT NULL,
            timestamp TEXT NOT NULL,
            location TEXT,
            PRIMARY KEY (id, user_id)
        );
        """)
        exec("CREATE INDEX IF NOT EXISTS idx_attendance_events_date ON attendance_events(user_id, date);")
        exec("""
        CREATE TABLE IF NOT EXISTS attendance_month_meta (
            month TEXT NOT NULL,
            user_id TEXT NOT NULL,
            is_empty INTEGER NOT NULL DEFAULT 0,
            synced_at TEXT,
            PRIMARY KEY (month, user_id)
        );
        """)
    }

    private func addColumn(_ table: String, _ name: String, _ spec: String) {
        let rows = query("PRAGMA table_info(\(table));", [])
        if rows.contains(where: { $0.count > 1 && $0[1] == name }) { return }
        exec("ALTER TABLE \(table) ADD COLUMN \(name) \(spec);")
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
            bindText(stmt, Int32(i + 1), value)
        }
        _ = sqlite3_step(stmt)
    }

    private func query(_ sql: String, _ values: [String?]) -> [[String?]] {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(stmt) }
        for (i, value) in values.enumerated() {
            bindText(stmt, Int32(i + 1), value)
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

    private func bindText(_ stmt: OpaquePointer?, _ index: Int32, _ value: String?) {
        if let value {
            sqlite3_bind_text(stmt, index, value, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
        } else {
            sqlite3_bind_null(stmt, index)
        }
    }

    private func nonempty(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }

    static func sortableTimestamp(date: String, time: String) -> String {
        if let parts = MonthSummary.parseClockPublic(time) {
            return String(format: "%@T%02d:%02d:00", date, parts.hour, parts.minute)
        }
        return "\(date) \(time)"
    }

    static func displayTime(from stamp: String, date: String) -> String {
        if stamp.contains("T") {
            let clock = stamp.split(separator: "T").last.map(String.init) ?? stamp
            let bits = clock.split(separator: ":")
            if bits.count >= 2, let hour = Int(bits[0]), let minute = Int(bits[1]) {
                let hour12 = hour % 12 == 0 ? 12 : hour % 12
                let ampm = hour >= 12 ? "PM" : "AM"
                return String(format: "%02d:%02d %@", hour12, minute, ampm)
            }
        }
        let prefix = date + " "
        return stamp.hasPrefix(prefix) ? String(stamp.dropFirst(prefix.count)) : stamp
    }

    static func nextMonthKey(_ yearMonth: String) -> String {
        let parts = yearMonth.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 2 else { return yearMonth }
        var comps = DateComponents()
        comps.year = parts[0]
        comps.month = parts[1] + 1
        comps.day = 1
        let date = Calendar.current.date(from: comps) ?? Date()
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM"
        return f.string(from: date)
    }
}
