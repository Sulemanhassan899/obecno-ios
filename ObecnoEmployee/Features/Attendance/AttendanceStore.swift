import Foundation

actor AttendanceOfflineStore {
    static let shared = AttendanceOfflineStore()
    private let defaults = UserDefaults.standard
    private let history = AttendanceHistoryStore.shared

    private func key(_ userId: String, yearMonth: String) -> String {
        "attendance_month_\(userId)_\(yearMonth)"
    }

    func load(userId: String, yearMonth: String) -> AttendanceMonthCache? {
        if let cached = try? history.loadMonth(userId: userId, yearMonth: yearMonth) {
            return cached
        }
        // One-time migrate the previous UserDefaults month blob into SQLite.
        guard let data = defaults.data(forKey: key(userId, yearMonth: yearMonth)),
              let decoded = try? JSONDecoder().decode(AttendanceMonthCache.self, from: data)
        else { return nil }
        try? history.saveMonth(userId: userId, yearMonth: yearMonth, days: decoded.days)
        defaults.removeObject(forKey: key(userId, yearMonth: yearMonth))
        return decoded
    }

    func save(_ cache: AttendanceMonthCache, userId: String) {
        try? history.saveMonth(userId: userId, yearMonth: cache.yearMonth, days: cache.days)
    }
}

@MainActor
@Observable
final class AttendanceViewModel {
    private let client: APIClient
    private let store: AttendanceOfflineStore
    private let prefs: AppPreferences

    private(set) var yearMonth: String
    private(set) var days: [AttendanceDay] = []
    private(set) var isLoading = false
    private(set) var errorMessage: String?
    var selectedDay: AttendanceDay?
    private(set) var editRequests: [AttendanceEditRequest] = []
    var summaryFilter: AttendanceSummaryFilter?

    var monthDate: Date {
        let parts = yearMonth.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 2 else { return Date() }
        var comps = DateComponents()
        comps.year = parts[0]
        comps.month = parts[1]
        comps.day = 1
        return Calendar.current.date(from: comps) ?? Date()
    }

    var canGoNext: Bool {
        let now = Self.yearMonthString(from: Date())
        return yearMonth < now
    }

    /// Flutter `canGoPrevious` — clamp at joining month when known.
    var joiningYearMonth: String?
    /// Full joining day (`yyyy-MM-dd`) for Flutter `_fillMissingDays` clamp.
    var joiningDateISO: String?
    var canGoPrevious: Bool {
        guard let joiningYearMonth else { return true }
        return yearMonth > joiningYearMonth
    }

    var monthSummary: MonthSummary {
        MonthSummary.from(days: days)
    }

    var displayDays: [AttendanceDay] {
        let ascending = days.sorted { $0.date < $1.date }
        guard let filter = summaryFilter else {
            // Flutter: group consecutive weekends, then newest-first.
            return AttendanceListGrouping.groupConsecutiveWeekends(ascending)
        }
        let matched = ascending.filter { day in
            switch filter {
            case .workingDays:
                return day.classification == .present || day.classification == .partial
            case .absentOrLeaves:
                return day.classification == .absent || day.classification == .leave
            case .lateCheckIn:
                return (day.classification == .present || day.classification == .partial)
                    && MonthSummary.clockIsLateIn(day.checkIn)
            case .lateCheckOut:
                return (day.classification == .present || day.classification == .partial)
                    && MonthSummary.clockIsEarlyOut(day.checkOut)
            }
        }
        return matched.sorted { $0.date > $1.date }
    }

    func toggleSummaryFilter(_ filter: AttendanceSummaryFilter) {
        summaryFilter = summaryFilter == filter ? nil : filter
    }

    init(
        client: APIClient = .shared,
        store: AttendanceOfflineStore = .shared,
        prefs: AppPreferences = .shared,
        now: Date = Date()
    ) {
        self.client = client
        self.store = store
        self.prefs = prefs
        self.yearMonth = Self.yearMonthString(from: now)
        loadEditRequests()
    }

    func resetForLogout() {
        days = []
        selectedDay = nil
        errorMessage = nil
        isLoading = false
        editRequests = []
        summaryFilter = nil
        joiningYearMonth = nil
        joiningDateISO = nil
        yearMonth = Self.yearMonthString(from: Date())
        UserDefaults.standard.removeObject(forKey: AppPreferenceKey.attendanceEditRequests)
    }

    func load(userId: String, mergeTodayEvents: [ClockEvent] = []) async {
        // Keep existing rows visible on tab resume — only show loader for a cold empty list.
        let showLoader = days.isEmpty
        if showLoader { isLoading = true }
        errorMessage = nil
        defer { isLoading = false }

        let targetMonth = yearMonth
        // Drop stale rows from another month so the list doesn't flash wrong data.
        if days.contains(where: { !$0.date.hasPrefix(targetMonth) }) {
            days = []
        }

        if let cached = await store.load(userId: userId, yearMonth: targetMonth) {
            days = cached.days
            if Self.isCurrentMonth(targetMonth) {
                mergeToday(mergeTodayEvents)
            }
        }

        let range = Self.monthQueryRange(yearMonth: targetMonth)
        do {
            async let attendanceTask = client.get(
                APIConstants.Endpoints.attendance,
                query: ["date_from": range.from, "date_to": range.to]
            )
            async let calendarTask = client.get(
                APIConstants.Endpoints.attendanceCalendar,
                query: ["month": targetMonth]
            )

            let attendanceJSON = try await attendanceTask
            let calendarJSON = try? await calendarTask

            // Guard against out-of-order responses after a fast month switch.
            guard yearMonth == targetMonth else { return }

            let history = Self.parseHistoryDays(from: attendanceJSON)
            let calendarDays = calendarJSON.map { Self.parseDays(from: $0) } ?? []
            days = Self.buildMonthDays(
                history: history,
                calendarDays: calendarDays,
                yearMonth: targetMonth,
                joiningDateISO: joiningDateISO
            )
            if Self.isCurrentMonth(targetMonth) {
                mergeToday(mergeTodayEvents)
            }
            await store.save(
                AttendanceMonthCache(yearMonth: targetMonth, days: days, fetchedAt: Date()),
                userId: userId
            )
        } catch {
            if days.isEmpty {
                errorMessage = error.localizedDescription
            }
        }
    }

    /// Flutter `EmployeeLeaveDates.overlay` + `DayClassificationEngine` —
    /// approved leave wins over punches/weekend (not pending/rejected).
    func applyLeaveOverlays(_ leaveRequests: [LeaveRequest]) {
        guard !leaveRequests.isEmpty, !days.isEmpty else { return }
        for i in days.indices {
            guard let date = AttendanceFormatters.parseISODate(days[i].date) else { continue }
            let covering = leaveRequests.filter {
                $0.status == .approved && $0.coversDate(date)
            }
            guard let match = covering.first else { continue }
            if days[i].classification == .holiday { continue }
            days[i].classification = .leave
            days[i].leaveType = match.typeName
            if days[i].note == nil || days[i].note?.isEmpty == true {
                days[i].note = match.reason
            }
        }
    }

    func shiftMonth(_ delta: Int) {
        guard let shifted = Calendar.current.date(byAdding: .month, value: delta, to: monthDate) else { return }
        let next = Self.yearMonthString(from: shifted)
        if delta > 0, next > Self.yearMonthString(from: Date()) { return }
        if delta < 0, let joiningYearMonth, next < joiningYearMonth { return }
        yearMonth = next
        days = []
        errorMessage = nil
        summaryFilter = nil
    }

    func setMonth(_ date: Date) {
        let next = Self.yearMonthString(from: date)
        guard next != yearMonth else { return }
        yearMonth = next
        days = []
        errorMessage = nil
        summaryFilter = nil
    }

    func select(_ day: AttendanceDay) {
        selectedDay = day
    }

    func submitEditRequest(date: String, reason: String) {
        let req = AttendanceEditRequest(
            id: UUID().uuidString,
            date: date,
            reason: reason,
            requestedAt: Date(),
            status: "pending"
        )
        editRequests.insert(req, at: 0)
        persistEditRequests()
        Task {
            _ = try? await client.post(
                APIConstants.Endpoints.attendanceEdit,
                body: ["date": date, "reason": reason]
            )
        }
    }

    /// Flutter `AddAttendanceBottomSheet.handleSave` → `submitAttendanceChangeRequests`.
    func submitAttendanceDraft(_ draft: AddAttendanceDraft, isCreating: Bool = false) {
        let date = Self.dayString(from: draft.checkIn)
        let reason = Self.draftReasonLabel(draft, isCreating: isCreating)
        let req = AttendanceEditRequest(
            id: UUID().uuidString,
            date: date,
            reason: reason,
            requestedAt: Date(),
            status: "pending"
        )
        editRequests.insert(req, at: 0)
        persistEditRequests()
        Task {
            await postAttendanceChangeRequest(draft: draft, date: date)
        }
    }

    private func postAttendanceChangeRequest(draft: AddAttendanceDraft, date: String) async {
        let deviceDetails = AttendancePayload(
            action: AttendanceAction.checkIn
        ).deviceDetails
        var lat = 0.0
        var lon = 0.0
        if let point = try? await LocationService.shared.currentPoint() {
            lat = point.lat
            lon = point.lon
        }

        var snapshot = await loadPunchSnapshot(date: date)
        let needed: [(action: String, hms: String)] = [
            ("checkin", "00:00:00"),
            ("breakout", "00:01:00"),
            ("breakin", "00:02:00"),
            ("checkout", "00:03:00"),
        ]
        let wantBreak = draft.breakStart != nil && draft.breakEnd != nil
        for item in needed {
            let have: Bool = {
                switch item.action {
                case "checkout": return snapshot.checkOutId != nil
                case "breakout": return snapshot.breakStartId != nil || !wantBreak
                case "breakin": return snapshot.breakEndId != nil || !wantBreak
                default: return snapshot.checkInId != nil
                }
            }()
            if have { continue }
            if item.action.hasPrefix("break"), !wantBreak { continue }
            _ = try? await client.post(
                APIConstants.Endpoints.attendance,
                body: [
                    "action": item.action,
                    "datetime": "\(date) \(item.hms)",
                    "date": date,
                    "device_details": deviceDetails,
                    "lat": lat,
                    "lon": lon,
                ]
            )
            snapshot = await loadPunchSnapshot(date: date)
        }

        var changes: [[String: Any]] = []
        var changeRequests: [[String: Any]] = []

        func appendChange(
            detailId: String?,
            type: String,
            oldHms: String?,
            newDate: Date
        ) {
            let newHms = Self.hms(from: newDate)
            let old = AttendanceChangePayload.asHms(oldHms ?? "00:00:00")
            if let id = detailId, let parsed = Int(id) {
                changes.append([
                    "attendancedetail_id": parsed,
                    "old_value": old,
                    "new_value": newHms,
                ])
                changeRequests.append([
                    "attendance_detail_id": parsed,
                    "type": type,
                    "original_time": old,
                    "requested_time": newHms,
                ])
            } else {
                changeRequests.append([
                    "type": type,
                    "original_time": old,
                    "requested_time": newHms,
                ])
            }
        }

        appendChange(
            detailId: snapshot.checkInId,
            type: "check in",
            oldHms: snapshot.checkInHms,
            newDate: draft.checkIn
        )
        appendChange(
            detailId: snapshot.checkOutId,
            type: "check out",
            oldHms: snapshot.checkOutHms,
            newDate: draft.checkOut
        )
        if let bs = draft.breakStart {
            appendChange(
                detailId: snapshot.breakStartId,
                type: "break out",
                oldHms: snapshot.breakStartHms,
                newDate: bs
            )
        }
        if let be = draft.breakEnd {
            appendChange(
                detailId: snapshot.breakEndId,
                type: "break in",
                oldHms: snapshot.breakEndHms,
                newDate: be
            )
        }

        var body: [String: Any] = [
            "date": date,
            "device_details": deviceDetails,
            "lat": lat,
            "lon": lon,
            "changes": changes,
            "change_requests": changeRequests,
        ]
        if let attendanceId = snapshot.attendanceId {
            body["id"] = attendanceId
            body["attendance_id"] = attendanceId
        }
        _ = try? await client.post(APIConstants.Endpoints.attendanceEdit, body: body)
    }

    private struct PunchSnapshot {
        var attendanceId: Int?
        var checkInId: String?
        var checkOutId: String?
        var breakStartId: String?
        var breakEndId: String?
        var checkInHms: String?
        var checkOutHms: String?
        var breakStartHms: String?
        var breakEndHms: String?
    }

    private func loadPunchSnapshot(date: String) async -> PunchSnapshot {
        guard let json = try? await client.get(
            APIConstants.Endpoints.attendanceDetails,
            query: ["date": date]
        ) else {
            return PunchSnapshot()
        }
        return Self.parsePunchSnapshot(json)
    }

    private nonisolated static func parsePunchSnapshot(_ json: [String: Any]) -> PunchSnapshot {
        let data = (json["data"] as? [String: Any]) ?? json
        let attendanceId = intValue(data["id"] ?? data["attendance_id"] ?? data["attendanceId"])
        let details = (data["details"] as? [[String: Any]])
            ?? (data["attendance_details"] as? [[String: Any]])
            ?? (data["punches"] as? [[String: Any]])
            ?? []

        var snap = PunchSnapshot(attendanceId: attendanceId)
        for item in details {
            let typeRaw = (
                AuthParsing.stringValue(item["type"] ?? item["action"] ?? item["event_type"]) ?? ""
            ).lowercased()
            let id = AuthParsing.stringValue(
                item["id"] ?? item["attendance_detail_id"] ?? item["attendancedetail_id"]
            )
            let time = AuthParsing.stringValue(item["time"] ?? item["datetime"] ?? item["punch_time"])
            let hms = AttendanceChangePayload.asHms(time ?? "00:00:00")
            if typeRaw.contains("check") && typeRaw.contains("in") && !typeRaw.contains("out") {
                if snap.checkInId == nil { snap.checkInId = id; snap.checkInHms = hms }
            } else if typeRaw.contains("check") && typeRaw.contains("out") {
                snap.checkOutId = id; snap.checkOutHms = hms
            } else if typeRaw.contains("break") && (typeRaw.contains("out") || typeRaw.contains("start")) {
                if snap.breakStartId == nil { snap.breakStartId = id; snap.breakStartHms = hms }
            } else if typeRaw.contains("break") && (typeRaw.contains("in") || typeRaw.contains("end")) {
                snap.breakEndId = id; snap.breakEndHms = hms
            }
        }
        return snap
    }

    nonisolated private static func intValue(_ raw: Any?) -> Int? {
        if let i = raw as? Int { return i }
        if let s = raw as? String { return Int(s) }
        if let d = raw as? Double { return Int(d) }
        return nil
    }

    nonisolated static func hms(from date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "HH:mm:ss"
        return f.string(from: date)
    }

    nonisolated static func draftReasonLabel(_ draft: AddAttendanceDraft, isCreating: Bool) -> String {
        let a = AttendanceFormatters.time12Padded.string(from: draft.checkIn)
        let b = AttendanceFormatters.time12Padded.string(from: draft.checkOut)
        return isCreating ? "Add attendance \(a) – \(b)" : "Requested times \(a) – \(b)"
    }

    private func mergeToday(_ events: [ClockEvent]) {
        guard !events.isEmpty else { return }
        guard Self.isCurrentMonth(yearMonth) else { return }
        let today = Self.dayString(from: Date())
        let sorted = events.sorted { $0.at < $1.at }
        let firstIn = sorted.first(where: { $0.action == AttendanceAction.checkIn })
        let lastOut = sorted.last(where: { $0.action == AttendanceAction.checkOut })
        let dayStillOpen = firstIn != nil && (
            lastOut == nil || (firstIn.map { lastOut!.at < $0.at } == true)
            || sorted.last.map {
                $0.action == AttendanceAction.checkIn
                    || $0.action == AttendanceAction.breakStart
                    || $0.action == AttendanceAction.breakEnd
            } == true
        )
        let displayOut = AttendanceDisplayTimes.displayCheckOut(
            dayStillOpen: dayStillOpen,
            lastCheckOut: lastOut?.at
        )
        let checkInStr = firstIn.map { Self.timeString(from: $0.at) }
        let checkOutStr = displayOut.map { Self.timeString(from: $0) }
        if let idx = days.firstIndex(where: { $0.date == today }) {
            days[idx].checkIn = checkInStr ?? days[idx].checkIn
            days[idx].checkOut = checkOutStr
            days[idx].checkInLocation = firstIn?.location ?? days[idx].checkInLocation
            days[idx].checkOutLocation = displayOut == nil
                ? nil
                : (lastOut?.location ?? days[idx].checkOutLocation)
            days[idx].classification = checkOutStr == nil ? .partial : .present
        } else {
            days.append(
                AttendanceDay(
                    date: today,
                    classification: checkOutStr == nil ? .partial : .present,
                    checkIn: checkInStr,
                    checkOut: checkOutStr,
                    checkInLocation: firstIn?.location,
                    checkOutLocation: displayOut == nil ? nil : lastOut?.location
                )
            )
        }
    }

    private func loadEditRequests() {
        if let data = UserDefaults.standard.data(forKey: AppPreferenceKey.attendanceEditRequests),
           let decoded = try? JSONDecoder().decode([AttendanceEditRequest].self, from: data) {
            editRequests = decoded
        }
    }

    private func persistEditRequests() {
        if let data = try? JSONEncoder().encode(editRequests) {
            UserDefaults.standard.set(data, forKey: AppPreferenceKey.attendanceEditRequests)
        }
    }

    static func yearMonthString(from date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM"
        return f.string(from: date)
    }

    static func dayString(from date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    /// Flutter attendance list times — padded 12h (`hh:mm a`).
    static func timeString(from date: Date) -> String {
        AttendanceFormatters.time12Padded.string(from: date)
    }

    func applyJoiningDate(_ raw: String?) {
        guard let raw, !raw.isEmpty else {
            joiningYearMonth = nil
            joiningDateISO = nil
            return
        }
        if let iso = AttendanceFormatters.parseISODate(String(raw.prefix(10))) {
            joiningYearMonth = Self.yearMonthString(from: iso)
            joiningDateISO = Self.dayString(from: iso)
            return
        }
        // Already `yyyy-MM` or `yyyy-MM-dd…`
        let parts = raw.split(separator: "-")
        if parts.count >= 2 {
            joiningYearMonth = "\(parts[0])-\(parts[1])"
            joiningDateISO = parts.count >= 3
                ? String(raw.prefix(10))
                : "\(parts[0])-\(parts[1])-01"
        }
    }

    static func parseDays(from json: [String: Any]) -> [AttendanceDay] {
        extractDayMaps(from: json).compactMap { item in
            guard let date = extractDateString(from: item) else { return nil }
            let rawClass = (item["status"] as? String
                ?? item["day_status"] as? String
                ?? item["classification"] as? String
                ?? "unknown").lowercased()
            var classification = DayClassification(rawValue: rawClass) ?? .unknown
            if classification == .unknown {
                if boolValue(item["is_holiday"]) { classification = .holiday }
                else if boolValue(item["is_leave"]) { classification = .leave }
            }
            let dayLocation = (item["current_location"] as? String)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let checkInLoc = (item["check_in_location"] as? String)
                ?? (item["checkin_location"] as? String)
                ?? dayLocation
            let checkOutLoc = (item["check_out_location"] as? String)
                ?? (item["checkout_location"] as? String)
                ?? dayLocation
            let holidayNote = (item["holiday_name"] as? String)
                ?? (item["holiday_title"] as? String)
                ?? (item["holiday"] as? String)
            return AttendanceDay(
                date: date,
                classification: classification,
                checkIn: item["check_in"] as? String ?? item["checkin"] as? String,
                checkOut: item["check_out"] as? String ?? item["checkout"] as? String,
                checkInLocation: nonempty(checkInLoc),
                checkOutLocation: nonempty(checkOutLoc),
                workedMinutes: item["worked_minutes"] as? Int,
                leaveType: item["leave_type"] as? String,
                note: holidayNote ?? (item["note"] as? String)
            )
        }
    }

    /// Flutter `getAttendance` history payload — punches live here, not on `/employee/calendar`.
    static func parseHistoryDays(from json: [String: Any]) -> [AttendanceDay] {
        extractDayMaps(from: json).compactMap { item -> AttendanceDay? in
            guard let date = extractDateString(from: item) else { return nil }

            var checkIns: [(time: String, location: String?)] = []
            var checkOuts: [(time: String, location: String?)] = []
            var cachedEvents: [AttendanceCachedEvent] = []

            if let details = item["attendance_details"] as? [[String: Any]] {
                for detail in details {
                    guard let time = normalizedTime(
                        detail["attendance_time"] ?? detail["time"]
                    ) else { continue }
                    let loc = nonempty(detail["current_location"] as? String)
                    switch eventKind(detail["type"]) {
                    case "check in", "checkin":
                        checkIns.append((time, loc))
                        cachedEvents.append(AttendanceCachedEvent(type: "check_in", time: time, location: loc))
                    case "check out", "checkout":
                        checkOuts.append((time, loc))
                        cachedEvents.append(AttendanceCachedEvent(type: "check_out", time: time, location: loc))
                    case "break out", "breakout", "break start":
                        cachedEvents.append(AttendanceCachedEvent(type: "break_start", time: time, location: loc))
                    case "break in", "breakin", "break end":
                        cachedEvents.append(AttendanceCachedEvent(type: "break_end", time: time, location: loc))
                    default:
                        break
                    }
                }
            }

            let flatIn = normalizedTime(
                item["checkin"] ?? item["check_in"] ?? item["check_in_time"] ?? item["first_check_in"]
            )
            let flatOut = normalizedTime(
                item["checkout"] ?? item["check_out"] ?? item["check_out_time"] ?? item["last_check_out"]
            )
            let flatLoc = nonempty(item["current_location"] as? String)
            if let flatIn, !checkIns.contains(where: { sameClock($0.time, flatIn) }) {
                checkIns.append((flatIn, flatLoc))
            }
            if let flatOut, !checkOuts.contains(where: { sameClock($0.time, flatOut) }) {
                checkOuts.append((flatOut, flatLoc))
            }

            checkIns.sort { clockSortKey($0.time) < clockSortKey($1.time) }
            checkOuts.sort { clockSortKey($0.time) < clockSortKey($1.time) }

            let firstIn = checkIns.first
            let lastOut = checkOuts.last
            let inLoc = nonempty(item["check_in_location"] as? String)
                ?? nonempty(item["checkin_location"] as? String)
                ?? firstIn?.location
            let outLoc = nonempty(item["check_out_location"] as? String)
                ?? nonempty(item["checkout_location"] as? String)
                ?? lastOut?.location

            let rawClass = (item["day_status"] as? String ?? item["status"] as? String ?? "").lowercased()
            var classification = DayClassification(rawValue: rawClass) ?? .unknown
            if boolValue(item["is_holiday"]) { classification = .holiday }
            if boolValue(item["is_leave"]) { classification = .leave }

            var day = AttendanceDay(
                date: date,
                classification: classification,
                checkIn: firstIn?.time,
                checkOut: lastOut?.time,
                checkInLocation: inLoc,
                checkOutLocation: outLoc,
                workedMinutes: item["worked_minutes"] as? Int,
                leaveType: item["leave_type"] as? String,
                note: (item["holiday_name"] as? String) ?? (item["note"] as? String)
            )
            day.recordId = item["id"] as? Int ?? item["record_id"] as? Int
            day.isEdited = boolValue(item["is_edited"]) || boolValue(item["edited"])
            day.cachedEvents = cachedEvents.isEmpty ? nil : cachedEvents
            if let breakSeconds = item["total_break_duration"] as? Int {
                day.totalBreakSeconds = breakSeconds
            }
            return day
        }
    }

    /// Flutter `_fillMissingDays` + calendar/holiday overlay for the visible month range.
    static func buildMonthDays(
        history: [AttendanceDay],
        calendarDays: [AttendanceDay],
        yearMonth: String,
        joiningDateISO: String?
    ) -> [AttendanceDay] {
        var byDate: [String: AttendanceDay] = [:]
        for day in calendarDays { byDate[day.date] = day }
        for day in history {
            var merged = byDate[day.date] ?? AttendanceDay(date: day.date, classification: .unknown)
            if day.checkIn != nil { merged.checkIn = day.checkIn }
            if day.checkOut != nil { merged.checkOut = day.checkOut }
            if day.checkInLocation != nil { merged.checkInLocation = day.checkInLocation }
            if day.checkOutLocation != nil { merged.checkOutLocation = day.checkOutLocation }
            if day.workedMinutes != nil { merged.workedMinutes = day.workedMinutes }
            if day.leaveType != nil { merged.leaveType = day.leaveType }
            if day.note != nil { merged.note = day.note }
            if day.recordId != nil { merged.recordId = day.recordId }
            if day.isEdited != nil { merged.isEdited = day.isEdited }
            if day.totalBreakSeconds != nil { merged.totalBreakSeconds = day.totalBreakSeconds }
            if let events = day.cachedEvents, !events.isEmpty { merged.cachedEvents = events }
            // Prefer explicit leave/holiday from either source; punches win over blank calendar.
            if day.classification == .leave || day.classification == .holiday {
                merged.classification = day.classification
            } else if merged.classification == .unknown {
                merged.classification = day.classification
            }
            byDate[day.date] = merged
        }

        let cal = Calendar.current
        let parts = yearMonth.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 2,
              let monthStart = cal.date(from: DateComponents(year: parts[0], month: parts[1], day: 1))
        else { return Array(byDate.values) }

        let lastOfMonth = cal.date(byAdding: DateComponents(month: 1, day: -1), to: monthStart) ?? monthStart
        let today = cal.startOfDay(for: Date())
        let monthEnd: Date = {
            if isCurrentMonth(yearMonth) {
                return min(cal.startOfDay(for: lastOfMonth), today)
            }
            return cal.startOfDay(for: lastOfMonth)
        }()

        var start = cal.startOfDay(for: monthStart)
        if let joiningDateISO,
           let joinDay = AttendanceFormatters.parseISODate(String(joiningDateISO.prefix(10))) {
            let joinMonth = yearMonthString(from: joinDay)
            if yearMonth < joinMonth { return [] }
            let joinStart = cal.startOfDay(for: joinDay)
            if yearMonth == joinMonth, joinStart > start {
                start = joinStart
            }
        }

        var filled: [AttendanceDay] = []
        var cursor = start
        while cursor <= monthEnd {
            let key = dayString(from: cursor)
            var record = byDate[key] ?? AttendanceDay(date: key, classification: .unknown)
            let weekday = cal.component(.weekday, from: cursor)
            let isWeekend = weekday == 1 || weekday == 7
            // Keep holiday/leave stamps from calendar; otherwise classify from punches + weekend.
            if record.classification != .holiday && record.classification != .leave {
                record.classification = DayClassificationEngine.classify(day: record, isWeekend: isWeekend)
            } else if isWeekend, record.classification == .unknown {
                record.classification = .weekend
            }
            filled.append(record)
            guard let next = cal.date(byAdding: .day, value: 1, to: cursor) else { break }
            cursor = next
        }
        return filled
    }

    static func isCurrentMonth(_ yearMonth: String) -> Bool {
        yearMonth == yearMonthString(from: Date())
    }

    static func monthQueryRange(yearMonth: String) -> (from: String, to: String) {
        let parts = yearMonth.split(separator: "-").compactMap { Int($0) }
        let cal = Calendar.current
        guard parts.count == 2,
              let start = cal.date(from: DateComponents(year: parts[0], month: parts[1], day: 1)),
              let end = cal.date(byAdding: DateComponents(month: 1, day: -1), to: start)
        else {
            let today = dayString(from: Date())
            return (today, today)
        }
        return (dayString(from: start), dayString(from: end))
    }

    private static func extractDayMaps(from json: [String: Any]) -> [[String: Any]] {
        let data = json["data"]
        if let arr = data as? [[String: Any]] { return arr }
        if let map = data as? [String: Any] {
            var merged: [[String: Any]] = []
            var seen = Set<String>()
            for key in ["history", "attendances", "records", "days", "today", "today_attendance"] {
                guard let arr = map[key] as? [[String: Any]] else { continue }
                for item in arr {
                    let date = extractDateString(from: item) ?? UUID().uuidString
                    if seen.insert(date).inserted {
                        merged.append(item)
                    }
                }
            }
            if !merged.isEmpty { return merged }
        }
        for key in ["history", "attendances", "records", "days"] {
            if let arr = json[key] as? [[String: Any]] { return arr }
        }
        return []
    }

    private static func extractDateString(from item: [String: Any]) -> String? {
        let raw = item["date"] ?? item["day"] ?? item["from_date"] ?? item["date_from"] ?? item["attendance_date"]
        if let s = raw as? String {
            return String(s.prefix(10))
        }
        return nil
    }

    private static func normalizedTime(_ raw: Any?) -> String? {
        guard let raw else { return nil }
        let text = "\(raw)".trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty || text == "--" || text.contains("--") { return nil }
        return text
    }

    private static func eventKind(_ raw: Any?) -> String {
        "\(raw ?? "")"
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: " ")
            .replacingOccurrences(of: "_", with: " ")
    }

    private static func boolValue(_ raw: Any?) -> Bool {
        if let b = raw as? Bool { return b }
        if let i = raw as? Int { return i == 1 }
        if let s = raw as? String {
            return s == "1" || s.lowercased() == "true"
        }
        return false
    }

    private static func nonempty(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }

    private static func sameClock(_ a: String, _ b: String) -> Bool {
        clockSortKey(a) == clockSortKey(b)
    }

    private static func clockSortKey(_ raw: String) -> Int {
        guard let parts = MonthSummary.parseClockForSort(raw) else { return 0 }
        return parts.hour * 60 + parts.minute
    }
}

extension MonthSummary {
    /// Shared clock parse for history sort keys.
    fileprivate static func parseClockForSort(_ raw: String?) -> (hour: Int, minute: Int)? {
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

enum AttendanceChangePayload {
    /// API time fields must be 24-hour `HH:mm:ss`.
    static func asHms(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed == "--" || trimmed.contains("--") { return "00:00:00" }
        let formats = ["HH:mm:ss", "HH:mm", "hh:mm a", "hh:mm:ss a", "yyyy-MM-dd HH:mm:ss"]
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        for format in formats {
            formatter.dateFormat = format
            if let date = formatter.date(from: trimmed) {
                formatter.dateFormat = "HH:mm:ss"
                return formatter.string(from: date)
            }
        }
        if let suffix = trimmed.split(separator: " ").last, suffix.contains(":") {
            return asHms(String(suffix))
        }
        return "00:00:00"
    }
}
