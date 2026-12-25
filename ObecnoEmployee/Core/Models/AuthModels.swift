import Foundation

struct TokenModel: Codable, Equatable {
    static let defaultExpiresInSeconds = 60 * 60 * 24 * 30

    var accessToken: String
    var tokenType: String
    var expiresIn: Int
    var issuedAt: Date
    var refreshToken: String?

    var expiresAt: Date { issuedAt.addingTimeInterval(TimeInterval(expiresIn)) }
    var isExpired: Bool { Date() > expiresAt }
    var authorizationHeader: String {
        "\(tokenType.isEmpty ? "Bearer" : tokenType) \(accessToken)"
    }

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case tokenType = "token_type"
        case expiresIn = "expires_in"
        case issuedAt = "issued_at"
        case refreshToken = "refresh_token"
    }

    static func fromAPIJSON(_ json: [String: Any], issuedAt: Date = Date()) -> TokenModel? {
        let nested = json["token"] as? [String: Any]
        let source = nested ?? json
        let access =
            (source["access_token"] as? String)
            ?? (json["access_token"] as? String)
            ?? (json["token"] as? String)
        guard let accessToken = access, !accessToken.isEmpty else { return nil }
        let tokenType = (source["token_type"] as? String) ?? (json["token_type"] as? String) ?? "Bearer"
        let rawExpires = source["expires_in"] ?? json["expires_in"]
        let expires = Int("\(rawExpires ?? "")") ?? 0
        let refresh =
            (source["refresh_token"] as? String)
            ?? (json["refresh_token"] as? String)
        return TokenModel(
            accessToken: accessToken,
            tokenType: tokenType,
            expiresIn: expires > 0 ? expires : defaultExpiresInSeconds,
            issuedAt: issuedAt,
            refreshToken: (refresh?.isEmpty == false) ? refresh : nil
        )
    }
}

struct AuthCompany: Codable, Equatable, Identifiable {
    var id: String
    var name: String
}

struct AuthLocation: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    var latitude: Double?
    var longitude: Double?
    var radiusMeters: Int?
    var isDefault: Bool
    var isActive: Bool
    var coordinatesRaw: String?
    var address: String? = nil
    var city: String? = nil
    var country: String? = nil
    var imageURL: String? = nil

    var geoPoint: GeoPoint? {
        if let latitude, let longitude {
            return GeoPoint(lat: latitude, lon: longitude)
        }
        return GeoPoint.tryParse(coordinatesRaw)
    }

    /// Flutter `AuthLocationModel.displayAddress`.
    var displayAddress: String {
        if let address = address?.trimmingCharacters(in: .whitespacesAndNewlines), !address.isEmpty {
            return address
        }
        let parts = [city, country]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return parts.joined(separator: ", ")
    }
}

struct PermissionItem: Codable, Equatable, Identifiable {
    var id: String { key }
    var key: String
    var value: String?
}

struct AuthUser: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    var email: String
    var role: String?
    var roleIds: [String]
    var company: AuthCompany?
    var locations: [AuthLocation]
    var token: TokenModel?
    var permissions: [PermissionItem]
    var isEmployee: Bool
    var department: String?
    var joiningDate: String?
    var photoUrl: String?
    var permissionLocation: AuthLocation? = nil

    var isManagerRole: Bool {
        let roles = ([role].compactMap { $0 } + roleIds).map { $0.lowercased() }
        return roles.contains { $0.contains("manager") || $0.contains("owner") || $0.contains("admin") }
    }
}

enum AuthHomeTarget: Equatable {
    case employee
    case manager
}
