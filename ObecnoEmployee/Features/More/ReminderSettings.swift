import Foundation
import UserNotifications

/// Flutter `ReminderType`.
enum ReminderType: String, CaseIterable, Codable, Identifiable {
    case enterLocation
    case leaveLocation
    case checkIn
    case checkInMissed
    case checkOut
    case checkOutMissed
    case breakTime
    case breakTimeEnded
    case longerBreak
    case veryLongAttendance
    case smartAttendance

    var id: String { rawValue }

    var storageKey: String {
        switch self {
        case .enterLocation: return "enter_location"
        case .leaveLocation: return "leave_location"
        case .checkIn: return "check_in"
        case .checkInMissed: return "check_in_missed"
        case .checkOut: return "check_out"
        case .checkOutMissed: return "check_out_missed"
        case .breakTime: return "break_time"
        case .breakTimeEnded: return "break_time_ended"
        case .longerBreak: return "longer_break"
        case .veryLongAttendance: return "very_long_attendance"
        case .smartAttendance: return "smart_attendance"
        }
    }

    var canPickTime: Bool {
        switch self {
        case .checkIn, .checkInMissed, .checkOut, .checkOutMissed, .breakTime, .breakTimeEnded:
            return true
        default:
            return false
        }
    }

    var canPickDuration: Bool {
        switch self {
        case .longerBreak, .veryLongAttendance: return true
        default: return false
        }
    }

    /// Defaults ON except enter/leave/smart (Flutter ReminderSettingsProvider).
    var defaultEnabled: Bool {
        switch self {
        case .enterLocation, .leaveLocation, .smartAttendance: return false
        default: return true
        }
    }
}

/// Flutter `ReminderLog` — shown on attendance timeline rows.
struct ReminderLog: Identifiable, Codable, Equatable {
    var id: String
    var type: String
    var firedAt: Date
    var title: String
    var message: String

    var timelineLabel: String {
        switch type {
        case "enterLocation": return "Enter office/location"
        case "leaveLocation": return "Leave office/location"
        case "checkIn": return "Check In"
        case "checkInMissed": return "Check In Missed"
        case "checkOut": return "Check Out"
        case "checkOutMissed": return "Check Out Missed"
        case "breakTime": return "Break time"
        case "breakTimeEnded": return "Break time ended"
        case "longerBreak": return "Longer break"
        case "smartAttendance": return "Smart Attendance"
        case "veryLongAttendance": return "Long attendance"
        default: return title.isEmpty ? type : title
        }
    }

    var paddedTime: String {
        let cal = Calendar.current
        let hour24 = cal.component(.hour, from: firedAt)
        let minute = cal.component(.minute, from: firedAt)
        let hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12
        let ampm = hour24 >= 12 ? "PM" : "AM"
        return String(format: "%02d:%02d %@", hour12, minute, ampm)
    }
}

@MainActor
@Observable
final class ReminderSettingsViewModel {
    private let defaults = UserDefaults.standard
    private let logsKey = "reminder_logs_v1"
    private let enabledPrefix = "reminder_enabled_"
    private let timeHourPrefix = "reminder_time_hour_"
    private let timeMinutePrefix = "reminder_time_minute_"
    private let durationPrefix = "reminder_duration_min_"

    /// Flutter-compatible aliases used by existing call sites.
    var checkInEnabled: Bool {
        get { isEnabled(.checkIn) }
        set { setEnabled(.checkIn, newValue) }
    }
    var checkOutEnabled: Bool {
        get { isEnabled(.checkOut) }
        set { setEnabled(.checkOut, newValue) }
    }
    var checkInTime: Date {
        get { reminderTime(for: .checkIn) }
        set { setReminderTime(.checkIn, newValue) }
    }
    var checkOutTime: Date {
        get { reminderTime(for: .checkOut) }
        set { setReminderTime(.checkOut, newValue) }
    }

    private(set) var enabled: [ReminderType: Bool] = [:]
    private(set) var times: [ReminderType: Date] = [:]
    private(set) var durations: [ReminderType: Int] = [:]
    private(set) var logs: [ReminderLog] = []
    /// Latest punches used for punch-aware OS scheduling (Flutter plan).
    private var scheduleEvents: [ClockEvent] = []
    private var scheduleBreakStartedAt: Date?
    private var boundUserId: String?
    private let sqlite = ReminderOfflineStore.shared

    init() {
        for type in ReminderType.allCases {
            let key = enabledPrefix + type.storageKey
            if defaults.object(forKey: key) == nil {
                enabled[type] = type.defaultEnabled
            } else {
                enabled[type] = defaults.bool(forKey: key)
            }
            times[type] = loadTime(for: type)
            durations[type] = loadDuration(for: type)
        }
        // Migrate legacy keys.
        migrateLegacyKeysIfNeeded()
        logs = Self.loadLogs(from: defaults)
        if let userId = AppPreferences.shared.sessionUserId {
            bind(userId: userId)
        }
        NotificationCenter.default.addObserver(
            forName: .obecnoReminderDelivered,
            object: nil,
            queue: .main
        ) { [weak self] note in
            Task { @MainActor in
                self?.handleDeliveredNotification(note)
            }
        }
    }

    func bind(userId: String?) {
        boundUserId = userId
        guard let userId, !userId.isEmpty else { return }
        let stored = sqlite.loadSettings(userId: userId)
        if stored.isEmpty {
            migrateUnscopedSettings(into: userId)
        } else {
            for type in ReminderType.allCases {
                if let row = stored[type.storageKey] {
                    enabled[type] = row.enabled
                    if row.remindMinutes > 0 {
                        durations[type] = row.remindMinutes
                    }
                }
            }
        }
        let sqliteLogs = sqlite.loadLogs(userId: userId)
        if !sqliteLogs.isEmpty {
            let iso = ISO8601DateFormatter()
            logs = sqliteLogs.compactMap { row in
                guard let fired = iso.date(from: row.firedAt) else { return nil }
                return ReminderLog(
                    id: "\(row.type)-\(row.firedAt)",
                    type: row.type,
                    firedAt: fired,
                    title: row.title,
                    message: row.message
                )
            }
        }
    }

    func isEnabled(_ type: ReminderType) -> Bool { enabled[type] ?? type.defaultEnabled }

    func setEnabled(_ type: ReminderType, _ value: Bool) {
        enabled[type] = value
        defaults.set(value, forKey: enabledPrefix + type.storageKey)
        persistSetting(type)
        persistAndSchedule()
    }

    func reminderTime(for type: ReminderType) -> Date {
        times[type] ?? defaultTime(for: type)
    }

    func setReminderTime(_ type: ReminderType, _ date: Date) {
        times[type] = date
        let cal = Calendar.current
        defaults.set(cal.component(.hour, from: date), forKey: timeHourPrefix + type.storageKey)
        defaults.set(cal.component(.minute, from: date), forKey: timeMinutePrefix + type.storageKey)
        persistSetting(type)
        persistAndSchedule()
    }

    func durationMinutes(for type: ReminderType) -> Int {
        durations[type] ?? defaultDuration(for: type)
    }

    func defaultTime(for type: ReminderType) -> Date {
        let cal = Calendar.current
        var comps = DateComponents()
        switch type {
        case .checkIn: comps.hour = 9; comps.minute = 0
        case .checkInMissed: comps.hour = 9; comps.minute = 5
        case .checkOut: comps.hour = 18; comps.minute = 0
        case .checkOutMissed: comps.hour = 18; comps.minute = 5
        case .breakTime: comps.hour = 13; comps.minute = 25
        case .breakTimeEnded: comps.hour = 14; comps.minute = 30
        default: comps.hour = 9; comps.minute = 0
        }
        return cal.date(from: comps) ?? Date()
    }

    func defaultDuration(for type: ReminderType) -> Int {
        switch type {
        case .longerBreak: return 60
        case .veryLongAttendance: return ReminderCopy.defaultLongAttendanceMinutes
        default: return 60
        }
    }

    func setDuration(_ type: ReminderType, minutes: Int) {
        let snapped = ReminderCopy.snapDuration(minutes)
        durations[type] = snapped
        defaults.set(snapped, forKey: durationPrefix + type.storageKey)
        persistSetting(type)
        persistAndSchedule()
    }

    func timeLabel(for type: ReminderType) -> String {
        AttendanceFormatters.time12.string(from: reminderTime(for: type))
    }

    func durationLabel(for type: ReminderType) -> String {
        ReminderCopy.durationPhrase(durationMinutes(for: type))
    }

    var longAttendanceCaption: String {
        let phrase = ReminderCopy.durationPhrase(durationMinutes(for: .veryLongAttendance))
        return "You'll get a reminder if you've checked in for \(phrase) without checking out."
    }

    func persistAndSchedule() {
        Task { await scheduleNotifications() }
    }

    /// Flutter logout: cancel reminder notifications and drop this session's logs.
    /// Reminder settings stay on device.
    func clearLogsAndCancelNotifications() async {
        logs = []
        defaults.removeObject(forKey: logsKey)
        sqlite.clearRuntimeKeepingSettings()
        scheduleEvents = []
        scheduleBreakStartedAt = nil
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        let stale = pending
            .map(\.identifier)
            .filter { $0.hasPrefix("reminder_") || $0.hasPrefix("obecno_rem_") }
        center.removePendingNotificationRequests(withIdentifiers: stale)
        center.removeDeliveredNotifications(withIdentifiers: stale)
    }

    /// Flutter: rebuild one-shot schedule after every punch / break.
    func reschedule(events: [ClockEvent], breakStartedAt: Date?) {
        scheduleEvents = events
        scheduleBreakStartedAt = breakStartedAt
        persistAndSchedule()
    }

    func requestPermission() async -> Bool {
        do {
            return try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    func logs(for day: Date) -> [ReminderLog] {
        logs.filter { Calendar.current.isDate($0.firedAt, inSameDayAs: day) }
            .sorted { $0.firedAt < $1.firedAt }
    }

    /// Flutter `syncForDay` — materialize fired clock reminders onto the timeline.
    @discardableResult
    func syncForDay(day: Date, events: [ClockEvent], locationName: String? = nil) -> [ReminderLog] {
        _ = locationName
        let now = Date()
        let hasCheckIn = events.contains { $0.action == AttendanceAction.checkIn }
        let hasCheckOut = events.contains { $0.action == AttendanceAction.checkOut }

        if isEnabled(.checkIn) {
            let fired = combine(day: day, time: reminderTime(for: .checkIn))
            if fired <= now {
                let type: ReminderType = hasCheckIn ? .checkIn : .checkInMissed
                recordIfNeeded(
                    id: "checkIn-\(dayKey(day))",
                    type: type.rawValue,
                    firedAt: fired,
                    title: ReminderCopy.title(type),
                    message: ReminderCopy.message(type)
                )
            }
        }
        if isEnabled(.checkInMissed), !hasCheckIn {
            let fired = combine(day: day, time: reminderTime(for: .checkInMissed))
            if fired <= now {
                recordIfNeeded(
                    id: "checkInMissed-\(dayKey(day))",
                    type: ReminderType.checkInMissed.rawValue,
                    firedAt: fired,
                    title: ReminderCopy.title(.checkInMissed),
                    message: ReminderCopy.message(.checkInMissed)
                )
            }
        }
        if isEnabled(.checkOut) {
            let fired = combine(day: day, time: reminderTime(for: .checkOut))
            if fired <= now {
                let type: ReminderType = hasCheckOut
                    ? .checkOut
                    : (hasCheckIn ? .checkOutMissed : .checkOut)
                recordIfNeeded(
                    id: "checkOut-\(dayKey(day))",
                    type: type.rawValue,
                    firedAt: fired,
                    title: ReminderCopy.title(type),
                    message: ReminderCopy.message(type)
                )
            }
        }
        if isEnabled(.checkOutMissed), hasCheckIn, !hasCheckOut {
            let fired = combine(day: day, time: reminderTime(for: .checkOutMissed))
            if fired <= now {
                recordIfNeeded(
                    id: "checkOutMissed-\(dayKey(day))",
                    type: ReminderType.checkOutMissed.rawValue,
                    firedAt: fired,
                    title: ReminderCopy.title(.checkOutMissed),
                    message: ReminderCopy.message(.checkOutMissed)
                )
            }
        }
        if isEnabled(.breakTime) {
            let fired = combine(day: day, time: reminderTime(for: .breakTime))
            if fired <= now {
                recordIfNeeded(
                    id: "breakTime-\(dayKey(day))",
                    type: ReminderType.breakTime.rawValue,
                    firedAt: fired,
                    title: ReminderCopy.title(.breakTime),
                    message: ReminderCopy.message(.breakTime)
                )
            }
        }
        if isEnabled(.breakTimeEnded) {
            let fired = combine(day: day, time: reminderTime(for: .breakTimeEnded))
            if fired <= now {
                recordIfNeeded(
                    id: "breakTimeEnded-\(dayKey(day))",
                    type: ReminderType.breakTimeEnded.rawValue,
                    firedAt: fired,
                    title: ReminderCopy.title(.breakTimeEnded),
                    message: ReminderCopy.message(.breakTimeEnded)
                )
            }
        }
        Task { await scheduleNotifications() }
        return logs(for: day)
    }

    func recordDelivery(
        id: String,
        type: String,
        title: String,
        message: String,
        firedAt: Date = Date()
    ) {
        recordIfNeeded(id: id, type: type, firedAt: firedAt, title: title, message: message)
    }

    // MARK: - Private

    private func migrateLegacyKeysIfNeeded() {
        if defaults.object(forKey: "reminder_checkin_enabled") != nil {
            enabled[.checkIn] = defaults.bool(forKey: "reminder_checkin_enabled")
            defaults.set(enabled[.checkIn]!, forKey: enabledPrefix + ReminderType.checkIn.storageKey)
        }
        if defaults.object(forKey: "reminder_checkout_enabled") != nil {
            enabled[.checkOut] = defaults.bool(forKey: "reminder_checkout_enabled")
            defaults.set(enabled[.checkOut]!, forKey: enabledPrefix + ReminderType.checkOut.storageKey)
        }
        let cal = Calendar.current
        if let h = defaults.object(forKey: "reminder_checkin_hour") as? Int,
           let m = defaults.object(forKey: "reminder_checkin_minute") as? Int {
            var c = DateComponents(); c.hour = h; c.minute = m
            if let d = cal.date(from: c) { times[.checkIn] = d }
        }
        if let h = defaults.object(forKey: "reminder_checkout_hour") as? Int,
           let m = defaults.object(forKey: "reminder_checkout_minute") as? Int {
            var c = DateComponents(); c.hour = h; c.minute = m
            if let d = cal.date(from: c) { times[.checkOut] = d }
        }
    }

    private func loadTime(for type: ReminderType) -> Date {
        let hourKey = timeHourPrefix + type.storageKey
        let minuteKey = timeMinutePrefix + type.storageKey
        guard let hour = defaults.object(forKey: hourKey) as? Int,
              let minute = defaults.object(forKey: minuteKey) as? Int else {
            return defaultTime(for: type)
        }
        var comps = DateComponents()
        comps.hour = hour
        comps.minute = minute
        return Calendar.current.date(from: comps) ?? defaultTime(for: type)
    }

    private func loadDuration(for type: ReminderType) -> Int {
        let key = durationPrefix + type.storageKey
        if defaults.object(forKey: key) == nil { return defaultDuration(for: type) }
        return defaults.integer(forKey: key)
    }

    private func handleDeliveredNotification(_ note: Notification) {
        let userInfo = note.userInfo ?? [:]
        let id = (userInfo["id"] as? String) ?? UUID().uuidString
        let title = (userInfo["title"] as? String) ?? "Reminder"
        let body = (userInfo["body"] as? String) ?? ""
        let type = (userInfo["type"] as? String) ?? "smartAttendance"
        recordDelivery(id: "\(id)-\(dayKey(Date()))", type: type, title: title, message: body)
    }

    private func recordIfNeeded(
        id: String,
        type: String,
        firedAt: Date,
        title: String,
        message: String
    ) {
        if logs.contains(where: { $0.id == id }) { return }
        logs.append(
            ReminderLog(id: id, type: type, firedAt: firedAt, title: title, message: message)
        )
        persistLogs()
    }

    private func persistLogs() {
        if let data = try? JSONEncoder().encode(logs) {
            defaults.set(data, forKey: logsKey)
        }
        guard let userId = boundUserId, let last = logs.last else { return }
        sqlite.saveLog(
            userId: userId,
            date: dayKey(last.firedAt),
            type: last.type,
            firedAt: ISO8601DateFormatter().string(from: last.firedAt),
            title: last.title,
            message: last.message
        )
    }

    private func persistSetting(_ type: ReminderType) {
        guard let userId = boundUserId else { return }
        sqlite.saveSetting(
            userId: userId,
            type: type.storageKey,
            enabled: isEnabled(type),
            remindMinutes: durationMinutes(for: type)
        )
    }

    private func migrateUnscopedSettings(into userId: String) {
        for type in ReminderType.allCases {
            sqlite.saveSetting(
                userId: userId,
                type: type.storageKey,
                enabled: isEnabled(type),
                remindMinutes: durationMinutes(for: type)
            )
        }
    }

    private static func loadLogs(from defaults: UserDefaults) -> [ReminderLog] {
        guard let data = defaults.data(forKey: "reminder_logs_v1"),
              let decoded = try? JSONDecoder().decode([ReminderLog].self, from: data) else {
            return []
        }
        return decoded
    }

    private func dayKey(_ day: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: day)
    }

    private func combine(day: Date, time: Date) -> Date {
        let cal = Calendar.current
        var comps = cal.dateComponents([.year, .month, .day], from: day)
        comps.hour = cal.component(.hour, from: time)
        comps.minute = cal.component(.minute, from: time)
        comps.second = 0
        return cal.date(from: comps) ?? day
    }

    private func scheduleNotifications() async {
        _ = await requestPermission()
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        let stale = pending
            .map(\.identifier)
            .filter { $0.hasPrefix("reminder_") || $0.hasPrefix("obecno_rem_") }
        center.removePendingNotificationRequests(withIdentifiers: stale)

        let planned = ReminderNotificationPlan.build(
            now: Date(),
            enabled: Dictionary(uniqueKeysWithValues: ReminderType.allCases.map {
                ($0, isEnabled($0))
            }),
            checkInTime: reminderTime(for: .checkIn),
            checkInMissedTime: reminderTime(for: .checkInMissed),
            checkOutTime: reminderTime(for: .checkOut),
            checkOutMissedTime: reminderTime(for: .checkOutMissed),
            breakTime: reminderTime(for: .breakTime),
            breakEndedTime: reminderTime(for: .breakTimeEnded),
            longerBreakMinutes: durationMinutes(for: .longerBreak),
            longAttendanceMinutes: durationMinutes(for: .veryLongAttendance),
            events: scheduleEvents,
            breakStartedAt: scheduleBreakStartedAt
        )

        for item in planned {
            await scheduleOneShot(item)
        }
    }

    private func scheduleOneShot(_ item: ScheduledReminderNotification) async {
        let interval = item.fireAt.timeIntervalSinceNow
        guard interval > 1 else { return }
        let content = UNMutableNotificationContent()
        content.title = item.title
        content.body = item.body
        content.sound = .default
        content.userInfo = [
            "type": item.type.rawValue,
            "id": item.id,
            "payload": item.type.storageKey,
        ]
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        let request = UNNotificationRequest(identifier: item.id, content: content, trigger: trigger)
        try? await UNUserNotificationCenter.current().add(request)
    }

    /// QA helper — fires a banner in `seconds` to verify permission + delivery.
    func scheduleTestNotification(inSeconds seconds: TimeInterval = 5) async {
        _ = await requestPermission()
        let content = UNMutableNotificationContent()
        content.title = "Obecno test reminder"
        content.body = "Notifications and reminders are working."
        content.sound = .default
        content.userInfo = [
            "type": ReminderType.checkIn.rawValue,
            "id": "obecno_rem_test",
            "payload": ReminderType.checkIn.storageKey,
        ]
        let trigger = UNTimeIntervalNotificationTrigger(
            timeInterval: max(2, seconds),
            repeats: false
        )
        let request = UNNotificationRequest(
            identifier: "obecno_rem_test_\(Int(Date().timeIntervalSince1970))",
            content: content,
            trigger: trigger
        )
        try? await UNUserNotificationCenter.current().add(request)
    }

}

/// Flutter `ScheduledReminderNotification`.
struct ScheduledReminderNotification: Equatable {
    var id: String
    var type: ReminderType
    var fireAt: Date
    var title: String
    var body: String
}

/// Flutter `ReminderNotificationPlan` — punch-aware one-shot firings (today + lookahead).
enum ReminderNotificationPlan {
    static let lookaheadDays = 14
    /// Calendar weekday: Sunday = 1 … Saturday = 7.
    static let defaultWorkingWeekdays: Set<Int> = [2, 3, 4, 5, 6]

    static func build(
        now: Date,
        enabled: [ReminderType: Bool],
        checkInTime: Date,
        checkInMissedTime: Date,
        checkOutTime: Date,
        checkOutMissedTime: Date,
        breakTime: Date,
        breakEndedTime: Date,
        longerBreakMinutes: Int,
        longAttendanceMinutes: Int,
        events: [ClockEvent],
        breakStartedAt: Date?,
        workingWeekdays: Set<Int> = defaultWorkingWeekdays
    ) -> [ScheduledReminderNotification] {
        var items: [ScheduledReminderNotification] = []
        let cal = Calendar.current
        let hasCheckIn = events.contains { $0.action == AttendanceAction.checkIn }
        let hasCheckOut = events.contains { $0.action == AttendanceAction.checkOut }
        let firstCheckIn = events.filter { $0.action == AttendanceAction.checkIn }.map(\.at).min()
        let onBreak = breakStartedAt != nil && !hasCheckOut

        func on(_ type: ReminderType) -> Bool { enabled[type] ?? false }
        func combine(_ day: Date, _ time: Date) -> Date {
            var comps = cal.dateComponents([.year, .month, .day], from: day)
            comps.hour = cal.component(.hour, from: time)
            comps.minute = cal.component(.minute, from: time)
            comps.second = 0
            return cal.date(from: comps) ?? day
        }
        func append(_ type: ReminderType, at fireAt: Date, dayOffset: Int = 0) {
            guard fireAt > now.addingTimeInterval(1) else { return }
            items.append(
                ScheduledReminderNotification(
                    id: "obecno_rem_\(type.storageKey)_\(dayOffset)_\(Int(fireAt.timeIntervalSince1970))",
                    type: type,
                    fireAt: fireAt,
                    title: ReminderCopy.title(type),
                    body: ReminderCopy.message(
                        type,
                        longAttendanceMinutes: longAttendanceMinutes
                    )
                )
            )
        }

        // Today stateful reminders.
        let today = cal.startOfDay(for: now)
        if workingWeekdays.contains(cal.component(.weekday, from: today)) {
            if on(.checkIn), !hasCheckIn {
                append(.checkIn, at: combine(today, checkInTime))
            }
            if on(.checkInMissed), !hasCheckIn {
                append(.checkInMissed, at: combine(today, checkInMissedTime))
            }
            if on(.checkOut), hasCheckIn, !hasCheckOut {
                append(.checkOut, at: combine(today, checkOutTime))
            }
            if on(.checkOutMissed), hasCheckIn, !hasCheckOut {
                append(.checkOutMissed, at: combine(today, checkOutMissedTime))
            }
            if on(.breakTime), hasCheckIn, !hasCheckOut {
                append(.breakTime, at: combine(today, breakTime))
            }
            if on(.breakTimeEnded), onBreak || (hasCheckIn && !hasCheckOut) {
                if let breakStartedAt {
                    let ended = max(combine(today, breakEndedTime), breakStartedAt.addingTimeInterval(60 * 60))
                    append(.breakTimeEnded, at: ended)
                    if on(.longerBreak) {
                        append(
                            .longerBreak,
                            at: ended.addingTimeInterval(TimeInterval(longerBreakMinutes * 60))
                        )
                    }
                } else {
                    append(.breakTimeEnded, at: combine(today, breakEndedTime))
                }
            }
            if on(.veryLongAttendance), hasCheckIn, !hasCheckOut, let firstCheckIn {
                append(
                    .veryLongAttendance,
                    at: firstCheckIn.addingTimeInterval(TimeInterval(longAttendanceMinutes * 60))
                )
            }
        }

        // Lookahead: check-in / missed only (Flutter 14-day).
        for offset in 1...lookaheadDays {
            guard let day = cal.date(byAdding: .day, value: offset, to: today) else { continue }
            guard workingWeekdays.contains(cal.component(.weekday, from: day)) else { continue }
            if on(.checkIn) {
                append(.checkIn, at: combine(day, checkInTime), dayOffset: offset)
            }
            if on(.checkInMissed) {
                append(.checkInMissed, at: combine(day, checkInMissedTime), dayOffset: offset)
            }
        }

        return items.sorted { $0.fireAt < $1.fireAt }
    }
}

extension Notification.Name {
    static let obecnoReminderDelivered = Notification.Name("obecnoReminderDelivered")
}

/// Flutter `ReminderCopy` — titles, bodies, duration options / phrases.
enum ReminderCopy {
    static let defaultLongAttendanceHours = 12
    static let defaultLongAttendanceMinutes = defaultLongAttendanceHours * 60
    static let minuteSteps = [5, 10, 20, 30, 40, 50]
    static let minHours = 1
    static let maxHours = 24

    static var durationOptionsInMinutes: [Int] {
        minuteSteps + (minHours...maxHours).map { $0 * 60 }
    }

    static func durationMinutes(_ hoursOrMinutes: Int) -> Int {
        if hoursOrMinutes <= 0 { return defaultLongAttendanceMinutes }
        if durationOptionsInMinutes.contains(hoursOrMinutes) { return hoursOrMinutes }
        if hoursOrMinutes <= maxHours { return hoursOrMinutes * 60 }
        return defaultLongAttendanceMinutes
    }

    static func snapDuration(_ hoursOrMinutes: Int) -> Int {
        let minutes = durationMinutes(hoursOrMinutes)
        return durationOptionsInMinutes.min(by: {
            abs($0 - minutes) < abs($1 - minutes)
        }) ?? defaultLongAttendanceMinutes
    }

    static func durationPhrase(_ hoursOrMinutes: Int) -> String {
        let minutes = durationMinutes(hoursOrMinutes)
        if minutes < 60 {
            return minutes == 1 ? "1 minute" : "\(minutes) minutes"
        }
        let hours = minutes / 60
        return hours == 1 ? "1 hour" : "\(hours) hours"
    }

    static let smartAttendanceTitle = "Smart Attendance"

    static func enterPleaseCheckIn(_ locationName: String) -> String {
        "Please check in you are inside \(smartPlace(locationName))"
    }

    static func enterCheckedIn(_ locationName: String) -> String {
        "You are checked in \(smartPlace(locationName))"
    }

    static func leavePleaseCheckOut(_ locationName: String) -> String {
        "Please check out you are outside of \(smartPlace(locationName))"
    }

    static func leaveCheckedOut(_ locationName: String) -> String {
        "You are check out of \(smartPlace(locationName))"
    }

    static func premisesBody(inside: Bool, checkedIn: Bool, locationName: String) -> String {
        if inside {
            return checkedIn ? enterCheckedIn(locationName) : enterPleaseCheckIn(locationName)
        }
        return checkedIn ? leavePleaseCheckOut(locationName) : leaveCheckedOut(locationName)
    }

    private static func smartPlace(_ locationName: String) -> String {
        let t = locationName.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? "work" : t
    }

    static func title(_ type: ReminderType) -> String {
        switch type {
        case .enterLocation, .leaveLocation, .smartAttendance:
            return smartAttendanceTitle
        case .checkIn: return "Time to check in"
        case .checkInMissed: return "Missed your check-in?"
        case .checkOut: return "Time to check out"
        case .checkOutMissed: return "Still checked in?"
        case .breakTime: return "Break coming up"
        case .breakTimeEnded: return "Break time is over"
        case .longerBreak: return "Break ending soon"
        case .veryLongAttendance: return "Still working?"
        }
    }

    static func message(
        _ type: ReminderType,
        longAttendanceMinutes: Int = defaultLongAttendanceMinutes
    ) -> String {
        switch type {
        case .enterLocation:
            return "Please check in you are inside work"
        case .leaveLocation:
            return "Please check out you are outside of work"
        case .smartAttendance:
            return "Smart Attendance is on."
        case .checkIn:
            return "Ready to start your day?"
        case .checkInMissed:
            return "Check in now if you've started work."
        case .checkOut:
            return "Wrapping up for today?"
        case .checkOutMissed:
            return "Check out if you've finished work."
        case .breakTime:
            return "Your break starts in 5 minutes."
        case .breakTimeEnded:
            return "Ready to get back to work?"
        case .longerBreak:
            return "Back to work in 10 minutes."
        case .veryLongAttendance:
            return "You've been checked in for \(durationPhrase(longAttendanceMinutes))."
        }
    }
}
