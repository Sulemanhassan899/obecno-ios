import XCTest
@testable import ObecnoEmployee

/// Mirrors Flutter `test/clock/geofence_helper_test.dart`.
final class GeofenceHelperTests: XCTestCase {
    func testParseDecimalCoordinates() {
        let point = GeoPoint.tryParse("33.669,73.0719")
        XCTAssertEqual(point?.lat ?? 0, 33.669, accuracy: 0.0001)
        XCTAssertEqual(point?.lon ?? 0, 73.0719, accuracy: 0.0001)
    }

    func testParseGarbageReturnsNil() {
        XCTAssertNil(GeoPoint.tryParse(""))
        XCTAssertNil(GeoPoint.tryParse("nope"))
        XCTAssertNil(GeoPoint.tryParse(nil))
    }

    func testInsideDefaultRadius() {
        let office = GeoPoint(lat: 33.669, lon: 73.0719)
        let current = GeoPoint(lat: 33.6691, lon: 73.0719)
        let result = GeofenceHelper.evaluate(current: current, office: office, radiusMeters: 50)
        XCTAssertTrue(result.isInside)
        XCTAssertNil(result.message)
        XCTAssertEqual(result.radiusMeters, 50)
    }

    func testOutsideRangeMessage() {
        let office = GeoPoint(lat: 33.669, lon: 73.0719)
        let current = GeoPoint(lat: 33.680, lon: 73.090)
        let result = GeofenceHelper.evaluate(current: current, office: office, radiusMeters: 50)
        XCTAssertFalse(result.isInside)
        XCTAssertEqual(result.message, GeofenceHelper.notInOfficeRangeMessage)
    }

    func testNormalizeRadiusDefaults() {
        XCTAssertEqual(GeofenceHelper.normalizeRadius(nil), GeofenceHelper.defaultRadiusMeters)
        XCTAssertEqual(GeofenceHelper.normalizeRadius(0), GeofenceHelper.defaultRadiusMeters)
        XCTAssertEqual(GeofenceHelper.normalizeRadius(80), 80)
    }

    func testNearbyInside200m() {
        let office = GeoPoint(lat: 33.67, lon: 73.07)
        let nearby = GeoPoint(lat: 33.6701, lon: 73.0701)
        let result = GeofenceHelper.evaluate(current: nearby, office: office, radiusMeters: 200)
        XCTAssertTrue(result.isInside)
    }

    func testFarOutside50m() {
        let office = GeoPoint(lat: 33.67, lon: 73.07)
        let far = GeoPoint(lat: 34.0, lon: 74.0)
        let result = GeofenceHelper.evaluate(current: far, office: office, radiusMeters: 50)
        XCTAssertFalse(result.isInside)
    }

    // MARK: - Flutter ResolvedLocationText / AttendanceFormat.resolvedDisplayLocation

    func testResolvedLocationIsRawCoordinates() {
        XCTAssertTrue(ResolvedLocationDisplay.isRawCoordinates("33.669,73.0719"))
        XCTAssertTrue(ResolvedLocationDisplay.isRawCoordinates("24.86, 67.00"))
        XCTAssertFalse(ResolvedLocationDisplay.isRawCoordinates("Office 5"))
        XCTAssertFalse(ResolvedLocationDisplay.isRawCoordinates(nil))
    }

    func testResolvedLocationCoordsInsideOffice() {
        let office = KnownLocation(name: "Office 5", latLon: "33.669,73.0719")
        let text = ResolvedLocationDisplay.resolvedDisplayLocation(
            "33.6691,73.0719",
            knownLocations: [office]
        )
        XCTAssertEqual(text, "Office 5")
    }

    func testOnlyKnownOutsideBecomesNotInRange() {
        let office = KnownLocation(name: "Office 5", latLon: "33.669,73.0719")
        let text = ResolvedLocationDisplay.onlyKnown(
            rawLocation: "24.8607,67.0011",
            knownLocations: [office],
            selectedOfficeName: "Office 5"
        )
        XCTAssertEqual(text, "Not in Office 5 range")
    }

    func testOnlyKnownEmptyBecomesNotInRange() {
        let office = KnownLocation(name: "Office 5", latLon: "33.669,73.0719")
        let text = ResolvedLocationDisplay.onlyKnown(
            rawLocation: nil,
            knownLocations: [office],
            selectedOfficeName: "Office 5"
        )
        XCTAssertEqual(text, "Not in Office 5 range")
    }

    func testOnlyKnownOfficeNamePassthrough() {
        let office = KnownLocation(name: "Office 5", latLon: "33.669,73.0719")
        let text = ResolvedLocationDisplay.onlyKnown(
            rawLocation: "Office 5",
            knownLocations: [office],
            selectedOfficeName: "Office 5"
        )
        XCTAssertEqual(text, "Office 5")
    }
}
