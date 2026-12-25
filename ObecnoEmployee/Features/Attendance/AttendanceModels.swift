import Foundation

enum DayClassification: String, Codable, Equatable {
    case present
    case absent
    case leave
    case holiday
    case weekend
    case partial
    case unknown
}

enum AttendanceSummaryFilter: Equatable {
    case workingDays
    case absentOrLeaves
    case lateCheckIn
    case lateCheckOut
}

struct MonthSummary: Equatable {
    var workingDays: Int
    var totalDays: Int
    var absentOrLeaves: Int
    var lateCheckIns: Int
    var lateCheckOuts: Int

    /// Flutter `AttendanceMonthListFilter` shift defaults (9:15–18:00, 0 grace).
    static var shiftStartHour = 9
    static var shiftStartMinute = 15
    static var shiftEndHour = 18
    static var shiftEndMinute = 0
    static var graceMinutes = 0

    static func from(days: [AttendanceDay]) -> MonthSummary {
        var working = 0
        var absentLeave = 0
        var lateIn = 0
        var lateOut = 0
        var total = 0
        for day in days {
            switch day.classification {
            case .weekend, .holiday:
                continue
            case .leave, .absent:
                total += 1
                absentLeave += 1
            case .present, .partial:
                total += 1
                working += 1
                if clockIsLateIn(day.checkIn) { lateIn += 1 }
                if clockIsEarlyOut(day.checkOut) { lateOut += 1 }
            case .unknown:
                total += 1
            }
        }
        return MonthSummary(
            workingDays: working,
            totalDays: max(total, working + absentLeave),
            absentOrLeaves: absentLeave,
            lateCheckIns: lateIn,
            lateCheckOuts: lateOut
        )
    }

    /// Flutter `AttendanceMonthListFilter.clockIsLateIn`.
    static func clockIsLateIn(_ raw: String?) -> Bool {
        guard let parts = parseClock(raw) else { return false }
        let punched = parts.hour * 60 + parts.minute
        let start = shiftStartHour * 60 + shiftStartMinute
        let end = shiftEndHour * 60 + shiftEndMinute
        let limit = start + graceMinutes
        if end <= start && punched <= end { return true }
        return punched > limit
    }

    /// Flutter `AttendanceMonthListFilter.clockIsEarlyOut` (UI label: Late Check-out).
    static func clockIsEarlyOut(_ raw: String?) -> Bool {
        guard let parts = parseClock(raw) else { return false }
        let punched = parts.hour * 60 + parts.minute
        let start = shiftStartHour * 60 + shiftStartMinute
        let end = shiftEndHour * 60 + shiftEndMinute
        if end <= start {
            let punchAdj = punched >= start ? punched : punched + 1440
            return punchAdj < end + 1440
        }
        return punched < end
    }

    private static func parseClock(_ raw: String?) -> (hour: Int, minute: Int)? {
        parseClockPublic(raw)
    }

    /// Shared by Attendance edit seeding (AddAttendanceSheet initials).
    static func parseClockPublic(_ raw: String?) -> (hour: Int, minute: Int)? {
        guard var text = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty,
              text != "--",
              !text.contains("--") else { return nil }
        let upper = text.uppercased()
        let isPM = upper.contains("PM")
        let isAM = upper.contains("AM")
        text = text
            .replacingOccurrences(of: "AM", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: "PM", with: "", options: .caseInsensitive)
            .trimmingCharacters(in: .whitespaces)
        let chunks = text.split(separator: ":")
        guard chunks.count >= 2,
              var hour = Int(chunks[0]),
              let minute = Int(chunks[1].prefix(2)) else { return nil }
        if isPM, hour < 12 { hour += 12 }
        if isAM, hour == 12 { hour = 0 }
        return (hour, minute)
    }
}

struct AttendanceDay: Identifiable, Equatable, Codable {
    /// Unique list identity — weekend banners share a calendar `date` with activity rows.
    var id: String {
        if classification == .weekend, let note, note.hasPrefix("Weekend") {
            return "weekend-banner-\(date)-\(note)"
        }
        return date
    }
    var date: String
    var classification: DayClassification
    var checkIn: String?
    var checkOut: String?
    /// Flutter `checkInLocations` / `checkOutLocations` — raw name or `"lat,lon"`.
    var checkInLocation: String?
    var checkOutLocation: String?
    var workedMinutes: Int?
    var leaveType: String?
    var note: String?
    /// Flutter `attendance_days.record_id` / `is_edited` / `total_break_duration`.
    var recordId: Int? = nil
    var isEdited: Bool? = nil
    var totalBreakSeconds: Int? = nil
    /// Full punch list used only for offline SQLite event rows.
    var cachedEvents: [AttendanceCachedEvent]? = nil
}

struct AttendanceMonthCache: Codable {
    var yearMonth: String
    var days: [AttendanceDay]
    var fetchedAt: Date
}

struct AttendanceEditRequest: Identifiable, Codable, Equatable {
    var id: String
    var date: String
    var reason: String
    var requestedAt: Date
    var status: String
}

enum DayClassificationEngine {
    static func classify(day: AttendanceDay, isWeekend: Bool) -> DayClassification {
        if day.classification == .leave || day.leaveType != nil { return .leave }
        if day.classification == .holiday { return .holiday }
        if isWeekend { return .weekend }
        if day.checkIn != nil && day.checkOut != nil { return .present }
        if day.checkIn != nil || day.checkOut != nil { return .partial }
        if day.classification != .unknown { return day.classification }
        return .absent
    }
}

/// Flutter `AttendanceListGrouping.groupConsecutiveWeekends`.
enum AttendanceListGrouping {
    private static let months = [
        "Jan", "Feb", "Mar", "Apr", "May", "Jun",
        "Jul", "Aug", "Sep", "Oct", "Nov", "Dec",
    ]

    /// Ascending → grouped → newest-first (Flutter list order).
    static func groupConsecutiveWeekends(_ ascending: [AttendanceDay]) -> [AttendanceDay] {
        var result: [AttendanceDay] = []
        var run: [AttendanceDay] = []

        func flush() {
            guard !run.isEmpty else { return }
            let start = run.first!.date
            let end = run.last!.date
            for record in run {
                let hasPunch = record.checkIn != nil || record.checkOut != nil
                if record.classification == .leave || hasPunch {
                    result.append(record)
                }
            }
            result.append(
                AttendanceDay(
                    date: end,
                    classification: .weekend,
                    note: "Weekend, \(formatDate(start)) - \(formatDate(end))"
                )
            )
            run = []
        }

        for record in ascending {
            if isWeekendContext(record) {
                run.append(record)
            } else {
                flush()
                result.append(record)
            }
        }
        flush()
        return result.reversed()
    }

    static func isWeekendContext(_ day: AttendanceDay) -> Bool {
        if day.classification == .leave { return false }
        if day.classification == .weekend { return true }
        guard let date = AttendanceFormatters.parseISODate(day.date) else { return false }
        let weekday = Calendar.current.component(.weekday, from: date)
        return weekday == 1 || weekday == 7
    }

    private static func formatDate(_ iso: String) -> String {
        guard let date = AttendanceFormatters.parseISODate(iso) else { return iso }
        let cal = Calendar.current
        let d = cal.component(.day, from: date)
        let m = cal.component(.month, from: date)
        let y = cal.component(.year, from: date)
        let month = months[max(0, min(11, m - 1))]
        return "\(d) \(month) \(y)"
    }
}
