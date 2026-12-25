import Foundation

enum AuthParsing {
    static func parseUserEnvelope(_ json: [String: Any]) -> AuthUser? {
        let success = json["success"] as? Bool ?? true
        guard success else { return nil }

        let data = json["data"] as? [String: Any] ?? json
        let userMap = (data["user"] as? [String: Any]) ?? data

        guard let id = stringValue(userMap["id"] ?? data["id"]),
              let email = stringValue(userMap["email"] ?? data["email"]) else {
            return nil
        }
        let name = stringValue(userMap["name"] ?? data["name"]) ?? email

        var role: String?
        var roleIds: [String] = []
        if let roles = userMap["roles"] as? [Any] ?? data["roles"] as? [Any], !roles.isEmpty {
            role = "\(roles[0])"
            roleIds = roles.map { "\($0)" }
        } else if let r = stringValue(userMap["role"] ?? data["role"]) {
            role = r
        }

        let companyMap = (userMap["company"] as? [String: Any]) ?? (data["company"] as? [String: Any])
        let company: AuthCompany? = {
            if let companyMap,
               let cid = stringValue(companyMap["id"]),
               let cname = stringValue(companyMap["name"]) {
                return AuthCompany(id: cid, name: cname)
            }
            if let cid = stringValue(userMap["company_id"] ?? data["company_id"]),
               let cname = stringValue(userMap["company_name"] ?? data["company_name"]) {
                return AuthCompany(id: cid, name: cname)
            }
            return nil
        }()

        let policyRadius = parseLocationRadiusMeters(from: data["permissions"] ?? userMap["permissions"])

        let locationsRaw = (userMap["locations"] as? [[String: Any]])
            ?? (data["locations"] as? [[String: Any]])
            ?? []
        var locations = locationsRaw.compactMap(parseLocation)
        let defaultLocationId = stringValue(
            userMap["default_location_id"] ?? data["default_location_id"]
        )
        locations = AuthLocationList.normalize(locations, defaultLocationId: defaultLocationId)
        if let policyRadius {
            locations = locations.map { loc in
                var copy = loc
                if copy.radiusMeters == nil || copy.radiusMeters == 0 {
                    copy.radiusMeters = policyRadius
                }
                return copy
            }
        }

        var permissions: [PermissionItem] = []
        if let permissionsRaw = (userMap["permissions"] as? [[String: Any]])
            ?? (data["permissions"] as? [[String: Any]]) {
            permissions = permissionsRaw.compactMap { item -> PermissionItem? in
                guard let key = stringValue(item["key"] ?? item["name"] ?? item["permission"]) else { return nil }
                return PermissionItem(key: key, value: stringValue(item["value"]))
            }
        } else if let nested = data["permissions"] as? [String: Any],
                  let attendance = nested["attendance"] as? [String: Any] {
            for (key, value) in attendance {
                permissions.append(PermissionItem(key: key, value: stringValue(value)))
            }
        }
        if let policyRadius {
            permissions.append(PermissionItem(key: "location_radius", value: "\(policyRadius)"))
        }

        let token = TokenModel.fromAPIJSON(data) ?? TokenModel.fromAPIJSON(userMap)
        let isEmployee = !(role?.lowercased().contains("manager") == true
            || role?.lowercased().contains("owner") == true
            || roleIds.contains { $0.lowercased().contains("manager") || $0.lowercased().contains("owner") })

        let photoRaw = stringValue(
            userMap["photo_url"]
                ?? userMap["photo"]
                ?? data["photo_url"]
                ?? data["photo"]
                ?? userMap["avatar"]
                ?? userMap["image"]
                ?? userMap["image_url"]
        )

        let permissionLocationMap = (userMap["permission_location"] as? [String: Any])
            ?? (data["permission_location"] as? [String: Any])
        let permissionLocation = permissionLocationMap.flatMap(parseLocation)

        return AuthUser(
            id: id,
            name: name,
            email: email,
            role: role,
            roleIds: roleIds,
            company: company,
            locations: locations,
            token: token,
            permissions: permissions,
            isEmployee: isEmployee,
            department: stringValue(userMap["department"]),
            joiningDate: stringValue(userMap["joining_date"]),
            photoUrl: absoluteMediaURL(photoRaw),
            permissionLocation: permissionLocation
        )
    }

    static func parseLocation(_ map: [String: Any]) -> AuthLocation? {
        guard let id = stringValue(map["id"]),
              let name = stringValue(map["name"] ?? map["title"]) else { return nil }
        let coords = stringValue(map["coordinates"] ?? map["lat_lon"] ?? map["geo"])
        let point = GeoPoint.tryParse(coords)
        let lat = (map["lat"] as? Double) ?? (map["latitude"] as? Double) ?? point?.lat
        let lon = (map["lon"] as? Double) ?? (map["longitude"] as? Double) ?? point?.lon
        let radius = (map["radius"] as? Int)
            ?? (map["radius_meters"] as? Int)
            ?? Int("\(map["radius"] ?? "")")
        let isDefault = (map["is_default"] as? Bool) ?? (map["default"] as? Bool) ?? false
        let isActive = (map["is_active"] as? Bool) ?? (map["active"] as? Bool) ?? true
        let rawImage = stringValue(map["photo_url"] ?? map["photo"] ?? map["image"] ?? map["image_url"])
        return AuthLocation(
            id: id,
            name: name,
            latitude: lat,
            longitude: lon,
            radiusMeters: radius,
            isDefault: isDefault,
            isActive: isActive,
            coordinatesRaw: coords,
            address: stringValue(map["address"] ?? map["full_address"]),
            city: stringValue(map["city"] ?? map["city_name"]),
            country: stringValue(map["country"] ?? map["country_name"]),
            imageURL: absoluteMediaURL(rawImage)
        )
    }

    static func absoluteMediaURL(_ raw: String?) -> String? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        if raw.hasPrefix("http://") || raw.hasPrefix("https://") { return raw }
        if raw.hasPrefix("/") {
            return APIConstants.baseURL.appendingPathComponent(String(raw.dropFirst())).absoluteString
        }
        return APIConstants.baseURL.appendingPathComponent(raw).absoluteString
    }

    static func stringValue(_ any: Any?) -> String? {
        guard let any else { return nil }
        if let s = any as? String { return s.isEmpty ? nil : s }
        if any is NSNull { return nil }
        return "\(any)"
    }

    static func parseEmailExists(_ json: [String: Any]) -> Bool {
        let data = json["data"]
        if let map = data as? [String: Any] {
            return map["exists"] as? Bool ?? false
        }
        return data as? Bool ?? false
    }

    /// Parses `"250 meters"` / `250` from nested permissions.attendance.location_radius.
    static func parseLocationRadiusMeters(from any: Any?) -> Int? {
        if let map = any as? [String: Any] {
            let attendance = map["attendance"] as? [String: Any]
            let raw = stringValue(attendance?["location_radius"] ?? map["location_radius"])
            return parseMeters(raw)
        }
        return parseMeters(stringValue(any))
    }

    private static func parseMeters(_ raw: String?) -> Int? {
        guard let raw, !raw.isEmpty else { return nil }
        let digits = raw.split(whereSeparator: { !$0.isNumber }).first.map(String.init)
        guard let digits, let value = Int(digits), value > 0 else { return nil }
        return value
    }
}
