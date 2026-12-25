import Foundation
import SQLite3

struct AttendanceAction {
    static let checkIn = "checkin"
    static let checkOut = "checkout"
    static let breakStart = "breakout"
    static let breakEnd = "breakin"
    static let outOfRange = "out_of_range"
}

struct AttendancePayload: Codable, Equatable, Identifiable {
    var id: String { requestId }
    var action: String
    var capturedAt: Date
    var lat: Double?
    var lon: Double?
    var requestId: String
    var deviceDetails: String

    init(
        action: String,
        capturedAt: Date = Date(),
        lat: Double? = nil,
        lon: Double? = nil,
        requestId: String? = nil,
        deviceDetails: String? = nil
    ) {
        self.action = action
        self.capturedAt = capturedAt
        self.lat = lat
        self.lon = lon
        self.requestId = requestId ?? Self.makeRequestId(action: action, at: capturedAt)
        self.deviceDetails = deviceDetails ?? Self.defaultDeviceDetails()
    }

    var date: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: capturedAt)
    }

    var time: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "HH:mm:ss"
        return f.string(from: capturedAt)
    }

    var datetime: String { "\(date) \(time)" }

    func toAPIJSON() -> [String: Any] {
        var json: [String: Any] = [
            "action": action,
            "device_details": deviceDetails,
            "datetime": datetime,
        ]
        if let lat { json["lat"] = lat }
        if let lon { json["lon"] = lon }
        return json
    }

    private static func makeRequestId(action: String, at: Date) -> String {
        let rand = String(format: "%08x", UInt32.random(in: 0...UInt32.max))
        return "\(Int(at.timeIntervalSince1970 * 1_000_000))-\(action)-\(rand)"
    }

    private static func defaultDeviceDetails() -> String {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        return "iPhone | iOS \(version.majorVersion).\(version.minorVersion)"
    }
}

struct QueueItem: Identifiable, Equatable {
    var id: Int
    var payload: AttendancePayload
    var retryCount: Int
    var isDeadLetter: Bool
    var userId: String
}

final class AttendanceQueueStore {
    static let shared = AttendanceQueueStore()

    private var db: OpaquePointer?
    private let dbName = "obecno_attendance_queue.db"

    init() {
        open()
        migrate()
    }

    deinit {
        if db != nil { sqlite3_close(db) }
    }

    private func open() {
        let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        let path = url.appendingPathComponent(dbName).path
        if sqlite3_open(path, &db) != SQLITE_OK {
            db = nil
        }
    }

    private func migrate() {
        exec("""
        CREATE TABLE IF NOT EXISTS attendance_queue (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            action TEXT NOT NULL,
            date TEXT NOT NULL,
            time TEXT NOT NULL,
            lat REAL,
            lon REAL,
            created_at TEXT NOT NULL,
            is_synced INTEGER NOT NULL DEFAULT 0,
            request_id TEXT NOT NULL UNIQUE,
            device_details TEXT,
            retry_count INTEGER NOT NULL DEFAULT 0,
            is_dead_letter INTEGER NOT NULL DEFAULT 0,
            user_id TEXT
        );
        """)
    }

    @discardableResult
    func insert(_ payload: AttendancePayload, userId: String?) -> Bool {
        let sql = """
        INSERT OR IGNORE INTO attendance_queue
        (action, date, time, lat, lon, created_at, is_synced, request_id, device_details, retry_count, is_dead_letter, user_id)
        VALUES (?, ?, ?, ?, ?, ?, 0, ?, ?, 0, 0, ?);
        """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return false }
        defer { sqlite3_finalize(stmt) }
        bindText(stmt, 1, payload.action)
        bindText(stmt, 2, payload.date)
        bindText(stmt, 3, payload.time)
        if let lat = payload.lat { sqlite3_bind_double(stmt, 4, lat) } else { sqlite3_bind_null(stmt, 4) }
        if let lon = payload.lon { sqlite3_bind_double(stmt, 5, lon) } else { sqlite3_bind_null(stmt, 5) }
        bindText(stmt, 6, ISO8601DateFormatter().string(from: payload.capturedAt))
        bindText(stmt, 7, payload.requestId)
        bindText(stmt, 8, payload.deviceDetails)
        bindText(stmt, 9, userId)
        return sqlite3_step(stmt) == SQLITE_DONE
    }

    func pending(userId: String?) -> [QueueItem] {
        let sql = """
        SELECT id, action, date, time, lat, lon, created_at, request_id, device_details, retry_count, is_dead_letter, user_id
        FROM attendance_queue
        WHERE is_synced = 0 AND is_dead_letter = 0 AND (user_id = ? OR (? IS NULL AND user_id IS NULL))
        ORDER BY id ASC;
        """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(stmt) }
        bindText(stmt, 1, userId)
        bindText(stmt, 2, userId)
        var items: [QueueItem] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            if let item = rowToItem(stmt) { items.append(item) }
        }
        return items
    }

    func markSynced(id: Int) {
        exec("UPDATE attendance_queue SET is_synced = 1 WHERE id = \(id);")
    }

    func recordFailure(id: Int) -> Int {
        exec("UPDATE attendance_queue SET retry_count = retry_count + 1 WHERE id = \(id);")
        return pending(userId: nil).first(where: { $0.id == id })?.retryCount
            ?? queryRetryCount(id: id)
    }

    func markDeadLetter(id: Int) {
        exec("UPDATE attendance_queue SET is_dead_letter = 1 WHERE id = \(id);")
    }

    /// Flutter `retryDeadLetter` — same user, still dead-lettered.
    @discardableResult
    func retryDeadLetter(id: Int, userId: String) -> Bool {
        let sql = """
        UPDATE attendance_queue
        SET is_dead_letter = 0, retry_count = 0
        WHERE id = ? AND user_id = ? AND is_dead_letter = 1;
        """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return false }
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_int(stmt, 1, Int32(id))
        bindText(stmt, 2, userId)
        guard sqlite3_step(stmt) == SQLITE_DONE else { return false }
        return sqlite3_changes(db) > 0
    }

    func clearAll() {
        exec("DELETE FROM attendance_queue;")
    }

    func deadLetterCount(userId: String?) -> Int {
        let sql = """
        SELECT COUNT(*) FROM attendance_queue
        WHERE is_dead_letter = 1 AND (user_id = ? OR (? IS NULL AND user_id IS NULL));
        """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return 0 }
        defer { sqlite3_finalize(stmt) }
        bindText(stmt, 1, userId)
        bindText(stmt, 2, userId)
        if sqlite3_step(stmt) == SQLITE_ROW {
            return Int(sqlite3_column_int(stmt, 0))
        }
        return 0
    }

    private func queryRetryCount(id: Int) -> Int {
        var stmt: OpaquePointer?
        let sql = "SELECT retry_count FROM attendance_queue WHERE id = \(id);"
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return 1 }
        defer { sqlite3_finalize(stmt) }
        if sqlite3_step(stmt) == SQLITE_ROW {
            return Int(sqlite3_column_int(stmt, 0))
        }
        return 1
    }

    private func rowToItem(_ stmt: OpaquePointer?) -> QueueItem? {
        guard let stmt else { return nil }
        let id = Int(sqlite3_column_int(stmt, 0))
        let action = String(cString: sqlite3_column_text(stmt, 1))
        let created = String(cString: sqlite3_column_text(stmt, 6))
        let requestId = String(cString: sqlite3_column_text(stmt, 7))
        let device = sqlite3_column_text(stmt, 8).map { String(cString: $0) } ?? "unknown"
        let retry = Int(sqlite3_column_int(stmt, 9))
        let dead = sqlite3_column_int(stmt, 10) == 1
        let userId = sqlite3_column_text(stmt, 11).map { String(cString: $0) } ?? ""
        let lat = sqlite3_column_type(stmt, 4) == SQLITE_NULL ? nil : sqlite3_column_double(stmt, 4)
        let lon = sqlite3_column_type(stmt, 5) == SQLITE_NULL ? nil : sqlite3_column_double(stmt, 5)
        let captured = ISO8601DateFormatter().date(from: created) ?? Date()
        let payload = AttendancePayload(
            action: action,
            capturedAt: captured,
            lat: lat,
            lon: lon,
            requestId: requestId,
            deviceDetails: device
        )
        return QueueItem(id: id, payload: payload, retryCount: retry, isDeadLetter: dead, userId: userId)
    }

    private func exec(_ sql: String) {
        var err: UnsafeMutablePointer<CChar>?
        sqlite3_exec(db, sql, nil, nil, &err)
        if err != nil { sqlite3_free(err) }
    }

    private func bindText(_ stmt: OpaquePointer?, _ index: Int32, _ value: String?) {
        if let value {
            sqlite3_bind_text(stmt, index, value, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
        } else {
            sqlite3_bind_null(stmt, index)
        }
    }
}
