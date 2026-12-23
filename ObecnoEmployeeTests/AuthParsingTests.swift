import XCTest
@testable import ObecnoEmployee

final class AuthParsingTests: XCTestCase {
    func testParseLoginEnvelope() {
        let json: [String: Any] = [
            "success": true,
            "data": [
                "access_token": "abc",
                "token_type": "Bearer",
                "expires_in": 3600,
                "user": [
                    "id": "42",
                    "name": "Hassan",
                    "email": "hassan@example.com",
                    "role": "employee",
                    "company": ["id": "1", "name": "Obecno"],
                    "locations": [
                        [
                            "id": "loc1",
                            "name": "HQ",
                            "lat": 33.669,
                            "lon": 73.0719,
                            "radius": 50,
                            "is_default": true,
                            "is_active": true,
                        ],
                    ],
                ],
            ],
        ]
        let user = AuthParsing.parseUserEnvelope(json)
        XCTAssertEqual(user?.id, "42")
        XCTAssertEqual(user?.email, "hassan@example.com")
        XCTAssertEqual(user?.token?.accessToken, "abc")
        XCTAssertEqual(user?.locations.count, 1)
        XCTAssertEqual(user?.company?.name, "Obecno")
        XCTAssertTrue(user?.isEmployee == true)
    }

    func testEmailExistsParsing() {
        XCTAssertTrue(AuthParsing.parseEmailExists(["success": true, "data": ["exists": true]]))
        XCTAssertFalse(AuthParsing.parseEmailExists(["success": true, "data": ["exists": false]]))
    }
}
