import Foundation

struct AuthRepository {
    let client: APIClient

    func checkEmail(_ email: String) async throws -> Bool {
        let json = try await client.post(
            APIConstants.Endpoints.login,
            body: ["email": email],
            skipAuthInterceptor: true
        )
        guard json["success"] as? Bool != false else {
            throw APIError.http(
                status: 400,
                message: (json["message"] as? String) ?? "Failed to verify email.",
                fieldErrors: nil
            )
        }
        return AuthParsing.parseEmailExists(json)
    }

    func login(email: String, password: String, rememberMe: Bool) async throws -> AuthUser {
        let json = try await client.post(
            APIConstants.Endpoints.login,
            body: [
                "email": email,
                "password": password,
                "remember_me": rememberMe,
            ],
            skipAuthInterceptor: true
        )
        guard let user = AuthParsing.parseUserEnvelope(json) else {
            throw APIError.http(
                status: 400,
                message: (json["message"] as? String) ?? "Login failed. Please try again.",
                fieldErrors: nil
            )
        }
        return user
    }

    func currentUser() async throws -> AuthUser {
        let json = try await client.get(APIConstants.Endpoints.currentUser, skipAuthInterceptor: true)
        guard let user = AuthParsing.parseUserEnvelope(json) else {
            throw APIError.http(
                status: 400,
                message: (json["message"] as? String) ?? "Failed to load current user.",
                fieldErrors: nil
            )
        }
        return user
    }

    func forgotPassword(email: String) async throws -> String {
        let json = try await client.post(
            APIConstants.Endpoints.forgot,
            body: ["email": email],
            skipAuthInterceptor: true
        )
        return (json["message"] as? String) ?? "If an account exists, reset instructions were sent."
    }

    func changePassword(
        current: String,
        newPassword: String,
        newPasswordConfirmation: String? = nil
    ) async throws {
        let confirm = newPasswordConfirmation ?? newPassword
        _ = try await client.post(
            APIConstants.Endpoints.changePassword,
            body: [
                "current_password": current,
                "new_password": newPassword,
                "new_password_confirm": confirm,
            ]
        )
    }

    func logout() async throws {
        _ = try await client.post(APIConstants.Endpoints.logout, body: [:], skipAuthInterceptor: true)
    }

    func refresh(refreshToken: String?, accessToken: String?) async throws -> TokenModel {
        var body: [String: Any] = [:]
        if let refreshToken, !refreshToken.isEmpty { body["refresh_token"] = refreshToken }
        if let accessToken, !accessToken.isEmpty { body["access_token"] = accessToken }
        let json = try await client.post(
            APIConstants.Endpoints.refresh,
            body: body,
            skipAuthInterceptor: true
        )
        let data = (json["data"] as? [String: Any]) ?? json
        guard let token = TokenModel.fromAPIJSON(data) ?? TokenModel.fromAPIJSON(json) else {
            throw APIError.decoding("Could not parse refresh token")
        }
        return token
    }

    func fetchPermissions() async throws -> [PermissionItem] {
        let json = try await client.get(APIConstants.Endpoints.permissions)
        let data = json["data"]
        if let list = data as? [[String: Any]] {
            return list.compactMap { item in
                guard let key = AuthParsing.stringValue(item["key"] ?? item["name"]) else { return nil }
                return PermissionItem(key: key, value: AuthParsing.stringValue(item["value"]))
            }
        }
        return []
    }
}
