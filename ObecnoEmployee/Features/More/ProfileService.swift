import Foundation
import UIKit

struct ProfileFieldItem: Identifiable, Codable, Equatable {
    var id: String { "\(label)_\(value)" }
    var label: String
    var value: String
}

struct EmployeeProfile: Codable, Equatable {
    var id: String
    var name: String
    var email: String
    var phone: String?
    var photoUrl: String?
    var designation: String?
    var employeeCode: String?
    var address: String?
    var department: String?
    var reportsToName: String?
    var joiningDate: String?
    var profileFields: [ProfileFieldItem]

    static func parse(_ json: [String: Any]) -> EmployeeProfile? {
        let root = (json["data"] as? [String: Any]) ?? json
        let profile = (root["profile"] as? [String: Any]) ?? root
        let id = AuthParsing.stringValue(profile["id"] ?? profile["user_id"] ?? root["id"]) ?? ""
        let name = AuthParsing.stringValue(profile["name"] ?? profile["full_name"]) ?? ""
        let email = AuthParsing.stringValue(profile["email"]) ?? ""
        guard !id.isEmpty || !email.isEmpty || !name.isEmpty else { return nil }

        var fields: [ProfileFieldItem] = []
        if let raw = profile["profile_fields"] as? [[String: Any]] {
            fields = raw.compactMap { item in
                let label = AuthParsing.stringValue(item["label"] ?? item["title"] ?? item["name"]) ?? ""
                let value = AuthParsing.stringValue(item["value"] ?? item["display"]) ?? "—"
                guard !label.isEmpty else { return nil }
                return ProfileFieldItem(label: label, value: value)
            }
        }

        // Flutter: `json['photo_url'] ?? profile['photo']` (+ common aliases / nested user).
        let user = (root["user"] as? [String: Any]) ?? (profile["user"] as? [String: Any])
        let photoRaw = AuthParsing.stringValue(
            root["photo_url"]
                ?? profile["photo_url"]
                ?? profile["photo"]
                ?? root["photo"]
                ?? user?["photo_url"]
                ?? user?["photo"]
                ?? profile["avatar"]
                ?? root["avatar"]
                ?? profile["profile_photo"]
                ?? root["profile_photo"]
                ?? profile["image"]
                ?? root["image"]
                ?? profile["image_url"]
                ?? root["image_url"]
        )
        return EmployeeProfile(
            id: id.isEmpty ? email : id,
            name: name.isEmpty ? "Employee" : name,
            email: email,
            phone: AuthParsing.stringValue(profile["phone"] ?? profile["mobile"]),
            photoUrl: Self.absoluteURL(photoRaw),
            designation: AuthParsing.stringValue(profile["designation"] ?? profile["title"] ?? profile["job_title"]),
            employeeCode: AuthParsing.stringValue(profile["employee_code"] ?? profile["code"]),
            address: AuthParsing.stringValue(profile["address"]),
            department: AuthParsing.stringValue(profile["department"] ?? profile["department_name"]),
            reportsToName: AuthParsing.stringValue(
                profile["reports_to_name"] ?? profile["reports_to"] ?? profile["manager_name"]
            ),
            joiningDate: AuthParsing.stringValue(profile["joining_date"] ?? profile["date_of_joining"]),
            profileFields: fields
        )
    }

    /// Flutter `EmployeeProfileModel._absoluteUrl`.
    static func absoluteURL(_ raw: String?) -> String? {
        guard var path = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !path.isEmpty else {
            return nil
        }
        if path.hasPrefix("http://") || path.hasPrefix("https://") { return path }
        while path.hasPrefix("/") { path = String(path.dropFirst()) }
        let base = APIConstants.baseURL.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return "\(base)/\(path)"
    }
}

enum ProfileCacheService {
    private static func profileKey(_ userId: String) -> String {
        "profile_module_cached_profile_\(userId)"
    }

    private static func photoDirectory() throws -> URL {
        let docs = try FileManager.default.url(
            for: .documentDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let dir = docs.appendingPathComponent("profile_photos", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func photoFileURL(userId: String) -> URL? {
        try? photoDirectory().appendingPathComponent("\(userId).jpg")
    }

    static func cacheProfile(_ profile: EmployeeProfile, userId: String) {
        try? KeychainStore.setJSON(profile, forKey: profileKey(userId))
    }

    static func cachedProfile(userId: String) -> EmployeeProfile? {
        KeychainStore.getJSON(EmployeeProfile.self, forKey: profileKey(userId))
    }

    static func cachePhotoBytes(_ bytes: Data, userId: String) -> URL? {
        guard let url = photoFileURL(userId: userId) else { return nil }
        do {
            try bytes.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    static func cachedPhotoData(userId: String) -> Data? {
        guard let url = photoFileURL(userId: userId),
              FileManager.default.fileExists(atPath: url.path)
        else { return nil }
        return try? Data(contentsOf: url)
    }

    static func clear(userId: String) {
        KeychainStore.remove(profileKey(userId))
        if let url = photoFileURL(userId: userId) {
            try? FileManager.default.removeItem(at: url)
        }
    }

    /// Flutter `cachePhotoFromUrl` — plain GET first (CDN often rejects Authorization).
    static func cachePhotoFromURL(_ urlString: String?, userId: String) async {
        guard let urlString, let url = URL(string: urlString) else { return }
        let plain = await fetchPhotoData(url: url, authorized: false)
        if let plain {
            _ = cachePhotoBytes(plain, userId: userId)
            return
        }
        if let authed = await fetchPhotoData(url: url, authorized: true) {
            _ = cachePhotoBytes(authed, userId: userId)
        }
    }

    private static func fetchPhotoData(url: URL, authorized: Bool) async -> Data? {
        do {
            var request = URLRequest(url: url)
            request.timeoutInterval = 12
            if authorized, let auth = await TokenService.shared.authorizationHeader() {
                request.setValue(auth, forHTTPHeaderField: "Authorization")
            }
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse,
                  (200..<300).contains(http.statusCode),
                  !data.isEmpty,
                  UIImage(data: data) != nil
            else { return nil }
            return data
        } catch {
            return nil
        }
    }
}

@MainActor
@Observable
final class ProfileViewModel {
    private let client: APIClient
    private(set) var profile: EmployeeProfile?
    private(set) var photoImage: UIImage?
    private(set) var isLoading = false
    private(set) var isUploadingPhoto = false
    private(set) var message: String?
    private(set) var permissions: [PermissionItem] = []
    /// Flutter `photoCacheBuster` — forces avatar refresh after upload.
    private(set) var photoVersion = 0

    var displayPhotoURL: URL? {
        guard var raw = profile?.photoUrl, !raw.isEmpty else { return nil }
        let separator = raw.contains("?") ? "&" : "?"
        raw = "\(raw)\(separator)v=\(photoVersion)"
        return URL(string: raw)
    }

    var hasPhoto: Bool {
        photoImage != nil || (profile?.photoUrl?.isEmpty == false)
    }

    init(client: APIClient = .shared) {
        self.client = client
    }

    func resetForLogout() {
        profile = nil
        photoImage = nil
        permissions = []
        message = nil
        isLoading = false
        isUploadingPhoto = false
        photoVersion = 0
    }

    func load(userId: String, fallbackUser: AuthUser?) async {
        isLoading = true
        defer { isLoading = false }

        // Prefer disk photo even if network profile fails (Flutter local cache).
        refreshLocalPhoto(userId: userId)

        if let cached = ProfileCacheService.cachedProfile(userId: userId) {
            profile = cached
            refreshLocalPhoto(userId: userId)
        } else if let fallbackUser {
            profile = EmployeeProfile(
                id: fallbackUser.id,
                name: fallbackUser.name,
                email: fallbackUser.email,
                phone: nil,
                photoUrl: fallbackUser.photoUrl,
                designation: nil,
                employeeCode: nil,
                address: nil,
                department: fallbackUser.department,
                reportsToName: nil,
                joiningDate: fallbackUser.joiningDate,
                profileFields: []
            )
        }

        do {
            let json = try await client.get(APIConstants.Endpoints.employeeProfile)
            if var parsed = EmployeeProfile.parse(json) {
                if parsed.photoUrl == nil {
                    parsed.photoUrl = fallbackUser?.photoUrl ?? profile?.photoUrl
                }
                profile = parsed
                ProfileCacheService.cacheProfile(parsed, userId: userId)
                await refreshRemotePhoto(userId: userId)
            } else if profile?.photoUrl != nil {
                await refreshRemotePhoto(userId: userId)
            }
        } catch {
            if profile == nil {
                message = error.localizedDescription
            } else {
                await refreshRemotePhoto(userId: userId)
            }
        }

        await loadPermissions()
    }

    private func refreshRemotePhoto(userId: String) async {
        if let url = profile?.photoUrl {
            await ProfileCacheService.cachePhotoFromURL(url, userId: userId)
        }
        refreshLocalPhoto(userId: userId)
        photoVersion += 1
    }

    func loadPermissions() async {
        do {
            let json = try await client.get(APIConstants.Endpoints.permissions)
            let list = (json["data"] as? [[String: Any]])
                ?? (json["permissions"] as? [[String: Any]])
                ?? []
            permissions = list.compactMap { item in
                guard let key = AuthParsing.stringValue(item["key"] ?? item["permission"] ?? item["name"])
                else { return nil }
                return PermissionItem(
                    key: key,
                    value: AuthParsing.stringValue(item["value"] ?? item["status"] ?? item["label"])
                )
            }
        } catch {
            // Keep auth-cached permissions if any.
        }
    }

    func updatePhoto(jpegData: Data, userId: String, fileName: String = "photo.jpg") async -> Bool {
        isUploadingPhoto = true
        defer { isUploadingPhoto = false }
        let previousImage = photoImage
        let previousBytes = ProfileCacheService.cachedPhotoData(userId: userId)
        let compressed = ProfileImageCompressor.compress(jpegData) ?? jpegData
        photoImage = UIImage(data: compressed)
        photoVersion += 1
        _ = ProfileCacheService.cachePhotoBytes(compressed, userId: userId)
        do {
            let json = try await client.postMultipart(
                APIConstants.Endpoints.employeeProfilePhoto,
                fields: [:],
                fileFieldName: "photo",
                fileData: compressed,
                fileName: fileName,
                mimeType: "image/jpeg"
            )
            if let parsed = EmployeeProfile.parse(json) {
                var merged = parsed
                // Keep existing fields if photo-only response is thin.
                if let current = profile {
                    if merged.name.isEmpty || merged.name == "Employee" { merged.name = current.name }
                    if merged.email.isEmpty { merged.email = current.email }
                    if merged.department == nil { merged.department = current.department }
                    if merged.profileFields.isEmpty { merged.profileFields = current.profileFields }
                    if merged.photoUrl == nil { merged.photoUrl = current.photoUrl }
                }
                profile = merged
                ProfileCacheService.cacheProfile(merged, userId: userId)
                if let url = merged.photoUrl {
                    await ProfileCacheService.cachePhotoFromURL(url, userId: userId)
                    refreshLocalPhoto(userId: userId)
                }
            }
            photoVersion += 1
            message = "Profile picture updated."
            return true
        } catch is CancellationError {
            return false
        } catch APIError.cancelled {
            return false
        } catch {
            // Roll back optimistic preview on failure.
            photoImage = previousImage
            if let previousBytes {
                _ = ProfileCacheService.cachePhotoBytes(previousBytes, userId: userId)
            }
            photoVersion += 1
            message = error.localizedDescription
            return false
        }
    }

    func removePhoto(userId: String) async -> Bool {
        isUploadingPhoto = true
        defer { isUploadingPhoto = false }
        do {
            let json = try await client.postMultipart(
                APIConstants.Endpoints.employeeProfilePhoto,
                fields: ["remove_photo": "1"]
            )
            photoImage = nil
            ProfileCacheService.clear(userId: userId)
            if let parsed = EmployeeProfile.parse(json) {
                var cleared = parsed
                cleared.photoUrl = nil
                profile = cleared
                ProfileCacheService.cacheProfile(cleared, userId: userId)
            } else {
                profile?.photoUrl = nil
            }
            photoVersion += 1
            message = "Profile photo removed"
            return true
        } catch {
            message = error.localizedDescription
            return false
        }
    }

    private func refreshLocalPhoto(userId: String) {
        if let data = ProfileCacheService.cachedPhotoData(userId: userId) {
            photoImage = UIImage(data: data)
        }
    }
}

/// Flutter `ProfileImageCompressor` — resize + JPEG quality for upload.
enum ProfileImageCompressor {
    static func compress(_ data: Data, maxSide: CGFloat = 1024, quality: CGFloat = 0.70) -> Data? {
        guard let image = UIImage(data: data) else { return data }
        let size = image.size
        let longest = max(size.width, size.height)
        let scale = longest > maxSide ? maxSide / longest : 1
        let target = CGSize(width: size.width * scale, height: size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: target)
        let resized = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        guard let jpeg = resized.jpegData(compressionQuality: quality) else { return data }
        return jpeg.count < data.count ? jpeg : data
    }
}
