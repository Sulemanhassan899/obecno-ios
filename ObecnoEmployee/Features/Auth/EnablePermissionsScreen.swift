import SwiftUI
import UIKit
import UserNotifications

/// Flutter `CommonImageView(height: 16)` — original asset colors, equal height.
private struct EqualPermissionIcon: View {
    let name: String
    var size: CGFloat = 16

    var body: some View {
        Group {
            if let ui = ObecnoAsset.uiImage(name)?.obecnoTrimmedTransparent() {
                Image(uiImage: ui)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(height: size)
            } else {
                ObecnoImage(name: name, height: size)
            }
        }
        .frame(width: size, height: size, alignment: .center)
    }
}

private extension UIImage {
    func obecnoTrimmedTransparent() -> UIImage? {
        guard let cg = cgImage else { return nil }
        let w = cg.width
        let h = cg.height
        guard w > 0, h > 0 else { return nil }
        guard let data = cg.dataProvider?.data,
              let ptr = CFDataGetBytePtr(data) else { return self }
        let bpp = max(cg.bitsPerPixel / 8, 1)
        let bytesPerRow = cg.bytesPerRow
        var minX = w, minY = h, maxX = 0, maxY = 0
        var found = false
        for y in 0..<h {
            for x in 0..<w {
                let a = ptr[y * bytesPerRow + x * bpp + (bpp >= 4 ? 3 : 0)]
                if a > 16 {
                    found = true
                    minX = min(minX, x)
                    minY = min(minY, y)
                    maxX = max(maxX, x)
                    maxY = max(maxY, y)
                }
            }
        }
        guard found else { return self }
        let rect = CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
        guard let cropped = cg.cropping(to: rect) else { return self }
        return UIImage(cgImage: cropped, scale: scale, orientation: imageOrientation)
    }
}

/// Flutter `ToastHelper` permission toasts (via `SnackbarHelper` pill).
private enum PermissionToastKind {
    case allGranted
    /// Denied / missing — red pill (not orange).
    case pleaseAllow
    case requestError

    var message: String {
        switch self {
        case .allGranted: return "All permissions granted"
        case .pleaseAllow: return "Please allow location access"
        case .requestError: return "Error requesting permissions"
        }
    }

    var background: Color {
        switch self {
        case .allGranted: return ObecnoColors.toastGreen
        case .pleaseAllow, .requestError: return ObecnoColors.redBrand
        }
    }

    var duration: TimeInterval {
        switch self {
        case .allGranted: return 2
        case .pleaseAllow: return 3
        case .requestError: return 3
        }
    }
}

/// Flutter `enable_permission.dart`
struct EnablePermissionsScreen: View {
    @Environment(AppEnvironment.self) private var env
    @State private var busy = false
    @State private var toastMessage: String?
    @State private var toastBackground: Color = ObecnoColors.toastDark
    @State private var toastIcon: String?
    @State private var toastTask: Task<Void, Never>?
    @State private var navigatingAway = false
    @State private var runAgainWhenIdle = false
    @State private var showOpenSettingsAlert = false

    var body: some View {
        ZStack(alignment: .top) {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(spacing: 0) {
                        ObecnoImage(
                            name: ObecnoAsset.enablePermission,
                            height: 200,
                            fit: .fit
                        )
                        .frame(maxWidth: .infinity)
                        .frame(height: 200)
                        .padding(.top, 8)

                        AppText.h4("Enable App Permissions")
                            .padding(.top, 16)

                        AppText.p2(
                            "We need a few permissions to make attendance work smoothly",
                            color: ObecnoColors.subText
                        )
                        .padding(.top, 10)
                        .padding(.horizontal, 8)

                        VStack(spacing: 0) {
                            permissionTile(
                                icon: ObecnoAsset.locationPin,
                                title: "Location Access",
                                subtitle: "Used for office-based check-ins and reminders"
                            )
                            permissionTile(
                                icon: ObecnoAsset.bell,
                                title: "Notifications",
                                subtitle: "Never miss a check-in or check-out"
                            )
                            permissionTile(
                                icon: ObecnoAsset.locationPin,
                                title: "Motion & Fitness",
                                subtitle: "Improves location accuracy for check-in"
                            )
                        }
                        .padding(.top, 48)
                    }
                }
                .scrollDismissesKeyboard(.interactively)

                // Flutter `showLoadingSpinner: false`
                MyButton(
                    title: "Continue",
                    backgroundColor: ObecnoColors.black,
                    isLoading: false
                ) {
                    Task { await handleContinue(fromResume: false) }
                }
                .disabled(busy || navigatingAway)
                .opacity(busy ? 0.7 : 1)
                .padding(.top, 8)
                .padding(.bottom, 8)
            }
            .padding(.horizontal, ObecnoPage.horizontal)

            // Flutter `SnackbarHelper` — top pill toast
            if let toastMessage {
                ToastBanner(
                    message: toastMessage,
                    background: toastBackground,
                    foreground: ObecnoColors.white,
                    iconName: toastIcon
                )
                .padding(.top, 12)
                .transition(.move(edge: .top).combined(with: .opacity))
                .zIndex(10)
            }
        }
        .background(ObecnoColors.background.ignoresSafeArea(.container))
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .animation(.easeOut(duration: 0.35), value: toastMessage)
        .alert("Notifications are off", isPresented: $showOpenSettingsAlert) {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            Button("Continue anyway", role: .cancel) {
                Task { await finishAndGoHome() }
            }
        } message: {
            Text("Enable notifications in Settings to get check-in reminders, or continue with location only.")
        }
    }

    private func permissionTile(icon: String, title: String, subtitle: String) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 5) {
                EqualPermissionIcon(name: icon, size: 16)
                AppText.p2(title)
            }
            AppText.p2(subtitle, color: ObecnoColors.subText)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 26)
    }

    // MARK: - Toasts (Flutter ToastHelper + SnackbarHelper)

    @MainActor
    private func showToast(_ kind: PermissionToastKind) {
        toastTask?.cancel()
        toastMessage = kind.message
        toastBackground = kind.background
        toastIcon = nil
        let seconds = kind.duration
        toastTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard !Task.isCancelled else { return }
            withAnimation { toastMessage = nil }
        }
    }

    // MARK: - Continue flow (Flutter `_runPermissionPass`)

    @MainActor
    private func handleContinue(fromResume: Bool) async {
        if navigatingAway { return }
        if busy {
            runAgainWhenIdle = true
            return
        }
        busy = true
        defer {
            busy = false
            if runAgainWhenIdle, !navigatingAway {
                runAgainWhenIdle = false
                Task { await handleContinue(fromResume: true) }
            }
        }

        if await shouldGoHome() {
            await finishAndGoHome()
            return
        }

        // Apple HIG: request only what is needed — When-In-Use location for clock.
        // Notifications are useful but must not hard-block; denied → Settings path.
        if !isLocationGranted() {
            _ = await LocationService.shared.requestWhenInUseAsync()
            try? await Task.sleep(nanoseconds: 500_000_000)
        }

        if !(await isNotificationsGranted()) {
            let settings = await UNUserNotificationCenter.current().notificationSettings()
            if settings.authorizationStatus == .denied {
                showOpenSettingsAlert = true
                return
            }
            let allowed = await requestNotificationsPermission()
            if !allowed {
                let after = await UNUserNotificationCenter.current().notificationSettings()
                if after.authorizationStatus == .denied {
                    showOpenSettingsAlert = true
                    return
                }
            }
            try? await Task.sleep(nanoseconds: 400_000_000)
        }

        if !MotionPermission.isGranted {
            _ = await MotionPermission.request()
            try? await Task.sleep(nanoseconds: 300_000_000)
        }

        // Always after core dialogs so Notifications / Motion are not hidden.
        if isLocationGranted() {
            await LocationService.shared.requestAlwaysAsync()
        }

        if navigatingAway { return }

        if await shouldGoHome() {
            await finishAndGoHome()
            return
        }

        showToast(.pleaseAllow)
        if LocationService.shared.authorizationStatus == .notDetermined {
            _ = await LocationService.shared.requestWhenInUseAsync()
        } else if LocationService.shared.authorizationStatus == .denied {
            showOpenSettingsAlert = true
            return
        }
        if await shouldGoHome() {
            await finishAndGoHome()
        }
    }

    @MainActor
    private func finishAndGoHome() async {
        guard !navigatingAway else { return }
        navigatingAway = true
        showToast(.allGranted)
        // Keep green toast visible briefly before route swap (Flutter ~2s toast)
        try? await Task.sleep(nanoseconds: 900_000_000)
        AppPreferences.shared.permissionsSetupCompleted = true
        env.router.routeAfterPermissions()
    }

    private func shouldGoHome() async -> Bool {
        PermissionGate.firstLoginReady(
            location: isLocationGranted(),
            notifications: await isNotificationsGranted(),
            motion: MotionPermission.isGranted
        )
    }

    private func isLocationGranted() -> Bool {
        LocationService.shared.hasWhenInUse
    }

    private func isNotificationsGranted() async -> Bool {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        default:
            return false
        }
    }

    private func requestNotificationsPermission() async -> Bool {
        if await isNotificationsGranted() { return true }
        do {
            return try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }
}
