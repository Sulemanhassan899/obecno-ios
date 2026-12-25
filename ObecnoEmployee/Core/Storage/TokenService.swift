import Foundation

actor TokenService {
    static let shared = TokenService()

    private enum Keys {
        static let token = "session_token_json"
        static let company = "session_company_json"
        static let locations = "session_locations_json"
        static let permissions = "session_permissions_json"
        static let permissionLocation = "session_permission_location_json"
    }

    func authorizationHeader() -> String? {
        currentToken()?.authorizationHeader
    }

    func currentToken() -> TokenModel? {
        KeychainStore.getJSON(TokenModel.self, forKey: Keys.token)
    }

    func saveToken(_ token: TokenModel) throws {
        try KeychainStore.setJSON(token, forKey: Keys.token)
    }

    func clearToken() {
        KeychainStore.remove(Keys.token)
    }

    func cacheCompany(_ company: AuthCompany?) throws {
        if let company {
            try KeychainStore.setJSON(company, forKey: Keys.company)
        } else {
            KeychainStore.remove(Keys.company)
        }
    }

    func cachedCompany() -> AuthCompany? {
        KeychainStore.getJSON(AuthCompany.self, forKey: Keys.company)
    }

    func cacheLocations(_ locations: [AuthLocation]) throws {
        try KeychainStore.setJSON(locations, forKey: Keys.locations)
    }

    func cachedLocations() -> [AuthLocation] {
        KeychainStore.getJSON([AuthLocation].self, forKey: Keys.locations) ?? []
    }

    func cachePermissions(_ permissions: [PermissionItem]) throws {
        try KeychainStore.setJSON(permissions, forKey: Keys.permissions)
    }

    func cachedPermissions() -> [PermissionItem] {
        KeychainStore.getJSON([PermissionItem].self, forKey: Keys.permissions) ?? []
    }

    func cachePermissionLocation(_ location: AuthLocation?) throws {
        if let location {
            try KeychainStore.setJSON(location, forKey: Keys.permissionLocation)
        } else {
            KeychainStore.remove(Keys.permissionLocation)
        }
    }

    func cachedPermissionLocation() -> AuthLocation? {
        KeychainStore.getJSON(AuthLocation.self, forKey: Keys.permissionLocation)
    }

    func clearAll() {
        [Keys.token, Keys.company, Keys.locations, Keys.permissions, Keys.permissionLocation]
            .forEach(KeychainStore.remove)
    }
}
