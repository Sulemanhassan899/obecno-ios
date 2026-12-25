import Foundation
import UIKit

enum DeviceApprovalState: Equatable {
    case approved
    case unregistered
    case blocked
    case pending
    case unknown
}

struct EmployeeDevice: Identifiable, Equatable, Codable {
    var id: String
    var deviceId: String
    var name: String
    var model: String
    var manufacturer: String
    var os: String
    var platform: String
    var status: String
    var isCurrent: Bool
    var lastActive: Date?
    var requestedAt: Date?
    var actionedBy: String?

    var displayName: String {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !n.isEmpty { return n }
        let m = model.trimmingCharacters(in: .whitespacesAndNewlines)
        return m.isEmpty ? "Device" : m
    }

    var isPending: Bool {
        let s = status.lowercased()
        return s.contains("pending") || s.contains("waiting") || s.contains("requested")
    }

    var isApproved: Bool {
        let s = status.lowercased()
        return s.contains("approved") || s == "active" || s.contains("trusted")
    }

    var isBlocked: Bool {
        status.lowercased().contains("blocked") || status.lowercased().contains("denied")
    }

    var isRejected: Bool {
        status.lowercased().contains("reject")
    }

    var statusLabel: String {
        if isPending { return "Pending" }
        if isBlocked { return "Blocked" }
        if isRejected { return "Rejected" }
        if isApproved { return "Active" }
        let t = status.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? "Unknown" : t.capitalized
    }

    var showDeleteRequest: Bool { isPending }

    var cardTimestamp: Date { requestedAt ?? lastActive ?? Date() }

    var platformIcon: String {
        let blob = "\(platform) \(os) \(manufacturer) \(name) \(model)".lowercased()
        if blob.contains("ios") || blob.contains("iphone") || blob.contains("ipad") || blob.contains("apple") {
            return ObecnoAsset.apple
        }
        if blob.contains("android") || blob.contains("samsung") {
            return ObecnoAsset.android
        }
        return ObecnoAsset.desktop
    }

    var actionedByLabel: String? {
        guard let actionedBy = actionedBy?.trimmingCharacters(in: .whitespacesAndNewlines),
              !actionedBy.isEmpty,
              !isPending
        else { return nil }
        if isApproved { return "Approved by: \(actionedBy)" }
        if isRejected { return "Rejected by: \(actionedBy)" }
        if isBlocked { return "Blocked by: \(actionedBy)" }
        return nil
    }

    func matchesDeviceId(_ currentDeviceId: String) -> Bool {
        let current = currentDeviceId.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !current.isEmpty else { return false }
        if deviceId.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == current { return true }
        if id.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == current { return true }
        return false
    }

    func matchesPhysicalDevice(
        currentDeviceId: String,
        model: String,
        manufacturer: String,
        platform: String,
        name: String
    ) -> Bool {
        if matchesDeviceId(currentDeviceId) { return true }
        let myPlatform = self.platform.lowercased()
        let otherPlatform = platform.lowercased()
        let platformOk =
            myPlatform.isEmpty
            || otherPlatform.isEmpty
            || myPlatform.contains(otherPlatform)
            || otherPlatform.contains(myPlatform)
            || (myPlatform.contains("ios") && otherPlatform.contains("ios"))
            || (myPlatform.contains("iphone") && otherPlatform.contains("ios"))
        guard platformOk else { return false }

        let myModel = self.model.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let otherModel = model.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !myModel.isEmpty, !otherModel.isEmpty, myModel == otherModel { return true }

        let myName = displayName.lowercased()
        let otherName = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !myName.isEmpty, !otherName.isEmpty, myName == otherName { return true }

        let myMfg = self.manufacturer.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let otherMfg = manufacturer.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !myMfg.isEmpty, !otherMfg.isEmpty, myMfg == otherMfg, !myModel.isEmpty, myModel == otherModel {
            return true
        }
        return false
    }

    func withCurrentFlag(_ value: Bool) -> EmployeeDevice {
        guard isCurrent != value else { return self }
        var copy = self
        copy.isCurrent = value
        return copy
    }
}

/// Flutter `DeviceInfoService` — persistent UUID for `device_id` / `mac_address`.
enum DeviceIdentityService {
    private static let key = "device_module_persistent_device_id"
    private static var cachedId: String?

    static func persistentDeviceId() -> String {
        if let cachedId, !cachedId.isEmpty { return cachedId }
        if let existing = KeychainStore.get(key), !existing.isEmpty {
            cachedId = existing
            return existing
        }
        let generated = UUID().uuidString.lowercased()
        try? KeychainStore.set(generated, forKey: key)
        cachedId = generated
        return generated
    }

    static func snapshot() -> (
        deviceId: String,
        deviceName: String,
        model: String,
        manufacturer: String,
        os: String,
        osVersion: String,
        platform: String,
        appVersion: String,
        timezone: String,
        deviceDetails: String
    ) {
        let device = UIDevice.current
        let deviceId = persistentDeviceId()
        let model = device.model
        let manufacturer = "Apple"
        let osVersion = device.systemVersion
        let name = device.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "iPhone"
            : device.name
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let displayModel = "\(manufacturer) \(model)"
        return (
            deviceId: deviceId,
            deviceName: name,
            model: model,
            manufacturer: manufacturer,
            os: "ios",
            osVersion: osVersion,
            platform: "ios",
            appVersion: version,
            timezone: TimeZone.current.identifier,
            deviceDetails: "\(displayModel) | iOS \(osVersion)"
        )
    }
}

/// Lightweight offline cache for linked devices (Flutter `device_cache_service`).
enum DeviceOfflineCache {
    private static func key(_ userId: String) -> String { "device_module_cached_devices_\(userId)" }

    static func save(_ devices: [EmployeeDevice], userId: String) {
        guard let data = try? JSONEncoder().encode(devices) else { return }
        UserDefaults.standard.set(data, forKey: key(userId))
    }

    static func load(userId: String) -> [EmployeeDevice] {
        guard let data = UserDefaults.standard.data(forKey: key(userId)),
              let decoded = try? JSONDecoder().decode([EmployeeDevice].self, from: data)
        else { return [] }
        return decoded
    }

    static func clear(userId: String) {
        UserDefaults.standard.removeObject(forKey: key(userId))
    }
}

@MainActor
@Observable
final class DeviceViewModel {
    private let client: APIClient
    private(set) var devices: [EmployeeDevice] = []
    private(set) var approvalState: DeviceApprovalState = .unknown
    private(set) var message: String?
    private(set) var currentDeviceId: String?
    private(set) var isSendingRequest = false
    private(set) var isLoading = false
    private(set) var hasError = false
    private(set) var deletingIds: Set<String> = []
    /// Flutter AlertsProvider observes device approval transitions.
    var onApprovalStateChanged: ((DeviceApprovalState, String) -> Void)?
    var userIdProvider: () -> String? = { nil }

    /// Flutter `_registeredFallback` — keep pending card if GET omits this phone.
    private var registeredFallback: EmployeeDevice?
    /// Flutter `_sessionRegisterFingerprint` — avoid duplicate POST in-session.
    private var sessionRegisterFingerprint: String?

    init(client: APIClient = .shared) {
        self.client = client
        currentDeviceId = DeviceIdentityService.persistentDeviceId()
    }

    func clearLocalState(userId: String?) {
        devices = []
        approvalState = .unknown
        message = nil
        hasError = false
        isLoading = false
        registeredFallback = nil
        sessionRegisterFingerprint = nil
        if let userId, !userId.isEmpty {
            DeviceOfflineCache.clear(userId: userId)
        }
    }

    /// Flutter `loadLinkedDevices` — GET, auto-register if this phone missing, GET again.
    func loadLinkedDevices() async {
        isLoading = true
        hasError = false
        message = nil
        defer { isLoading = false }

        await refreshDevices()
        let info = DeviceIdentityService.snapshot()
        let listed = listedCurrent(info: info)
        if shouldSkipRegister(match: listed, deviceId: info.deviceId) {
            sessionRegisterFingerprint = info.deviceId
            return
        }

        do {
            _ = try await client.post(APIConstants.Endpoints.devices, body: registerBody())
            registeredFallback = pendingFallbackDevice(info: info)
            sessionRegisterFingerprint = info.deviceId
            message = "Request sent. Waiting for approval."
        } catch {
            // Already registered / blocked — still refresh list.
            message = nil
        }
        await refreshDevices()
        mergeRegisteredFallback(currentId: info.deviceId)
    }

    /// Flutter blocked-screen / AppGuard — GET list only (no register side effect).
    func refreshDevices() async {
        let userId = userIdProvider()
        let info = DeviceIdentityService.snapshot()
        currentDeviceId = info.deviceId
        do {
            let json = try await client.get(APIConstants.Endpoints.devices)
            let parsed = Self.parse(json)
            let decorated = Self.markCurrentDevice(parsed, info: info)
            applyList(decorated, userId: userId)
            mergeRegisteredFallback(currentId: info.deviceId)
            hasError = false
            if message?.contains("Request sent") != true {
                message = nil
            }
        } catch is CancellationError {
            return
        } catch APIError.cancelled {
            return
        } catch let urlError as URLError where urlError.code == .cancelled {
            return
        } catch {
            if Task.isCancelled { return }
            hasError = true
            if let userId, devices.isEmpty {
                let cached = DeviceOfflineCache.load(userId: userId)
                if !cached.isEmpty {
                    applyList(Self.markCurrentDevice(cached, info: info), userId: nil, fromCache: true)
                    hasError = false
                    return
                }
            }
            message = error.localizedDescription
            if devices.isEmpty { approvalState = .unknown }
        }
    }

    /// Register / re-request approval (Flutter “Send request”).
    func sendRequest() async {
        isSendingRequest = true
        defer { isSendingRequest = false }
        let info = DeviceIdentityService.snapshot()
        do {
            _ = try await client.post(
                APIConstants.Endpoints.devices,
                body: registerBody()
            )
            registeredFallback = pendingFallbackDevice(info: info)
            sessionRegisterFingerprint = info.deviceId
            message = "Request sent. Waiting for approval."
        } catch {
            message = error.localizedDescription
        }
        await refreshDevices()
        mergeRegisteredFallback(currentId: info.deviceId)
    }

    func refreshAndRegister() async {
        let info = DeviceIdentityService.snapshot()
        await refreshDevices()
        let listed = listedCurrent(info: info)
        if shouldSkipRegister(match: listed, deviceId: info.deviceId) {
            sessionRegisterFingerprint = info.deviceId
            return
        }
        do {
            _ = try await client.post(
                APIConstants.Endpoints.devices,
                body: registerBody()
            )
            registeredFallback = pendingFallbackDevice(info: info)
            sessionRegisterFingerprint = info.deviceId
        } catch {
            // Already registered is fine — continue to list.
        }
        await refreshDevices()
        mergeRegisteredFallback(currentId: info.deviceId)
    }

    func deleteDevice(_ device: EmployeeDevice) async -> Bool {
        let key = device.id
        guard !key.isEmpty, !deletingIds.contains(key) else { return false }
        deletingIds.insert(key)
        defer { deletingIds.remove(key) }

        var ok = false
        if (try? await client.delete("\(APIConstants.Endpoints.devices)/\(key)")) != nil {
            ok = true
        } else if (try? await client.post(
            "\(APIConstants.Endpoints.devices)/\(key)/delete",
            body: [:]
        )) != nil {
            ok = true
        } else if (try? await client.post(
            APIConstants.Endpoints.devices,
            body: ["id": key, "action": "delete"]
        )) != nil {
            ok = true
        }

        if ok, registeredFallback?.id == device.id || registeredFallback?.deviceId == device.deviceId {
            registeredFallback = nil
        }
        await refreshDevices()
        if ok {
            message = nil
        } else if message == nil {
            message = "Failed to delete device request."
        }
        return ok
    }

    func deleteDevice(id: String) async {
        if let device = devices.first(where: { $0.id == id }) {
            _ = await deleteDevice(device)
        } else {
            _ = try? await client.delete("\(APIConstants.Endpoints.devices)/\(id)")
            await refreshDevices()
        }
    }

    /// Flutter Linked Devices sort: pending first, then current, then name.
    var sortedDevices: [EmployeeDevice] {
        devices.sorted { a, b in
            if a.isPending != b.isPending { return a.isPending && !b.isPending }
            if a.isCurrent != b.isCurrent { return a.isCurrent && !b.isCurrent }
            return a.displayName.localizedCaseInsensitiveCompare(b.displayName) == .orderedAscending
        }
    }

    // MARK: - Private

    private func applyList(
        _ list: [EmployeeDevice],
        userId: String?,
        fromCache: Bool = false
    ) {
        devices = list
        if let userId, !fromCache {
            DeviceOfflineCache.save(list, userId: userId)
        }
        let info = DeviceIdentityService.snapshot()
        let current = listedCurrent(info: info) ?? list.first(where: \.isCurrent) ?? list.first
        currentDeviceId = info.deviceId
        let previous = approvalState
        approvalState = Self.mapStatus(current?.status)
        if approvalState == .blocked {
            message = "This device is blocked."
        }
        if previous != approvalState {
            onApprovalStateChanged?(
                approvalState,
                current?.displayName ?? UIDevice.current.name
            )
        }
    }

    private func listedCurrent(info: (
        deviceId: String,
        deviceName: String,
        model: String,
        manufacturer: String,
        os: String,
        osVersion: String,
        platform: String,
        appVersion: String,
        timezone: String,
        deviceDetails: String
    )) -> EmployeeDevice? {
        if let flagged = devices.first(where: \.isCurrent) { return flagged }
        return Self.pickCurrent(devices, info: info)
    }

    private func shouldSkipRegister(match: EmployeeDevice?, deviceId: String) -> Bool {
        if let match, match.isApproved || match.isPending { return true }
        if let match, match.isBlocked || match.isRejected { return false }
        return !deviceId.isEmpty && sessionRegisterFingerprint == deviceId
    }

    private func mergeRegisteredFallback(currentId: String) {
        guard let fallback = registeredFallback else { return }
        let already = devices.contains {
            $0.matchesDeviceId(currentId)
                || (!fallback.id.isEmpty && $0.id == fallback.id)
                || (!fallback.deviceId.isEmpty && $0.deviceId == fallback.deviceId)
        }
        if already {
            registeredFallback = nil
            return
        }
        var merged = devices
        merged.insert(fallback.withCurrentFlag(true), at: 0)
        devices = Self.markCurrentDevice(merged, info: DeviceIdentityService.snapshot())
    }

    private func pendingFallbackDevice(info: (
        deviceId: String,
        deviceName: String,
        model: String,
        manufacturer: String,
        os: String,
        osVersion: String,
        platform: String,
        appVersion: String,
        timezone: String,
        deviceDetails: String
    )) -> EmployeeDevice {
        EmployeeDevice(
            id: info.deviceId,
            deviceId: info.deviceId,
            name: info.deviceName,
            model: info.model,
            manufacturer: info.manufacturer,
            os: info.os,
            platform: info.platform,
            status: "pending",
            isCurrent: true,
            lastActive: nil,
            requestedAt: Date(),
            actionedBy: nil
        )
    }

    private func registerBody() -> [String: Any] {
        let info = DeviceIdentityService.snapshot()
        return [
            "device_name": info.deviceName,
            "device_details": info.deviceDetails,
            "mac_address": info.deviceId,
            "device_id": info.deviceId,
            "model": info.model,
            "manufacturer": info.manufacturer,
            "os": info.os,
            "os_version": info.osVersion,
            "sdk_version": "",
            "platform": info.platform,
            "app_version": info.appVersion,
            "timezone": info.timezone,
        ]
    }

    static func mapStatus(_ status: String?) -> DeviceApprovalState {
        switch (status ?? "").lowercased() {
        case "approved", "active", "trusted": return .approved
        case "blocked", "denied", "rejected": return .blocked
        case "pending", "waiting", "requested": return .pending
        case "": return .unregistered
        default: return .unknown
        }
    }

    /// Flutter `DeviceModel.listFromEnvelope` — walk nested pending/approved/etc.
    static func parse(_ json: [String: Any]) -> [EmployeeDevice] {
        var collected: [EmployeeDevice] = []
        var seen = Set<String>()

        func add(_ device: EmployeeDevice) {
            let key = [device.id, device.deviceId, device.name]
                .filter { !$0.isEmpty }
                .joined(separator: "|")
            guard !key.isEmpty, seen.insert(key).inserted else { return }
            collected.append(device)
        }

        func walk(_ node: Any?, depth: Int) {
            guard let node, depth <= 8 else { return }
            if let list = node as? [Any] {
                for item in list { walk(item, depth: depth + 1) }
                return
            }
            guard let map = node as? [String: Any] else { return }
            if looksLikeDevice(map), let device = parseDevice(map) {
                add(device)
            }
            for value in map.values {
                if value is [String: Any] || value is [Any] {
                    walk(value, depth: depth + 1)
                }
            }
        }

        walk(json, depth: 0)
        return collected
    }

    private static func looksLikeDevice(_ map: [String: Any]) -> Bool {
        if map["devices"] is [Any]
            || map["permission_items"] is [Any]
            || map["members"] is [Any]
            || map["employees"] is [Any]
            || map["pending"] is [Any]
            || map["approved"] is [Any]
            || map["blocked"] is [Any]
            || map["rejected"] is [Any]
        {
            return false
        }
        let hasIdentity =
            map["mac_address"] != nil
            || map["device_id"] != nil
            || map["device_name"] != nil
            || map["approval_status"] != nil
            || map["is_approved"] != nil
            || map["is_current"] != nil
        if hasIdentity {
            let name = AuthParsing.stringValue(map["name"] ?? map["device_name"]) ?? ""
            let deviceId = AuthParsing.stringValue(map["device_id"] ?? map["mac_address"]) ?? ""
            let model = AuthParsing.stringValue(map["model"]) ?? ""
            let id = AuthParsing.stringValue(map["id"] ?? map["device_pk"]) ?? ""
            if !name.isEmpty || !deviceId.isEmpty || !model.isEmpty || !id.isEmpty { return true }
            if map["device"] is String || map["device"] is [String: Any] { return true }
        }
        if map["device"] is String || map["device"] is [String: Any] { return true }
        let name = AuthParsing.stringValue(map["name"]) ?? ""
        guard !name.isEmpty else { return false }
        return map["platform"] != nil
            || map["os"] != nil
            || map["model"] != nil
            || map["manufacturer"] != nil
            || map["last_active"] != nil
            || map["last_used"] != nil
    }

    private static func parseDevice(_ item: [String: Any]) -> EmployeeDevice? {
        let nested = item["device"] as? [String: Any]
        let id = AuthParsing.stringValue(item["id"] ?? item["device_pk"]) ?? ""
        let deviceId = AuthParsing.stringValue(
            item["device_id"] ?? item["mac_address"] ?? item["uuid"]
        ) ?? id
        guard !id.isEmpty || !deviceId.isEmpty else { return nil }

        let approvalStatus = AuthParsing.stringValue(item["approval_status"])
        let deviceStatus = AuthParsing.stringValue(item["device_status"] ?? item["state"])
        let rawStatus = AuthParsing.stringValue(item["status"])
        let rawIsNumeric = rawStatus.flatMap { Int($0) } != nil
        let status = approvalStatus
            ?? deviceStatus
            ?? (rawIsNumeric ? nil : rawStatus)
            ?? ""

        var name = AuthParsing.stringValue(
            item["name"] ?? item["device_name"] ?? nested?["name"] ?? nested?["device_name"]
        ) ?? ""
        if name.isEmpty, let details = AuthParsing.stringValue(item["device_details"] ?? item["deviceDetails"]) {
            name = details.split(separator: "|").first.map(String.init)?.trimmingCharacters(in: .whitespaces)
                ?? details
        }
        if name.isEmpty, let nestedName = item["device"] as? String {
            name = nestedName
        }

        let approvedFlag = boolValue(item["is_approved"] ?? item["approved"])
        let resolvedStatus: String = {
            if !status.isEmpty { return status }
            return approvedFlag ? "approved" : ""
        }()

        return EmployeeDevice(
            id: id.isEmpty ? deviceId : id,
            deviceId: deviceId.isEmpty ? id : deviceId,
            name: name,
            model: AuthParsing.stringValue(item["model"]) ?? "",
            manufacturer: AuthParsing.stringValue(item["manufacturer"]) ?? "",
            os: AuthParsing.stringValue(item["os"]) ?? "",
            platform: AuthParsing.stringValue(item["platform"] ?? item["os"]) ?? "",
            status: resolvedStatus,
            isCurrent: boolValue(item["is_current"] ?? item["isCurrent"] ?? item["current"]),
            lastActive: parseDate(
                item["last_active"] ?? item["last_used"] ?? item["updated_at"] ?? item["updatedAt"]
            ),
            requestedAt: parseDate(
                item["requested_at"]
                    ?? item["request_date"]
                    ?? item["created_at"]
                    ?? item["createdAt"]
                    ?? item["registered_at"]
                    ?? nested?["created_at"]
            ),
            actionedBy: AuthParsing.stringValue(
                item["actioned_by_name"]
                    ?? item["approved_by_name"]
                    ?? item["rejected_by_name"]
                    ?? item["blocked_by_name"]
                    ?? item["actioned_by"]
                    ?? item["approved_by"]
            )
        )
    }

    static func markCurrentDevice(
        _ devices: [EmployeeDevice],
        info: (
            deviceId: String,
            deviceName: String,
            model: String,
            manufacturer: String,
            os: String,
            osVersion: String,
            platform: String,
            appVersion: String,
            timezone: String,
            deviceDetails: String
        )
    ) -> [EmployeeDevice] {
        guard !devices.isEmpty else { return devices }
        guard let current = pickCurrent(devices, info: info) else {
            return devices.map { $0.withCurrentFlag(false) }
        }
        return devices.map { device in
            let sameRow =
                (!device.id.isEmpty && device.id == current.id)
                || (
                    !device.deviceId.isEmpty
                        && device.deviceId == current.deviceId
                        && (device.id == current.id || device.id.isEmpty || current.id.isEmpty)
                )
            return device.withCurrentFlag(sameRow)
        }
    }

    static func pickCurrent(
        _ devices: [EmployeeDevice],
        info: (
            deviceId: String,
            deviceName: String,
            model: String,
            manufacturer: String,
            os: String,
            osVersion: String,
            platform: String,
            appVersion: String,
            timezone: String,
            deviceDetails: String
        )
    ) -> EmployeeDevice? {
        let matches = devices.filter {
            $0.matchesPhysicalDevice(
                currentDeviceId: info.deviceId,
                model: info.model,
                manufacturer: info.manufacturer,
                platform: info.platform,
                name: info.deviceName
            )
        }
        guard !matches.isEmpty else { return nil }

        func rank(_ d: EmployeeDevice) -> Int {
            let idMatch = d.matchesDeviceId(info.deviceId)
            if idMatch && d.isApproved { return 0 }
            if d.isApproved { return 1 }
            if idMatch && d.isPending { return 2 }
            if idMatch { return 3 }
            if d.isPending { return 4 }
            return 5
        }

        return matches.sorted { a, b in
            let ra = rank(a)
            let rb = rank(b)
            if ra != rb { return ra < rb }
            let aTime = a.lastActive ?? a.requestedAt ?? .distantPast
            let bTime = b.lastActive ?? b.requestedAt ?? .distantPast
            return aTime > bTime
        }.first
    }

    private static func boolValue(_ raw: Any?) -> Bool {
        if let b = raw as? Bool { return b }
        if let n = raw as? NSNumber { return n.boolValue }
        if let s = AuthParsing.stringValue(raw)?.lowercased() {
            return s == "1" || s == "true" || s == "yes" || s == "approved"
        }
        return false
    }

    private static func parseDate(_ raw: Any?) -> Date? {
        guard let s = AuthParsing.stringValue(raw) else { return nil }
        let formats = [
            "yyyy-MM-dd'T'HH:mm:ssZ",
            "yyyy-MM-dd'T'HH:mm:ss.SSSZ",
            "yyyy-MM-dd HH:mm:ss",
            "yyyy-MM-dd",
        ]
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        for format in formats {
            formatter.dateFormat = format
            if let date = formatter.date(from: s) { return date }
        }
        if let iso = ISO8601DateFormatter().date(from: s) { return iso }
        return nil
    }
}
