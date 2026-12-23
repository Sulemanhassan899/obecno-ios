import CoreLocation
import Foundation
import SwiftUI

struct GeoPoint: Equatable, Codable {
    var lat: Double
    var lon: Double

    static func tryParse(_ raw: String?) -> GeoPoint? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }

        let parts = raw.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        if parts.count == 2, let lat = Double(parts[0]), let lon = Double(parts[1]) {
            return GeoPoint(lat: lat, lon: lon)
        }

        // Basic DMS support: 33°40'10.2"N 73°04'19.0"E
        let pattern = #"(\d+(?:\.\d+)?)\s*°\s*(\d+(?:\.\d+)?)\s*['′]\s*(?:(\d+(?:\.\d+)?)\s*[\"″])?\s*([NSEWnsew])"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let matches = regex.matches(in: raw, range: NSRange(raw.startIndex..., in: raw))
        guard matches.count == 2 else { return nil }

        var lat: Double?
        var lon: Double?
        for match in matches {
            func group(_ idx: Int) -> String? {
                guard let range = Range(match.range(at: idx), in: raw) else { return nil }
                return String(raw[range])
            }
            guard let deg = Double(group(1) ?? ""),
                  let min = Double(group(2) ?? "") else { continue }
            let sec = Double(group(3) ?? "0") ?? 0
            let hemi = (group(4) ?? "").uppercased()
            let decimal = deg + (min / 60) + (sec / 3600)
            let signed = (hemi == "S" || hemi == "W") ? -decimal : decimal
            if hemi == "N" || hemi == "S" {
                lat = signed
            } else {
                lon = signed
            }
        }
        if let lat, let lon { return GeoPoint(lat: lat, lon: lon) }
        return nil
    }

    var clLocation: CLLocation {
        CLLocation(latitude: lat, longitude: lon)
    }
}

struct GeofenceResult: Equatable {
    var isInside: Bool
    var distanceMeters: Double
    var radiusMeters: Int
    var message: String?
}

enum GeofenceHelper {
    static let notInOfficeRangeMessage = "Not in office range"
    static let defaultRadiusMeters = 50

    static func normalizeRadius(_ radiusMeters: Int?) -> Int {
        guard let radiusMeters, radiusMeters > 0 else { return defaultRadiusMeters }
        return radiusMeters
    }

    static func distanceMeters(from: GeoPoint, to: GeoPoint) -> Double {
        from.clLocation.distance(from: to.clLocation)
    }

    static func evaluate(current: GeoPoint, office: GeoPoint, radiusMeters: Int?) -> GeofenceResult {
        let radius = normalizeRadius(radiusMeters)
        let distance = distanceMeters(from: current, to: office)
        let inside = distance <= Double(radius)
        return GeofenceResult(
            isInside: inside,
            distanceMeters: distance,
            radiusMeters: radius,
            message: inside ? nil : notInOfficeRangeMessage
        )
    }
}

/// Flutter `KnownLocation` — company office used for coordinate matching.
struct KnownLocation: Equatable {
    var name: String
    var latLon: String?

    init(name: String, latLon: String?) {
        self.name = name
        self.latLon = latLon
    }

    init(_ office: AuthLocation) {
        name = office.name
        if let point = office.geoPoint {
            latLon = "\(point.lat),\(point.lon)"
        } else {
            latLon = office.coordinatesRaw
        }
    }
}

/// Flutter `AttendanceFormat.resolvedDisplayLocation` + `ResolvedLocationText(onlyKnownLocations:)`.
enum ResolvedLocationDisplay {
    private static let coordinatePattern = try! NSRegularExpression(
        pattern: #"^-?\d{1,3}(\.\d+)?,\s*-?\d{1,3}(\.\d+)?$"#
    )

    static func isRawCoordinates(_ location: String?) -> Bool {
        guard let trimmed = location?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else { return false }
        let range = NSRange(trimmed.startIndex..., in: trimmed)
        return coordinatePattern.firstMatch(in: trimmed, range: range) != nil
    }

    /// Flutter `AttendanceFormat.displayLocation`.
    static func displayLocation(_ location: String?) -> String {
        guard let trimmed = location?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else { return "--" }
        if isRawCoordinates(trimmed) { return "--" }
        return trimmed
    }

    /// Flutter `AttendanceFormat.resolvedDisplayLocation`.
    static func resolvedDisplayLocation(
        _ location: String?,
        knownLocations: [KnownLocation],
        radiusMeters: Int = GeofenceHelper.defaultRadiusMeters
    ) -> String {
        guard let trimmed = location?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else {
            return "Location unavailable"
        }
        if !isRawCoordinates(trimmed) { return trimmed }

        guard let point = GeoPoint.tryParse(trimmed) else {
            return "Location unavailable"
        }

        var bestName: String?
        var bestDistance = Double.infinity
        for known in knownLocations {
            guard let knownPoint = GeoPoint.tryParse(known.latLon) else { continue }
            let distance = GeofenceHelper.distanceMeters(from: point, to: knownPoint)
            if distance < bestDistance {
                bestDistance = distance
                bestName = known.name
            }
        }

        if let bestName, bestDistance <= Double(GeofenceHelper.normalizeRadius(radiusMeters)) {
            return bestName
        }
        return "Location unavailable"
    }

    /// Flutter `ResolvedLocationText` with `onlyKnownLocations: true` (attendance card / details).
    static func onlyKnown(
        rawLocation: String?,
        knownLocations: [KnownLocation],
        selectedOfficeName: String?,
        radiusMeters: Int = GeofenceHelper.defaultRadiusMeters
    ) -> String {
        let resolved = resolvedDisplayLocation(
            rawLocation,
            knownLocations: knownLocations,
            radiusMeters: radiusMeters
        )
        if resolved == "Location unavailable" {
            return notInOfficeRangeMessage(selectedOfficeName: selectedOfficeName)
        }
        let isKnown = knownLocations.contains(where: { $0.name == resolved })
        if !isKnown {
            return notInOfficeRangeMessage(selectedOfficeName: selectedOfficeName)
        }
        return resolved
    }

    /// Flutter `_notInOfficeRange`.
    static func notInOfficeRangeMessage(selectedOfficeName: String?) -> String {
        let name = selectedOfficeName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if name.isEmpty { return "Not in office range" }
        return "Not in \(name) range"
    }

    static func knownLocations(from offices: [AuthLocation]) -> [KnownLocation] {
        offices.map(KnownLocation.init)
    }
}

/// Flutter location row.
/// - Clock card / clock details (`pinFollowsSide: true`): check-in pin→text, check-out text→pin.
/// - Attendance calendar details (`pinFollowsSide: false`): pin always before text; right side clusters pin+text at trailing edge.
struct AttendanceLocationLabel: View {
    let text: String
    var isRight: Bool = false
    var fontSize: CGFloat = 14
    /// Flutter clock sheets flip the pin; attendance calendar sheet keeps pin leading.
    var pinFollowsSide: Bool = true

    var body: some View {
        // Attendance details: pin always leads; right side end-aligns the pin+text cluster
        // (Flutter `_location` — never expand text between pin and label).
        if !pinFollowsSide {
            HStack(spacing: 6) {
                if isRight { Spacer(minLength: 0) }
                ObecnoImage(name: ObecnoAsset.locationDot, height: 12, width: 12)
                AppText(
                    text: text,
                    size: fontSize,
                    weight: .medium,
                    color: ObecnoColors.grey,
                    align: isRight ? .trailing : .leading
                )
                .lineLimit(1)
                if !isRight { Spacer(minLength: 0) }
            }
            .frame(maxWidth: .infinity, alignment: isRight ? .trailing : .leading)
        } else if isRight {
            HStack(spacing: 6) {
                AppText(
                    text: text,
                    size: fontSize,
                    weight: .medium,
                    color: ObecnoColors.grey,
                    align: .trailing
                )
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .trailing)
                ObecnoImage(name: ObecnoAsset.locationDot, height: 12, width: 12)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        } else {
            HStack(spacing: 6) {
                ObecnoImage(name: ObecnoAsset.locationDot, height: 12, width: 12)
                AppText(
                    text: text,
                    size: fontSize,
                    weight: .medium,
                    color: ObecnoColors.grey,
                    align: .leading
                )
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
