import Foundation

enum LeaveStatus: String, Codable, Equatable {
    case pending
    case approved
    case rejected
    case cancelled
    case unknown

    static func parse(_ raw: String?) -> LeaveStatus {
        guard let raw else { return .unknown }
        switch raw.lowercased() {
        case "pending", "submitted", "waiting", "in_review", "in-review":
            return .pending
        case "approved", "accept", "accepted", "approve":
            return .approved
        case "rejected", "declined", "deny", "denied", "reject":
            return .rejected
        case "cancelled", "canceled":
            return .cancelled
        default:
            return .unknown
        }
    }

    var label: String {
        switch self {
        case .pending: return "Pending"
        case .approved: return "Approved"
        case .rejected: return "Rejected"
        case .cancelled: return "Cancelled"
        case .unknown: return "Unknown"
        }
    }
}

enum LeaveTimelineKind: String, Codable, Equatable {
    case requested
    case approved
    case rejected
}

struct LeaveTimelineEvent: Identifiable, Codable, Equatable {
    var id: String
    var kind: LeaveTimelineKind
    var at: String
    var actorName: String?
    var reason: String?
}

struct LeaveType: Identifiable, Codable, Equatable {
    var id: String
    var name: String
    var available: Double
    var total: Double
    var resetLabel: String
    var requiresDocument: Bool

    /// Legacy alias used by older call sites.
    var balance: Double? { available }

    var used: Double { max(0, total - available) }
    var progress: Double {
        guard total > 0 else { return 0 }
        return min(1, used / total)
    }

    var displayName: String {
        let key = name.lowercased()
        if key.contains("casual") { return "Casual leave" }
        if key.contains("sick") { return "Sick leave" }
        if key.contains("misc") { return "Miscellaneous leave" }
        if key.contains("paternity") { return "Paternity leave" }
        if key.contains("bereavement") { return "Bereavement leave" }
        return name
    }
}

struct LeaveRequest: Identifiable, Codable, Equatable {
    var id: String
    var typeId: String
    var typeName: String
    var startDate: String
    var endDate: String
    var status: LeaveStatus
    var reason: String?
    var createdAt: String?
    var documentName: String?
    var timeline: [LeaveTimelineEvent]
    var isLocal: Bool

    var isPending: Bool { status == .pending }

    var dayCount: Int {
        guard let s = AttendanceFormatters.parseISODate(startDate),
              let e = AttendanceFormatters.parseISODate(endDate) else { return 1 }
        let days = Calendar.current.dateComponents([.day], from: s, to: e).day ?? 0
        return max(1, days + 1)
    }

    func coversDate(_ day: Date) -> Bool {
        guard let s = AttendanceFormatters.parseISODate(startDate),
              let e = AttendanceFormatters.parseISODate(endDate) else { return false }
        let d = Calendar.current.startOfDay(for: day)
        return d >= Calendar.current.startOfDay(for: s) && d <= Calendar.current.startOfDay(for: e)
    }
}

struct LeaveHoliday: Identifiable, Codable, Equatable {
    var id: String { "\(date)_\(name)" }
    var date: String
    var name: String
    var days: Int
}

/// Flutter `_CalBirthday` — month/day recurrence for company calendar chips.
struct CalendarBirthday: Identifiable, Codable, Equatable {
    var id: String { "\(month)-\(day)-\(name.lowercased())" }
    var month: Int
    var day: Int
    var name: String

    func matches(day date: Date) -> Bool {
        let cal = Calendar.current
        return cal.component(.month, from: date) == month
            && cal.component(.day, from: date) == dayForYear(cal.component(.year, from: date))
    }

    func dayForYear(_ year: Int) -> Int {
        if month == 2, day == 29 {
            let isLeap = (year % 4 == 0) && ((year % 100 != 0) || (year % 400 == 0))
            return isLeap ? 29 : 28
        }
        return day
    }

    func isoDate(in year: Int) -> String? {
        var comps = DateComponents()
        comps.year = year
        comps.month = month
        comps.day = dayForYear(year)
        guard let date = Calendar.current.date(from: comps) else { return nil }
        return LeaveISO.dayString(from: date)
    }
}

enum LeaveISO {
    nonisolated static func dayString(from date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }
}

enum CompanyCalendarEventKind: String, Codable {
    case holiday
    case birthday
    case event
}

/// Unified list row for Holidays Calendar “Public holidays” section.
struct CompanyCalendarListItem: Identifiable, Equatable {
    var id: String
    var date: String
    var name: String
    var days: Int
    var kind: CompanyCalendarEventKind

    var kindLabel: String {
        switch kind {
        case .holiday: return "Public holiday"
        case .birthday: return "Birthday"
        case .event: return "Event"
        }
    }
}

struct LeaveBalancesSummary: Equatable {
    var allAvailable: Int
    var allTotal: Int
    var casualAvailable: Int
    var casualTotal: Int
    var sickAvailable: Int
    var sickTotal: Int

    static func fromTypes(_ types: [LeaveType]) -> LeaveBalancesSummary {
        func match(_ type: LeaveType, keys: [String]) -> Bool {
            let n = type.name.lowercased()
            return keys.contains { n.contains($0) }
        }
        let casual = types.filter { match($0, keys: ["casual"]) }
        let sick = types.filter { match($0, keys: ["sick"]) }
        return LeaveBalancesSummary(
            allAvailable: Int(types.reduce(0) { $0 + $1.available }),
            allTotal: Int(types.reduce(0) { $0 + $1.total }),
            casualAvailable: Int(casual.reduce(0) { $0 + $1.available }),
            casualTotal: Int(casual.reduce(0) { $0 + max($1.total, $1.available) }),
            sickAvailable: Int(sick.reduce(0) { $0 + $1.available }),
            sickTotal: Int(sick.reduce(0) { $0 + max($1.total, $1.available) })
        )
    }
}

enum LeaveQueueAction: String, Codable {
    case apply
    case update
}

struct LeaveApplyDraft: Codable, Equatable {
    var localId: String
    var action: LeaveQueueAction
    var typeId: String
    var typeName: String
    var startDate: String
    var endDate: String
    var reason: String
    var leaveId: String?
    var documentName: String?
    /// Base64 of picked document for offline multipart replay.
    var documentBase64: String? = nil
}

actor LeaveOfflineStore {
    static let shared = LeaveOfflineStore()

    private func cacheKey(_ userId: String) -> String { "leave_module_cache_v2_\(userId)" }
    private func typesKey(_ userId: String) -> String { "leave_module_types_v2_\(userId)" }
    private func holidaysKey(_ userId: String) -> String { "leave_module_holidays_v2_\(userId)" }
    private func queueKey(_ userId: String) -> String { "leave_module_queue_v2_\(userId)" }
    private func quotaKey(_ userId: String) -> String { "leave_module_quota_v2_\(userId)" }

    func loadCache(userId: String) -> [LeaveRequest] {
        KeychainStore.getJSON([LeaveRequest].self, forKey: cacheKey(userId)) ?? []
    }

    func saveCache(_ items: [LeaveRequest], userId: String) {
        try? KeychainStore.setJSON(items, forKey: cacheKey(userId))
    }

    func loadTypes(userId: String) -> [LeaveType] {
        KeychainStore.getJSON([LeaveType].self, forKey: typesKey(userId)) ?? []
    }

    func saveTypes(_ items: [LeaveType], userId: String) {
        try? KeychainStore.setJSON(items, forKey: typesKey(userId))
    }

    func loadHolidays(userId: String) -> [LeaveHoliday] {
        KeychainStore.getJSON([LeaveHoliday].self, forKey: holidaysKey(userId)) ?? []
    }

    func saveHolidays(_ items: [LeaveHoliday], userId: String) {
        try? KeychainStore.setJSON(items, forKey: holidaysKey(userId))
    }

    func loadQueue(userId: String) -> [LeaveApplyDraft] {
        KeychainStore.getJSON([LeaveApplyDraft].self, forKey: queueKey(userId)) ?? []
    }

    func saveQueue(_ items: [LeaveApplyDraft], userId: String) {
        try? KeychainStore.setJSON(items, forKey: queueKey(userId))
    }

    func saveQuotaResetLabel(_ label: String, userId: String) {
        try? KeychainStore.set(label, forKey: quotaKey(userId))
    }

    func loadQuotaResetLabel(userId: String) -> String? {
        KeychainStore.get(quotaKey(userId))
    }

    func clear(userId: String) {
        KeychainStore.remove(cacheKey(userId))
        KeychainStore.remove(typesKey(userId))
        KeychainStore.remove(holidaysKey(userId))
        KeychainStore.remove(queueKey(userId))
        KeychainStore.remove(quotaKey(userId))
    }
}

@MainActor
@Observable
final class LeavesViewModel {
    private let client: APIClient
    private let store: LeaveOfflineStore

    private(set) var requests: [LeaveRequest] = []
    private(set) var types: [LeaveType] = []
    private(set) var holidays: [LeaveHoliday] = []
    private(set) var birthdays: [CalendarBirthday] = []
    private(set) var companyEvents: [LeaveHoliday] = []
    private(set) var quotaResetLabel = "Reset after year"
    /// Flutter profile `reportsToName` — timeline fallback when leave API omits reviewer.
    private(set) var reportsToName: String?
    private(set) var isLoading = false
    private(set) var isSubmitting = false
    private(set) var message: String?
    private(set) var lastSuccessMessage: String?

    var selectedTypeId = ""
    var startDate = Date()
    var endDate = Date()
    var reason = ""
    var documentName: String?
    var documentData: Data?
    var documentMimeType: String = "application/octet-stream"
    var editingLeaveId: String?

    private var pendingPollTask: Task<Void, Never>?
    private var loadedOnce = false
    private var loadedUserId: String?

    var totalAvailable: Int { balances.allAvailable }

    var balances: LeaveBalancesSummary { LeaveBalancesSummary.fromTypes(types) }

    var overviewTypes: [LeaveType] {
        let preferred = ["casual", "sick"]
        let matched = preferred.compactMap { key in
            types.first { $0.name.lowercased().contains(key) }
        }
        return matched.isEmpty ? Array(types.prefix(3)) : matched
    }

    var pickerTypes: [LeaveType] {
        let preferred = ["casual", "sick", "misc", "paternity", "bereavement"]
        let matched = preferred.compactMap { key in
            types.first { $0.name.lowercased().contains(key) }
        }
        return matched.isEmpty ? types : {
            var seen = Set(matched.map(\.id))
            return matched + types.filter { seen.insert($0.id).inserted }
        }()
    }

    var recentRequests: [LeaveRequest] {
        Array(requests.sorted { ($0.createdAt ?? $0.startDate) > ($1.createdAt ?? $1.startDate) }.prefix(8))
    }

    init(client: APIClient = .shared, store: LeaveOfflineStore = .shared) {
        self.client = client
        self.store = store
    }

    func load(userId: String) async {
        isLoading = true
        defer { isLoading = false }

        if loadedUserId != userId {
            loadedOnce = false
            requests = []
            types = []
            holidays = []
            birthdays = []
            companyEvents = []
            reportsToName = nil
            loadedUserId = userId
        }

        if !loadedOnce {
            requests = await store.loadCache(userId: userId)
            types = await store.loadTypes(userId: userId)
            holidays = await store.loadHolidays(userId: userId)
            if let cachedQuota = await store.loadQuotaResetLabel(userId: userId), !cachedQuota.isEmpty {
                quotaResetLabel = cachedQuota
            }
        }

        do {
            // Flutter LoadsStore: each endpoint is independent — one failure must not wipe others.
            async let leavesJSON = client.get(APIConstants.Endpoints.employeeLeaves)
            async let typesJSON = client.get(APIConstants.Endpoints.employeeLeaveTypes)
            async let balancesJSON = client.get(APIConstants.Endpoints.employeeLeaveBalances)
            async let calendarJSON = client.get(APIConstants.Endpoints.companyCalendar)
            async let profileJSON = client.get(APIConstants.Endpoints.employeeProfile)

            let leaves = try? await leavesJSON
            let typesResp = try? await typesJSON
            let balancesResp = try? await balancesJSON
            let calendar = try? await calendarJSON
            let profile = try? await profileJSON

            var errors: [String] = []
            if leaves == nil { errors.append("Failed to load leaves") }
            if typesResp == nil { errors.append("Failed to load leave types") }
            if balancesResp == nil { errors.append("Failed to load leave balances") }

            if let leaves {
                let remote = Self.parseLeaves(leaves)
                requests = Self.mergePreservingLocals(remote: remote, local: requests.filter(\.isLocal))
            }

            var parsedTypes: [LeaveType] = []
            if let typesResp {
                parsedTypes = Self.parseTypes(typesResp)
            }
            if let balancesResp {
                let fromBalances = Self.parseTypes(balancesResp)
                if !fromBalances.isEmpty {
                    parsedTypes = Self.mergeTypes(primary: fromBalances, fallback: parsedTypes)
                }
                if let label = Self.parseResetLabel(balancesResp) {
                    quotaResetLabel = label
                    await store.saveQuotaResetLabel(label, userId: userId)
                }
            }
            if !parsedTypes.isEmpty || types.isEmpty {
                types = parsedTypes
            }

            if let calendar {
                let extras = Self.parseCompanyCalendarExtras(calendar)
                holidays = extras.holidays
                birthdays = extras.birthdays
                companyEvents = extras.events
            }
            if let profileName = profile.flatMap(Self.parseReportsToName) {
                reportsToName = profileName
            } else if reportsToName == nil {
                reportsToName = Self.harvestReviewerName(from: requests)
            }

            await store.saveCache(requests, userId: userId)
            await store.saveTypes(types, userId: userId)
            await store.saveHolidays(holidays, userId: userId)
            await syncPendingApplies(userId: userId)
            loadedOnce = true
            message = (errors.isEmpty || !types.isEmpty || !requests.isEmpty) ? nil : errors.first
        } catch {
            message = error.localizedDescription
            loadedOnce = !requests.isEmpty || !types.isEmpty
        }
    }

    func ensureLoaded(userId: String, force: Bool = false) async {
        if loadedOnce, !force { return }
        await load(userId: userId)
    }

    func watchPendingStatuses(userId: String) {
        pendingPollTask?.cancel()
        pendingPollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 30_000_000_000)
                guard !Task.isCancelled else { break }
                await self?.load(userId: userId)
            }
        }
    }

    func unwatchPendingStatuses() {
        pendingPollTask?.cancel()
        pendingPollTask = nil
    }

    func clearLocal(userId: String) async {
        unwatchPendingStatuses()
        requests = []
        types = []
        holidays = []
        birthdays = []
        companyEvents = []
        reportsToName = nil
        loadedOnce = false
        loadedUserId = nil
        await store.clear(userId: userId)
    }

    func removeRequest(id: String) {
        requests = requests.filter { $0.id != id }
    }

    func requestById(_ id: String) -> LeaveRequest? {
        requests.first { $0.id == id }
    }

    func typeById(_ id: String) -> LeaveType? {
        types.first { $0.id == id }
    }

    func typeByNameHint(_ hint: String) -> LeaveType? {
        let key = hint.lowercased()
        return types.first { $0.name.lowercased().contains(key) }
            ?? types.first { $0.displayName.lowercased().contains(key) }
    }

    func requestsForDay(_ day: Date) -> [LeaveRequest] {
        requests.filter { $0.status != .rejected && $0.status != .cancelled && $0.coversDate(day) }
    }

    func isOnApprovedLeave(_ day: Date) -> Bool {
        requests.contains { $0.status == .approved && $0.coversDate(day) }
    }

    /// Local offline drafts can be cancelled; remote cancel is not in the API yet.
    func deleteLeave(id: String, userId: String) async -> Bool {
        guard id.hasPrefix("local_") else {
            message = "Cancel leave is not available from the API yet."
            return false
        }
        requests = requests.filter { $0.id != id }
        var queue = await store.loadQueue(userId: userId)
        queue = queue.filter { $0.localId != id }
        await store.saveQueue(queue, userId: userId)
        await store.saveCache(requests, userId: userId)
        return true
    }

    func apply(userId: String) async {
        await submit(userId: userId, leaveId: editingLeaveId)
    }

    func updateLeave(userId: String, leaveId: String) async {
        editingLeaveId = leaveId
        await submit(userId: userId, leaveId: leaveId)
    }

    private func submit(userId: String, leaveId: String?) async {
        let type = types.first(where: { $0.id == selectedTypeId })
        let draft = LeaveApplyDraft(
            localId: "local_\(UUID().uuidString)",
            action: leaveId == nil ? .apply : .update,
            typeId: selectedTypeId,
            typeName: type?.name ?? "Leave",
            startDate: AttendanceViewModel.dayString(from: startDate),
            endDate: AttendanceViewModel.dayString(from: endDate),
            reason: reason,
            leaveId: leaveId,
            documentName: documentName,
            documentBase64: documentData.map { $0.base64EncodedString() }
        )

        isSubmitting = true
        defer { isSubmitting = false }

        if NetworkMonitor.shared.isEffectivelyOnline {
            do {
                try await postApply(draft)
                lastSuccessMessage = leaveId == nil ? "Leave submitted" : "Leave updated"
                message = lastSuccessMessage
                let submittedNote = draft.reason
                let submittedDoc = draft.documentName
                editingLeaveId = nil
                reason = ""
                documentName = nil
                documentData = nil
                await load(userId: userId)
                retainSubmitted(leaveId: leaveId, note: submittedNote, documentName: submittedDoc)
            } catch {
                await enqueue(draft, userId: userId)
                message = "Saved offline. Will sync when online."
            }
        } else {
            await enqueue(draft, userId: userId)
            message = "Saved offline. Will sync when online."
        }
    }

    private func retainSubmitted(leaveId: String?, note: String, documentName: String?) {
        if let leaveId, let idx = requests.firstIndex(where: { $0.id == leaveId }) {
            requests[idx] = LeaveNoteParse.retainSubmitted(requests[idx], note: note, documentName: documentName)
            return
        }
        if let idx = requests.firstIndex(where: {
            $0.startDate == AttendanceViewModel.dayString(from: startDate)
                && $0.endDate == AttendanceViewModel.dayString(from: endDate)
                && $0.status == .pending
        }) {
            requests[idx] = LeaveNoteParse.retainSubmitted(requests[idx], note: note, documentName: documentName)
        }
    }

    func syncPendingApplies(userId: String) async {
        var queue = await store.loadQueue(userId: userId)
        guard !queue.isEmpty, NetworkMonitor.shared.isEffectivelyOnline else { return }
        var remaining: [LeaveApplyDraft] = []
        for draft in queue {
            do {
                try await postApply(draft)
            } catch {
                remaining.append(draft)
            }
        }
        await store.saveQueue(remaining, userId: userId)
        if remaining.count != queue.count {
            await load(userId: userId)
        }
    }

    private func postApply(_ draft: LeaveApplyDraft) async throws {
        var working = draft
        if let b64 = working.documentBase64,
           let data = Data(base64Encoded: b64),
           !data.isEmpty {
            let compressed = LeaveDocumentCompressor.compress(data, fileName: working.documentName)
            working.documentBase64 = compressed.bytes.base64EncodedString()
            working.documentName = compressed.fileName
        }
        let body = Self.applyBody(from: working)
        let isUpdate = working.action == .update
        let updatePath = working.leaveId.map { LeaveUpdateAPI.path(for: $0) }
        if let b64 = working.documentBase64,
           let data = Data(base64Encoded: b64),
           !data.isEmpty {
            let fields = body.reduce(into: [String: String]()) { acc, pair in
                acc[pair.key] = "\(pair.value)"
            }
            let fileName = working.documentName ?? "document.bin"
            let mime = Self.mimeType(for: fileName)
            if isUpdate, let updatePath {
                _ = try await client.putMultipart(
                    updatePath,
                    fields: fields,
                    fileFieldName: "document",
                    fileData: data,
                    fileName: fileName,
                    mimeType: mime
                )
                return
            }
            do {
                _ = try await client.postMultipart(
                    APIConstants.Endpoints.employeeLeaveApply,
                    fields: fields,
                    fileFieldName: "document",
                    fileData: data,
                    fileName: fileName,
                    mimeType: mime
                )
            } catch {
                // Flutter falls back to POST /employee/leaves on 404.
                if case APIError.http(status: 404, _, _) = error {
                    _ = try await client.postMultipart(
                        APIConstants.Endpoints.employeeLeaves,
                        fields: fields,
                        fileFieldName: "document",
                        fileData: data,
                        fileName: fileName,
                        mimeType: mime
                    )
                } else {
                    throw error
                }
            }
        } else if isUpdate, let updatePath {
            _ = try await client.put(updatePath, body: body)
        } else {
            do {
                _ = try await client.post(APIConstants.Endpoints.employeeLeaveApply, body: body)
            } catch {
                if case APIError.http(status: 404, _, _) = error {
                    _ = try await client.post(APIConstants.Endpoints.employeeLeaves, body: body)
                } else {
                    throw error
                }
            }
        }
    }

    nonisolated private static func mimeType(for fileName: String) -> String {
        let ext = (fileName as NSString).pathExtension.lowercased()
        switch ext {
        case "pdf": return "application/pdf"
        case "png": return "image/png"
        case "jpg", "jpeg": return "image/jpeg"
        case "txt": return "text/plain"
        case "doc": return "application/msword"
        case "docx": return "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
        case "heic": return "image/heic"
        case "webp": return "image/webp"
        default: return "application/octet-stream"
        }
    }

    private func enqueue(_ draft: LeaveApplyDraft, userId: String) async {
        var queue = await store.loadQueue(userId: userId)
        queue.append(draft)
        await store.saveQueue(queue, userId: userId)

        if draft.action == .update, let leaveId = draft.leaveId,
           let idx = requests.firstIndex(where: { $0.id == leaveId }) {
            requests[idx].typeId = draft.typeId
            requests[idx].typeName = draft.typeName
            requests[idx].startDate = draft.startDate
            requests[idx].endDate = draft.endDate
            requests[idx].reason = draft.reason
            requests[idx].status = .pending
            return
        }

        requests.insert(
            LeaveRequest(
                id: draft.localId,
                typeId: draft.typeId,
                typeName: draft.typeName,
                startDate: draft.startDate,
                endDate: draft.endDate,
                status: .pending,
                reason: draft.reason,
                createdAt: AttendanceViewModel.dayString(from: Date()),
                documentName: draft.documentName,
                timeline: [
                    LeaveTimelineEvent(
                        id: "\(draft.localId)_requested",
                        kind: .requested,
                        at: AttendanceViewModel.dayString(from: Date()),
                        actorName: nil,
                        reason: draft.reason
                    ),
                ],
                isLocal: true
            ),
            at: 0
        )
    }

    nonisolated static func applyBody(from draft: LeaveApplyDraft) -> [String: Any] {
        var body: [String: Any] = [
            "leave_type_id": draft.typeId,
            "leave_type": draft.typeName,
            "from_date": draft.startDate,
            "to_date": draft.endDate,
            "start_date": draft.startDate,
            "end_date": draft.endDate,
            "reason": draft.reason,
            "note": draft.reason,
        ]
        if let leaveId = draft.leaveId, !leaveId.isEmpty {
            body["leave_id"] = leaveId
        }
        if let documentName = draft.documentName, !documentName.isEmpty {
            body["document_name"] = documentName
        }
        return body
    }

    nonisolated static func parseLeaves(_ json: [String: Any]) -> [LeaveRequest] {
        let list = extractMaps(json, keys: ["leaves", "requests", "history", "records", "items"])
        return list.compactMap { item -> LeaveRequest? in
            let id = AuthParsing.stringValue(item["id"] ?? item["leave_id"]) ?? UUID().uuidString
            let typeName = AuthParsing.stringValue(
                item["leave_type"] ?? item["type"] ?? item["type_name"] ?? item["name"]
            ) ?? "Leave"
            let typeId = AuthParsing.stringValue(
                item["leave_type_id"] ?? item["type_id"] ?? item["leaveTypeId"]
            ) ?? typeName.lowercased()
            let start = AuthParsing.stringValue(
                item["start_date"] ?? item["from_date"] ?? item["from"] ?? item["date_from"]
            ) ?? ""
            let end = AuthParsing.stringValue(
                item["end_date"] ?? item["to_date"] ?? item["to"] ?? item["date_to"]
            ) ?? start
            guard !start.isEmpty else { return nil }

            let statusRaw = AuthParsing.stringValue(
                item["approval_status"]
                    ?? item["leave_status"]
                    ?? item["status_label"]
                    ?? item["status_text"]
                    ?? item["status"]
                    ?? item["state"]
                    ?? item["badge_status"]
            )
            var status = FlutterLeaveRequestStatus.resolve(item)
            if status == .unknown {
                status = LeaveStatus.parse(statusRaw)
                if status == .unknown {
                    if (item["is_approved"] as? Bool) == true { status = .approved }
                    if (item["is_rejected"] as? Bool) == true { status = .rejected }
                }
            }

            let reason = LeaveNoteParse.firstNonEmpty(from: item)
                ?? AuthParsing.stringValue(item["reason"] ?? item["note"] ?? item["comment"])
            let createdAt = AuthParsing.stringValue(
                item["created_at"] ?? item["requested_at"] ?? item["applied_at"] ?? item["submitted_at"]
            )
            let documentName = AuthParsing.stringValue(
                item["document_name"] ?? item["attachment_name"] ?? item["file_name"]
            )
            let reviewerName = firstPersonName(item, keys: [
                "actioned_by_name", "actioned_by", "reviewed_by_name", "approver_name",
                "approved_by_name", "rejected_by_name", "manager_name", "updated_by_name",
                "actor_name", "reviewer_name", "reviewed_by", "approver", "approved_by",
                "rejected_by", "manager", "updated_by", "actor", "reviewer",
            ])
            let reviewedAt = AuthParsing.stringValue(
                item["reviewed_at"] ?? item["approved_at"] ?? item["rejected_at"] ?? item["updated_at"]
            )
            var timeline = parseTimeline(
                item["timeline"] ?? item["events"] ?? item["history"],
                fallbackStatus: status,
                start: start,
                createdAt: createdAt,
                reason: reason,
                reviewerName: reviewerName,
                reviewedAt: reviewedAt
            )
            if let reviewerName, !reviewerName.isEmpty {
                timeline = timeline.map { event in
                    guard event.kind == .approved || event.kind == .rejected else { return event }
                    let current = event.actorName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    if current.isEmpty || current.lowercased() == "manager" {
                        var copy = event
                        copy.actorName = reviewerName
                        return copy
                    }
                    return event
                }
            }

            return LeaveRequest(
                id: id,
                typeId: typeId,
                typeName: typeName,
                startDate: start,
                endDate: end,
                status: status,
                reason: reason,
                createdAt: createdAt,
                documentName: documentName,
                timeline: timeline,
                isLocal: id.hasPrefix("local_")
            )
        }
    }

    nonisolated static func parseTimeline(
        _ any: Any?,
        fallbackStatus: LeaveStatus,
        start: String,
        createdAt: String?,
        reason: String?,
        reviewerName: String? = nil,
        reviewedAt: String? = nil
    ) -> [LeaveTimelineEvent] {
        if let list = any as? [[String: Any]], !list.isEmpty {
            return list.enumerated().compactMap { idx, item in
                let kindRaw = AuthParsing.stringValue(item["kind"] ?? item["type"] ?? item["status"])?.lowercased()
                let kind: LeaveTimelineKind
                switch kindRaw {
                case "approved", "approve", "accepted": kind = .approved
                case "rejected", "reject", "declined", "denied": kind = .rejected
                default: kind = .requested
                }
                let at = AuthParsing.stringValue(item["at"] ?? item["date"] ?? item["created_at"] ?? item["timestamp"])
                    ?? createdAt
                    ?? start
                let actor = firstPersonName(item, keys: [
                    "actor_name", "actor", "by", "manager_name", "reviewed_by_name",
                    "approver_name", "approved_by_name", "rejected_by_name", "name",
                ]) ?? ((kind == .approved || kind == .rejected) ? reviewerName : nil)
                return LeaveTimelineEvent(
                    id: AuthParsing.stringValue(item["id"]) ?? "evt_\(idx)",
                    kind: kind,
                    at: at,
                    actorName: actor,
                    reason: AuthParsing.stringValue(item["reason"] ?? item["note"] ?? item["comment"])
                )
            }
        }

        var events: [LeaveTimelineEvent] = [
            LeaveTimelineEvent(
                id: "requested",
                kind: .requested,
                at: createdAt ?? start,
                actorName: nil,
                reason: reason
            ),
        ]
        let decisionAt = reviewedAt ?? createdAt ?? start
        if fallbackStatus == .approved {
            events.append(
                LeaveTimelineEvent(
                    id: "approved",
                    kind: .approved,
                    at: decisionAt,
                    actorName: reviewerName,
                    reason: nil
                )
            )
        } else if fallbackStatus == .rejected {
            events.append(
                LeaveTimelineEvent(
                    id: "rejected",
                    kind: .rejected,
                    at: decisionAt,
                    actorName: reviewerName,
                    reason: reason
                )
            )
        }
        return events
    }

    nonisolated static func personName(_ any: Any?) -> String? {
        guard let any else { return nil }
        if any is NSNull { return nil }
        if any is NSNumber { return nil }
        if let map = any as? [String: Any] {
            if let direct = personName(
                map["name"] ?? map["full_name"] ?? map["fullName"] ?? map["user_name"]
                    ?? map["display_name"] ?? map["username"]
            ) {
                return direct
            }
            let first = AuthParsing.stringValue(map["first_name"] ?? map["firstName"]) ?? ""
            let last = AuthParsing.stringValue(map["last_name"] ?? map["lastName"]) ?? ""
            let combined = "\(first) \(last)".trimmingCharacters(in: .whitespacesAndNewlines)
            if !combined.isEmpty { return combined }
            return personName(map["user"] ?? map["data"] ?? map["person"])
        }
        guard let value = AuthParsing.stringValue(any)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty,
              value.lowercased() != "null",
              value.lowercased() != "manager",
              Int(value) == nil,
              !value.hasPrefix("{"),
              !value.hasPrefix("[")
        else { return nil }
        return value
    }

    nonisolated static func firstPersonName(_ json: [String: Any], keys: [String]) -> String? {
        for key in keys {
            if let name = personName(json[key]) { return name }
        }
        return nil
    }

    nonisolated static func parseReportsToName(_ json: [String: Any]) -> String? {
        let data = (json["data"] as? [String: Any]) ?? json
        let profile = (data["profile"] as? [String: Any]) ?? data
        if let nested = personName(
            data["reports_to"] ?? profile["reports_to"] ?? data["manager"] ?? profile["manager"]
                ?? data["line_manager"] ?? profile["line_manager"]
        ) {
            return nested
        }
        return personName(
            data["reports_to_name"] ?? profile["reports_to_name"]
                ?? data["manager_name"] ?? profile["manager_name"]
        )
    }

    nonisolated static func harvestReviewerName(from requests: [LeaveRequest]) -> String? {
        for req in requests {
            for event in req.timeline where event.kind == .approved || event.kind == .rejected {
                if let name = personName(event.actorName) { return name }
            }
        }
        return nil
    }

    /// Flutter `_mapsFrom` for leave type / balance payloads.
    nonisolated static func extractMaps(_ json: [String: Any], keys: [String]) -> [[String: Any]] {
        func asMaps(_ any: Any?) -> [[String: Any]]? {
            if let list = any as? [[String: Any]] { return list }
            if let list = any as? [Any] {
                let maps = list.compactMap { $0 as? [String: Any] }
                return maps.isEmpty ? nil : maps
            }
            return nil
        }

        var raw: Any? = json["data"] ?? json
        if let map = raw as? [String: Any] {
            for key in keys {
                if let maps = asMaps(map[key]) { return maps }
            }
        }
        if let maps = asMaps(raw) { return maps }
        for key in keys {
            if let maps = asMaps(json[key]) { return maps }
        }
        return []
    }

    nonisolated static func parseTypes(_ json: [String: Any]) -> [LeaveType] {
        let list = extractMaps(json, keys: [
            "types", "leave_types", "balances", "leave_balances", "records", "items",
        ])
        return list.compactMap { item -> LeaveType? in
            let name = AuthParsing.stringValue(
                item["name"] ?? item["title"] ?? item["label"]
                    ?? item["leave_type"] ?? item["leave_type_name"] ?? item["type"]
            ) ?? "Leave"
            let id = AuthParsing.stringValue(
                item["id"] ?? item["leave_type_id"] ?? item["type_id"] ?? item["key"]
            ) ?? name.lowercased().replacingOccurrences(of: " ", with: "_")
            let total = doubleValue(
                item["total"] ?? item["entitled"] ?? item["allocated"] ?? item["quota"]
                    ?? item["days"] ?? item["max_days"]
            ) ?? 0
            let used = doubleValue(item["used"] ?? item["taken"] ?? item["availed"]) ?? 0
            let available = doubleValue(
                item["available"] ?? item["remaining"] ?? item["balance"] ?? item["left"]
            ) ?? max(0, total - used)
            let safeTotal = total > 0 ? total : max(available, 0)
            var safeAvailable = max(0, available)
            if safeTotal > 0, safeAvailable > safeTotal { safeAvailable = safeTotal }
            let reset = AuthParsing.stringValue(
                item["reset_label"] ?? item["resetLabel"] ?? item["reset"]
                    ?? item["quota_reset"] ?? item["reset_message"] ?? item["period_label"]
            ) ?? "Reset after year"
            let requiresDoc = (item["requires_document"] as? Bool)
                ?? (item["require_document"] as? Bool)
                ?? (item["document_required"] as? Bool)
                ?? (item["is_document_required"] as? Bool)
                ?? false
            return LeaveType(
                id: id,
                name: name,
                available: safeAvailable,
                total: safeTotal,
                resetLabel: reset,
                requiresDocument: requiresDoc
            )
        }
    }

    nonisolated static func parseResetLabel(_ json: [String: Any]) -> String? {
        if let data = json["data"] as? [String: Any] {
            return AuthParsing.stringValue(data["reset_label"] ?? data["quota_reset_label"] ?? data["reset"])
        }
        return AuthParsing.stringValue(json["reset_label"] ?? json["quota_reset_label"])
    }

    nonisolated static func parseHolidays(_ json: [String: Any]) -> [LeaveHoliday] {
        parseCompanyCalendarExtras(json).holidays
    }

    /// Flutter `_parseCompanyCalendarExtras` — holidays, birthdays, and other events.
    nonisolated static func parseCompanyCalendarExtras(
        _ json: [String: Any]
    ) -> (holidays: [LeaveHoliday], birthdays: [CalendarBirthday], events: [LeaveHoliday]) {
        var holidays: [LeaveHoliday] = []
        var birthdays: [CalendarBirthday] = []
        var events: [LeaveHoliday] = []
        var seenHoliday = Set<String>()
        var seenBirthday = Set<String>()
        var seenEvent = Set<String>()

        func asDate(_ raw: Any?) -> Date? {
            guard let s = AuthParsing.stringValue(raw) else { return nil }
            if let d = AttendanceFormatters.parseISODate(s) { return d }
            let formats = ["yyyy-MM-dd'T'HH:mm:ssZ", "yyyy-MM-dd HH:mm:ss", "MM-dd", "M/d"]
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            for format in formats {
                f.dateFormat = format
                if let d = f.date(from: s) { return d }
            }
            return ISO8601DateFormatter().date(from: s)
        }

        func typeOf(_ map: [String: Any]) -> String {
            (
                AuthParsing.stringValue(
                    map["type"] ?? map["event_type"] ?? map["eventType"]
                        ?? map["category"] ?? map["kind"] ?? map["event"]
                        ?? map["status"] ?? map["day_status"]
                ) ?? ""
            ).lowercased()
        }

        func nameOf(_ map: [String: Any]) -> String {
            if let nested = map["employee"] as? [String: Any]
                ?? map["user"] as? [String: Any] {
                let n = AuthParsing.stringValue(nested["name"] ?? nested["full_name"] ?? nested["title"])
                if let n, !n.isEmpty { return n }
            }
            return AuthParsing.stringValue(
                map["name"] ?? map["title"] ?? map["label"]
                    ?? map["employee_name"] ?? map["user_name"] ?? map["full_name"]
                    ?? map["person_name"] ?? map["holiday_name"] ?? map["event_name"]
            ) ?? ""
        }

        func addBirthday(month: Int, day: Int, name: String) {
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            let display: String = {
                let lower = trimmed.lowercased()
                if trimmed.isEmpty || lower == "birthday" || lower == "bday" { return "Birthday" }
                return trimmed
            }()
            let key = "\(month)-\(day)-\(display.lowercased())"
            guard seenBirthday.insert(key).inserted else { return }
            birthdays.append(CalendarBirthday(month: month, day: day, name: display))
        }

        func addHoliday(_ date: Date, name: String, days: Int) {
            let iso = LeaveISO.dayString(from: date)
            let key = "\(iso)_\(name.lowercased())"
            guard seenHoliday.insert(key).inserted else { return }
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            holidays.append(
                LeaveHoliday(
                    date: iso,
                    name: trimmed.isEmpty ? "Public Holiday" : trimmed,
                    days: max(1, days)
                )
            )
        }

        func addEvent(_ date: Date, name: String, days: Int) {
            let iso = LeaveISO.dayString(from: date)
            let key = "\(iso)_\(name.lowercased())"
            guard seenEvent.insert(key).inserted else { return }
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            events.append(
                LeaveHoliday(
                    date: iso,
                    name: trimmed.isEmpty ? "Event" : trimmed,
                    days: max(1, days)
                )
            )
        }

        func isBirthday(_ map: [String: Any], type: String, name: String) -> Bool {
            if type.contains("birthday") || type.contains("bday") || type == "dob" { return true }
            if map["is_birthday"] as? Bool == true { return true }
            if "\(map["is_birthday"] ?? "")" == "1" { return true }
            let blob = name.lowercased()
            return blob.contains("birthday") || blob.contains("bday")
        }

        func isHoliday(_ type: String, name: String) -> Bool {
            type.contains("holiday") || type.contains("public")
                || name.lowercased().contains("holiday")
        }

        func consume(_ node: Any?, preferBirthday: Bool = false) {
            if let list = node as? [Any] {
                for item in list { consume(item, preferBirthday: preferBirthday) }
                return
            }
            guard let map = node as? [String: Any] else { return }
            let type = typeOf(map)
            let name = nameOf(map)
            let date = asDate(
                map["date"] ?? map["holiday_date"] ?? map["day"]
                    ?? map["start_date"] ?? map["from_date"] ?? map["birthday"]
                    ?? map["birthday_date"] ?? map["dob"]
            )
            let days = Int(doubleValue(map["days"] ?? map["duration"]) ?? 1)

            if let date {
                let month = Calendar.current.component(.month, from: date)
                let day = Calendar.current.component(.day, from: date)
                if preferBirthday || isBirthday(map, type: type, name: name) {
                    addBirthday(month: month, day: day, name: name)
                } else if isHoliday(type, name: name) || type.isEmpty {
                    // Bare dated rows without type → holiday (Flutter holidays list).
                    if type.isEmpty && !name.isEmpty && !isBirthday(map, type: type, name: name) {
                        if name.lowercased().contains("event") || type.contains("event") {
                            addEvent(date, name: name, days: days)
                        } else {
                            addHoliday(date, name: name, days: days)
                        }
                    } else if isHoliday(type, name: name) || type.isEmpty {
                        addHoliday(date, name: name, days: days)
                    } else {
                        addEvent(date, name: name, days: days)
                    }
                } else if type.contains("event") || type.contains("anniversary") || type.contains("celebration") {
                    addEvent(date, name: name, days: days)
                } else if !name.isEmpty {
                    addEvent(date, name: name, days: days)
                }
            }

            let nestedKeys = [
                "events", "items", "days", "entries", "calendar", "weeks",
                "holidays", "public_holidays", "publicHolidays", "holiday_dates", "holidayDates",
                "birthdays", "birthday_dates", "birthdayDates", "company_holidays",
            ]
            for key in nestedKeys {
                let prefer = key.lowercased().contains("birthday") || preferBirthday
                if let nested = map[key] {
                    consume(nested, preferBirthday: prefer)
                }
            }
        }

        let data = json["data"] ?? json
        consume(data)
        // Also accept top-level arrays under common keys when data is a map.
        if let map = data as? [String: Any] {
            for key in ["holidays", "birthdays", "events", "items", "calendar"] {
                if let nested = map[key] {
                    consume(nested, preferBirthday: key.contains("birthday"))
                }
            }
        }

        holidays.sort { $0.date < $1.date }
        events.sort { $0.date < $1.date }
        birthdays.sort {
            if $0.month != $1.month { return $0.month < $1.month }
            return $0.day < $1.day
        }
        return (holidays, birthdays, events)
    }

    /// Upcoming list for Holidays screen — holidays + birthdays + events.
    func upcomingCalendarListItems(years: Set<Int>) -> [CompanyCalendarListItem] {
        var items: [CompanyCalendarListItem] = []
        for h in holidays {
            guard let d = AttendanceFormatters.parseISODate(h.date),
                  years.contains(Calendar.current.component(.year, from: d))
            else { continue }
            items.append(
                CompanyCalendarListItem(
                    id: "h_\(h.id)",
                    date: h.date,
                    name: h.name,
                    days: h.days,
                    kind: .holiday
                )
            )
        }
        for e in companyEvents {
            guard let d = AttendanceFormatters.parseISODate(e.date),
                  years.contains(Calendar.current.component(.year, from: d))
            else { continue }
            items.append(
                CompanyCalendarListItem(
                    id: "e_\(e.id)",
                    date: e.date,
                    name: e.name,
                    days: e.days,
                    kind: .event
                )
            )
        }
        for year in years.sorted() {
            for b in birthdays {
                guard let iso = b.isoDate(in: year) else { continue }
                items.append(
                    CompanyCalendarListItem(
                        id: "b_\(year)_\(b.id)",
                        date: iso,
                        name: b.name,
                        days: 1,
                        kind: .birthday
                    )
                )
            }
        }
        return items.sorted { $0.date < $1.date }
    }

    func birthdaysMatching(day: Date) -> [CalendarBirthday] {
        birthdays.filter { $0.matches(day: day) }
    }

    func eventsOn(day: Date) -> [LeaveHoliday] {
        let iso = AttendanceViewModel.dayString(from: day)
        return companyEvents.filter { $0.date == iso }
    }

    /// Load calendar extras for a specific month (Flutter month query).
    func loadCalendarMonth(_ month: Date) async {
        let key = AttendanceViewModel.yearMonthString(from: month)
        guard let json = try? await client.get(
            APIConstants.Endpoints.companyCalendar,
            query: ["month": key]
        ) else { return }
        let extras = Self.parseCompanyCalendarExtras(json)
        // Merge rather than replace so year list stays complete.
        var holidayById = Dictionary(uniqueKeysWithValues: holidays.map { ($0.id, $0) })
        for h in extras.holidays { holidayById[h.id] = h }
        holidays = holidayById.values.sorted { $0.date < $1.date }

        var birthdayById = Dictionary(uniqueKeysWithValues: birthdays.map { ($0.id, $0) })
        for b in extras.birthdays { birthdayById[b.id] = b }
        birthdays = birthdayById.values.sorted {
            if $0.month != $1.month { return $0.month < $1.month }
            return $0.day < $1.day
        }

        var eventById = Dictionary(uniqueKeysWithValues: companyEvents.map { ($0.id, $0) })
        for e in extras.events { eventById[e.id] = e }
        companyEvents = eventById.values.sorted { $0.date < $1.date }
    }

    nonisolated static func mergePreservingLocals(remote: [LeaveRequest], local: [LeaveRequest]) -> [LeaveRequest] {
        let remoteIds = Set(remote.map(\.id))
        let keepLocal = local.filter { !remoteIds.contains($0.id) }
        return remote + keepLocal
    }

    nonisolated static func mergeTypes(primary: [LeaveType], fallback: [LeaveType]) -> [LeaveType] {
        if primary.isEmpty { return fallback }
        var byId = Dictionary(uniqueKeysWithValues: fallback.map { ($0.id, $0) })
        for type in primary {
            if var existing = byId[type.id] {
                existing.available = type.available
                if type.total > 0 { existing.total = type.total }
                if !type.resetLabel.isEmpty { existing.resetLabel = type.resetLabel }
                existing.requiresDocument = type.requiresDocument || existing.requiresDocument
                byId[type.id] = existing
            } else {
                byId[type.id] = type
            }
        }
        // Preserve preferred order from primary, then leftovers.
        var ordered: [LeaveType] = []
        var seen = Set<String>()
        for type in primary {
            if let merged = byId[type.id], seen.insert(type.id).inserted {
                ordered.append(merged)
            }
        }
        for type in fallback where seen.insert(type.id).inserted {
            ordered.append(byId[type.id] ?? type)
        }
        return ordered
    }

    nonisolated static func doubleValue(_ any: Any?) -> Double? {
        if let d = any as? Double { return d }
        if let i = any as? Int { return Double(i) }
        if let n = any as? NSNumber { return n.doubleValue }
        if let s = any as? String { return Double(s) }
        return nil
    }
}
