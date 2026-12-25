import XCTest
@testable import ObecnoEmployee

@MainActor
final class FlutterParityCoreTests: XCTestCase {
    func testValidatorsEmailPasswordPhone() {
        XCTAssertNotNil(Validators.email(nil))
        XCTAssertNotNil(Validators.email(""))
        XCTAssertNotNil(Validators.email("not-an-email"))
        XCTAssertNil(Validators.email("user@obecno.com"))

        XCTAssertNotNil(Validators.password("short"))
        XCTAssertNotNil(Validators.password("alllowercase1!"))
        XCTAssertNotNil(Validators.password("ALLUPPERCASE1!"))
        XCTAssertNotNil(Validators.password("NoDigitsHere!"))
        XCTAssertNotNil(Validators.password("NoSymbolHere1"))
        XCTAssertNil(Validators.password("GoodPass1!"))

        XCTAssertNotNil(Validators.confirmPassword("a", original: "b"))
        XCTAssertNil(Validators.confirmPassword("a", original: "a"))

        XCTAssertEqual(Validators.passwordStrength("a"), .weak)
        XCTAssertNotEqual(Validators.passwordStrength("Abcdef12!"), .weak)

        XCTAssertNil(Validators.phone("03001234567"))
        XCTAssertNotNil(Validators.phone("123"))
        XCTAssertNotNil(Validators.phoneNumber(nil))
        XCTAssertNotNil(Validators.phoneNumber(""))
        XCTAssertNotNil(Validators.phoneNumber("123"))
        XCTAssertNil(Validators.phoneNumber("3001234567"))
        XCTAssertNil(Validators.phoneNumber("300 123 4567"))
        XCTAssertNotNil(Validators.selection(nil, label: "Industry"))
        XCTAssertNotNil(Validators.selection("", label: "Industry"))
        XCTAssertNil(Validators.selection("Tech", label: "Industry"))
    }

    func testApiResponseHttpOk() {
        XCTAssertFalse(ApiResponse.isHttpOk(success: false, statusCode: 200))
        XCTAssertFalse(ApiResponse.isHttpOk(success: true, statusCode: 404))
        XCTAssertTrue(ApiResponse.isHttpOk(success: true, statusCode: 200))
    }

    func testConstantsSecurity() {
        XCTAssertFalse(APIConstants.enableApiLogging)
        XCTAssertTrue(APIConstants.baseURL.absoluteString.hasPrefix("https://"))
    }

    func testLoggerRedaction() {
        let redacted = AppLogger.redact([
            "email": "a@b.com",
            "password": "secret",
            "access_token": "tok_123",
            "nested": ["new_password": "x"],
        ]) as? [String: Any]
        XCTAssertEqual(redacted?["email"] as? String, "a@b.com")
        XCTAssertEqual(redacted?["password"] as? String, "***")
        XCTAssertEqual(redacted?["access_token"] as? String, "***")
        let nested = redacted?["nested"] as? [String: Any]
        XCTAssertEqual(nested?["new_password"] as? String, "***")
        XCTAssertEqual(AppLogger.redact("Bearer abc.def") as? String, "Bearer ***")
        let coords = AppLogger.redact(["lat": 1.2, "lon": 3.4]) as? [String: Any]
        XCTAssertEqual(coords?["lat"] as? String, "***")
        XCTAssertEqual(coords?["lon"] as? String, "***")
    }

    func testMapsLauncherDropsPinNotDirections() {
        let uris = MapsLauncher.pinUris(lat: 37.4219983, lon: -122.084, label: "islamabad blue area")
        XCTAssertFalse(uris.isEmpty)
        XCTAssertTrue(uris[0].path.contains("/maps/search"))
        XCTAssertTrue(uris[0].absoluteString.contains("37.4219983,-122.084"))
        for uri in uris {
            let blob = uri.absoluteString.lowercased()
            XCTAssertFalse(blob.contains("google.navigation"))
            XCTAssertFalse(uri.path.contains("/maps/dir"))
            XCTAssertFalse(blob.contains("daddr="))
            XCTAssertFalse(blob.contains("saddr="))
            XCTAssertFalse(blob.contains("navigation"))
        }
    }

    func testGoogleMapsLinkParser() {
        let place = GoogleMapsLinkParser.parseText(
            "https://www.google.com/maps/place/Office/@33.5714237,73.1442313,17z"
        )
        XCTAssertEqual(place?.latitude ?? 0, 33.5714237, accuracy: 1e-7)
        XCTAssertEqual(place?.longitude ?? 0, 73.1442313, accuracy: 1e-7)
        XCTAssertEqual(place?.label, "Office")

        let query = GoogleMapsLinkParser.parseText(
            "https://www.google.com/maps/search/?api=1&query=33.5714237,73.1442313"
        )
        XCTAssertEqual(query?.latitude ?? 0, 33.5714237, accuracy: 1e-7)
        XCTAssertEqual(query?.longitude ?? 0, 73.1442313, accuracy: 1e-7)

        let geo = GoogleMapsLinkParser.parseText("geo:52.4862,-1.8904")
        XCTAssertEqual(geo?.latitude ?? 0, 52.4862, accuracy: 1e-7)
        XCTAssertEqual(geo?.longitude ?? 0, -1.8904, accuracy: 1e-7)
    }

    func testApiCancelToken() async {
        let token = ApiCancelToken()
        XCTAssertFalse(token.isCancelled)
        token.cancel("bye")
        XCTAssertTrue(token.isCancelled)
        XCTAssertEqual(token.reason, "bye")
        await token.whenCancelled()
    }

    func testRetryPolicyGetRetriesPostDoesNot() async throws {
        let policy = RetryPolicy(maxRetries: 3, retryDelay: 0)
        var getAttempts = 0
        let value = try await policy.run(method: "GET") {
            getAttempts += 1
            if getAttempts < 3 { throw URLError(.notConnectedToInternet) }
            return "ok"
        }
        XCTAssertEqual(value, "ok")
        XCTAssertEqual(getAttempts, 3)

        var postAttempts = 0
        do {
            _ = try await policy.run(method: "POST") { () async throws -> String in
                postAttempts += 1
                throw URLError(.timedOut)
            }
            XCTFail("POST should not retry")
        } catch {
            XCTAssertEqual(postAttempts, 1)
        }

        let cancelled = ApiCancelToken()
        cancelled.cancel("stop")
        do {
            _ = try await policy.run(method: "GET", cancelToken: cancelled) { "nope" }
            XCTFail("cancelled token should throw")
        } catch let RetryPolicyError.cancelled(reason) {
            XCTAssertEqual(reason, "stop")
        }
    }

    func testSessionManagerCoalescesValidate() async {
        var calls = 0
        let manager = SessionManager {
            calls += 1
            try? await Task.sleep(nanoseconds: 50_000_000)
            return true
        }
        XCTAssertFalse(manager.isSessionValid)
        async let a = manager.validateSession()
        async let b = manager.validateSession()
        async let c = manager.validateSession()
        let results = await [a, b, c]
        XCTAssertEqual(results, [true, true, true])
        XCTAssertEqual(calls, 1)
        manager.markValid()
        XCTAssertTrue(manager.isSessionValid)
        manager.markInvalid()
        XCTAssertFalse(manager.isSessionValid)
    }
}

@MainActor
final class FlutterParityAuthTests: XCTestCase {
    func testTokenModelParity() throws {
        let now = Date()
        let token = TokenModel(accessToken: "abc", tokenType: "Bearer", expiresIn: 3600, issuedAt: now, refreshToken: nil)
        XCTAssertEqual(token.authorizationHeader, "Bearer abc")
        XCTAssertFalse(token.isExpired)

        let expired = TokenModel(
            accessToken: "abc",
            tokenType: "Bearer",
            expiresIn: 1,
            issuedAt: now.addingTimeInterval(-3600),
            refreshToken: nil
        )
        XCTAssertTrue(expired.isExpired)

        let issued = ISO8601DateFormatter().date(from: "2026-01-01T00:00:00Z")!
        let original = TokenModel(accessToken: "tok", tokenType: "Bearer", expiresIn: 100, issuedAt: issued, refreshToken: nil)
        let restored = try JSONDecoder().decode(TokenModel.self, from: JSONEncoder().encode(original))
        XCTAssertEqual(restored.accessToken, "tok")
        XCTAssertEqual(restored.expiresIn, 100)

        XCTAssertNil(TokenModel.fromAPIJSON([:]))
        XCTAssertEqual(TokenModel.fromAPIJSON(["access_token": "x", "expires_in": 10])?.accessToken, "x")
        XCTAssertEqual(TokenModel.fromAPIJSON(["access_token": "x"])?.expiresIn, TokenModel.defaultExpiresInSeconds)
        XCTAssertEqual(TokenModel.fromAPIJSON(["access_token": "x", "expires_in": 0])?.expiresIn, TokenModel.defaultExpiresInSeconds)
        let nested = TokenModel.fromAPIJSON([
            "token": ["access_token": "nested", "token_type": "Bearer", "expires_in": 120],
        ])
        XCTAssertEqual(nested?.accessToken, "nested")
        XCTAssertEqual(nested?.expiresIn, 120)
        let withRefresh = TokenModel.fromAPIJSON(["access_token": "a", "refresh_token": "r", "expires_in": 60])
        XCTAssertEqual(withRefresh?.refreshToken, "r")
    }

    func testPasswordLoginErrorRemap() {
        XCTAssertEqual(PasswordLoginError.message("Invalid email or password."), "Invalid password.")
        XCTAssertEqual(PasswordLoginError.message(nil), "Invalid password.")
        XCTAssertEqual(PasswordLoginError.message("Invalid credentials"), "Invalid credentials")
        XCTAssertEqual(
            PasswordLoginError.message("Password must be at least 8 characters."),
            "Password must be at least 8 characters."
        )
        XCTAssertEqual(PasswordLoginError.message("Please verify your email again."), "Invalid password.")
        XCTAssertEqual(PasswordLoginError.message("Your session has expired. Please log in again."), "Invalid password.")
    }

    func testCommunicationOptions() {
        let email = CommunicationOptions.parse("email")
        XCTAssertTrue(email.showEmail)
        XCTAssertFalse(email.showCall)

        let phone = CommunicationOptions.parse("phone")
        XCTAssertTrue(phone.showCall && phone.showMessage && phone.showWhatsapp)
        XCTAssertFalse(phone.showEmail)

        let both = CommunicationOptions.parse("email,phone")
        XCTAssertTrue(both.showCall && both.showMessage && both.showWhatsapp && both.showEmail)

        let list = CommunicationOptions.parse(["sms", "email"])
        XCTAssertTrue(list.showMessage && list.showEmail)
        XCTAssertFalse(list.showCall)
        XCTAssertFalse(list.showWhatsapp)

        let wa = CommunicationOptions.parse("whatsapp")
        XCTAssertTrue(wa.showWhatsapp)
        XCTAssertFalse(wa.showEmail)
        XCTAssertFalse(wa.showCall)
    }

    func testAuthLocationDefaultAndActiveFilter() {
        let json: [String: Any] = [
            "success": true,
            "data": [
                "id": 1,
                "email": "e@obecno.com",
                "name": "Emp",
                "default_location_id": "2",
                "locations": [
                    ["id": "1", "name": "Head Office", "is_default": true, "is_active": true],
                    ["id": "2", "name": "North", "is_default": false, "is_active": true],
                ],
            ],
        ]
        let user = AuthParsing.parseUserEnvelope(json)
        XCTAssertEqual(user?.locations.first(where: { $0.id == "1" })?.isDefault, true)
        XCTAssertEqual(user?.locations.first(where: { $0.id == "2" })?.isDefault, false)

        let omitted: [String: Any] = [
            "success": true,
            "data": [
                "id": 1,
                "email": "e@obecno.com",
                "default_location_id": "1",
                "locations": [
                    ["id": "1", "name": "Head Office"],
                    ["id": "2", "name": "North"],
                ],
            ],
        ]
        let applied = AuthParsing.parseUserEnvelope(omitted)
        XCTAssertEqual(applied?.locations.first(where: { $0.id == "1" })?.isDefault, true)

        let inactive: [String: Any] = [
            "success": true,
            "data": [
                "id": 1,
                "email": "e@obecno.com",
                "locations": [
                    ["id": "1", "name": "Bhara Khou", "is_active": false],
                    ["id": "2", "name": "North", "is_active": true],
                ],
            ],
        ]
        XCTAssertEqual(AuthParsing.parseUserEnvelope(inactive)?.locations.map(\.id), ["2"])

        let onlyDead: [String: Any] = [
            "success": true,
            "data": [
                "id": 1,
                "email": "e@obecno.com",
                "locations": [["id": "1", "name": "Gone", "is_active": false]],
            ],
        ]
        XCTAssertEqual(AuthParsing.parseUserEnvelope(onlyDead)?.locations.count, 0)

        let userDefault: [String: Any] = [
            "success": true,
            "data": [
                "id": 1,
                "email": "e@obecno.com",
                "default_location_id": "9",
                "location_id": "5",
                "locations": [
                    ["id": "5", "name": "Working"],
                    ["id": "9", "name": "Default"],
                ],
            ],
        ]
        let marked = AuthParsing.parseUserEnvelope(userDefault)
        XCTAssertEqual(marked?.locations.first(where: { $0.id == "9" })?.isDefault, true)
        XCTAssertEqual(marked?.locations.first(where: { $0.id == "5" })?.isDefault, false)

        let keepFlag: [String: Any] = [
            "success": true,
            "data": [
                "id": 1,
                "email": "e@obecno.com",
                "default_location_id": "5",
                "locations": [
                    ["id": "5", "name": "Working"],
                    ["id": "9", "name": "Default", "is_default": true],
                ],
            ],
        ]
        let kept = AuthParsing.parseUserEnvelope(keepFlag)
        XCTAssertEqual(kept?.locations.first(where: { $0.id == "9" })?.isDefault, true)
        XCTAssertEqual(kept?.locations.first(where: { $0.id == "5" })?.isDefault, false)
    }

    func testAuthHomeTargetAndRememberMe() {
        XCTAssertEqual(AuthHomeTargetResolver.resolve(role: "employee"), .employee)
        XCTAssertEqual(AuthHomeTargetResolver.resolve(role: "3"), .employee)
        XCTAssertEqual(AuthHomeTargetResolver.resolve(role: "manager"), .manager)
        XCTAssertFalse(RememberMeFlag.isOn(stored: nil))
        XCTAssertTrue(RememberMeFlag.isOn(stored: "true"))
        XCTAssertFalse(RememberMeFlag.isOn(stored: "false"))
        XCTAssertNil(Validators.email("worker@obecno.com"))
        XCTAssertNotNil(Validators.email(""))
    }

    func testEnablePermissionRequestWait() {
        XCTAssertTrue(
            PermissionRequestWait.shouldAbandon(
                requestCompleted: false, appInForeground: true, sawSystemUi: true, foregroundQuiet: 3
            )
        )
        XCTAssertFalse(
            PermissionRequestWait.shouldAbandon(
                requestCompleted: false, appInForeground: false, sawSystemUi: true, foregroundQuiet: 10
            )
        )
        XCTAssertFalse(
            PermissionRequestWait.shouldAbandon(
                requestCompleted: true, appInForeground: true, sawSystemUi: true, foregroundQuiet: 10
            )
        )
        XCTAssertFalse(
            PermissionRequestWait.shouldAbandon(
                requestCompleted: false, appInForeground: true, sawSystemUi: false, foregroundQuiet: 3
            )
        )
        XCTAssertTrue(
            PermissionRequestWait.shouldAbandon(
                requestCompleted: false, appInForeground: true, sawSystemUi: false, foregroundQuiet: 5
            )
        )
    }

    func testLogoutEndpointAndLocalClearContract() {
        XCTAssertEqual(APIConstants.Endpoints.logout, "/auth/logout")
        XCTAssertEqual(APIConstants.apiVersion + APIConstants.Endpoints.logout, "/api/v1/auth/logout")
    }
}
