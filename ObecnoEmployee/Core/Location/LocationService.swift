import CoreLocation
import Foundation

@MainActor
final class LocationService: NSObject, ObservableObject, CLLocationManagerDelegate {
    static let shared = LocationService()

    @Published private(set) var authorizationStatus: CLAuthorizationStatus
    @Published private(set) var lastLocation: CLLocation?
    @Published private(set) var lastError: String?

    private let manager = CLLocationManager()
    private var continuation: CheckedContinuation<CLLocation, Error>?
    private var authContinuation: CheckedContinuation<Bool, Never>?
    private var alwaysContinuation: CheckedContinuation<Void, Never>?

    override init() {
        authorizationStatus = manager.authorizationStatus
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
        manager.distanceFilter = 5
        manager.allowsBackgroundLocationUpdates = false
        manager.pausesLocationUpdatesAutomatically = true
        applyBackgroundLocationIfAllowed()
    }

    var lastFixIsMocked: Bool {
        #if targetEnvironment(simulator)
        // Xcode simulated GPS sets `isSimulatedBySoftware`. Treat it as a real
        // fix so Clock can check in on Simulator; device builds still reject mock.
        return false
        #else
        lastLocation?.sourceInformation?.isSimulatedBySoftware == true
        #endif
    }

    private func applyBackgroundLocationIfAllowed() {
        let always = manager.authorizationStatus == .authorizedAlways
        manager.allowsBackgroundLocationUpdates = always
        manager.showsBackgroundLocationIndicator = always
    }

    var hasWhenInUse: Bool {
        authorizationStatus == .authorizedWhenInUse || authorizationStatus == .authorizedAlways
    }

    /// Sync read of a warm fix (<45s) — used so Check In can paint next color
    /// without awaiting GPS (Flutter still validates location, but cached fix
    /// is enough for the local punch + immediate UI).
    var cachedPoint: GeoPoint? {
        guard let lastLocation, Date().timeIntervalSince(lastLocation.timestamp) < 45 else {
            return nil
        }
        return GeoPoint(lat: lastLocation.coordinate.latitude, lon: lastLocation.coordinate.longitude)
    }

    func requestWhenInUse() {
        manager.requestWhenInUseAuthorization()
    }

    /// Requests When-In-Use and waits until the system dialog resolves.
    func requestWhenInUseAsync() async -> Bool {
        let status = manager.authorizationStatus
        if status == .authorizedWhenInUse || status == .authorizedAlways {
            return true
        }
        if status == .denied || status == .restricted {
            return false
        }
        return await withCheckedContinuation { continuation in
            if let stale = authContinuation {
                authContinuation = nil
                stale.resume(returning: hasWhenInUse)
            }
            authContinuation = continuation
            manager.requestWhenInUseAuthorization()
            // Don't hang forever if the system dialog is dismissed without a callback.
            DispatchQueue.main.asyncAfter(deadline: .now() + 20) { [weak self] in
                guard let self, let pending = self.authContinuation else { return }
                self.authContinuation = nil
                pending.resume(returning: self.hasWhenInUse)
            }
        }
    }

    func requestAlways() {
        manager.requestAlwaysAuthorization()
    }

    func requestAlwaysAsync() async {
        let status = manager.authorizationStatus
        guard status == .authorizedWhenInUse else { return }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            if let stale = alwaysContinuation {
                alwaysContinuation = nil
                stale.resume()
            }
            alwaysContinuation = continuation
            manager.requestAlwaysAuthorization()
            // Resume on auth change (delegate) or after a short settle window.
            // User may keep "While Using" — status won't become Always, so we
            // must not hang the Enable Permissions pass forever.
            DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in
                guard let self, let pending = self.alwaysContinuation else { return }
                self.alwaysContinuation = nil
                pending.resume()
            }
        }
    }

    func currentPoint(timeout: TimeInterval = 12) async throws -> GeoPoint {
        authorizationStatus = manager.authorizationStatus
        guard hasWhenInUse else {
            throw APIError.unknown("Location permission not granted")
        }
        guard CLLocationManager.locationServicesEnabled() else {
            throw APIError.unknown("Location Services are turned off")
        }
        // Prefer a fresh cached fix so Check In → Check Out isn't waiting on GPS.
        // Always yield first so CheckInButton can commit its on-tap color frame
        // before we continue on the main actor (cached path used to run sync and
        // block the run loop — video showed ~1s on the old color with no spinner).
        await Task.yield()
        if let lastLocation, Date().timeIntervalSince(lastLocation.timestamp) < 45 {
            return GeoPoint(lat: lastLocation.coordinate.latitude, lon: lastLocation.coordinate.longitude)
        }
        let location = try await withThrowingTaskGroup(of: CLLocation.self) { group in
            group.addTask { @MainActor in
                try await self.requestOneShotLocation()
            }
            group.addTask {
                try await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                throw APIError.unknown("Location timeout")
            }
            let first = try await group.next()!
            group.cancelAll()
            return first
        }
        return GeoPoint(lat: location.coordinate.latitude, lon: location.coordinate.longitude)
    }

    private func requestOneShotLocation() async throws -> CLLocation {
        if continuation != nil {
            throw APIError.unknown("Location request already in progress")
        }
        return try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            manager.requestLocation()
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            self.authorizationStatus = manager.authorizationStatus
            self.applyBackgroundLocationIfAllowed()
            if manager.authorizationStatus != .notDetermined {
                self.authContinuation?.resume(returning: self.hasWhenInUse)
                self.authContinuation = nil
                self.alwaysContinuation?.resume()
                self.alwaysContinuation = nil
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        Task { @MainActor in
            self.lastLocation = location
            self.lastError = nil
            self.continuation?.resume(returning: location)
            self.continuation = nil
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            self.lastError = error.localizedDescription
            self.continuation?.resume(throwing: error)
            self.continuation = nil
        }
    }
}
