import SwiftUI
import UIKit

/// Flutter `EmployeeBottomNavBar` + `BottomNavItem` + `BottomNavMetrics`.
struct EmployeeTabView: View {
    @Environment(AppEnvironment.self) private var env
    /// Flutter `_mountedTabs` — only build a tab the first time it’s opened.
    @State private var mountedTabs: Set<Int> = [0]
    @State private var offlineToast: String?
    @State private var offlineToastShown = false

    private var showOfflineBanner: Bool {
        env.auth.isAuthenticated && !NetworkMonitor.shared.isEffectivelyOnline
    }

    var body: some View {
        let metrics = BottomNavMetrics.current()
        let showTabBar = env.router.showsEmployeeTabBar
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                // Flutter `OfflineBanner` (AppGuard) — yellow strip when authenticated + offline.
                if showOfflineBanner {
                    OfflineBanner()
                }

                if env.join.showUnverifiedBanner, let company = env.join.activeCompanyName {
                    UnverifiedAccountBanner(companyName: company)
                        .padding(.horizontal, ObecnoPage.horizontal)
                        .padding(.top, 8)
                }

                // Flutter `IndexedStack` — keep Clock / Attendance / Alerts / More alive.
                ZStack {
                    tabPage(0) { NavigationStack { ClockScreen() } }
                    tabPage(1) { AttendanceScreen() }
                    tabPage(2) {
                        AlertsScreen()
                            .onAppear {
                                env.alerts.setTabVisible(true)
                                applyPendingAlertsFilter()
                            }
                            .onDisappear { env.alerts.setTabVisible(false) }
                    }
                    tabPage(3) { MoreScreen() }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(.bottom, showTabBar ? metrics.barHeight : 0)

            if showTabBar {
                employeeBottomBar(metrics: metrics)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            if let offlineToast {
                Text(offlineToast)
                    .font(ObecnoFont.poppins(14, weight: .medium))
                    .foregroundStyle(ObecnoColors.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 12).fill(ObecnoColors.redBrand))
                    .padding(.horizontal, 24)
                    .padding(.bottom, (showTabBar ? metrics.barHeight : 0) + 24)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            if let deviceToast = env.unregisteredDeviceToast {
                Text(deviceToast)
                    .font(ObecnoFont.poppins(14, weight: .medium))
                    .foregroundStyle(ObecnoColors.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 12).fill(ObecnoColors.black))
                    .padding(.horizontal, 24)
                    .padding(.bottom, (showTabBar ? metrics.barHeight : 0) + 24)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: showTabBar)
        .animation(.easeInOut(duration: 0.2), value: showOfflineBanner)
        .animation(.easeInOut(duration: 0.2), value: offlineToast)
        .background(ObecnoColors.background.ignoresSafeArea())
        // Flutter Scaffold bottomNavigationBar reaches the physical bottom; it does
        // NOT add MediaQuery.padding.bottom under the labels — only metrics.paddingV.
        .ignoresSafeArea(.container, edges: .bottom)
        .onChange(of: NetworkMonitor.shared.isEffectivelyOnline) { _, online in
            if online {
                offlineToastShown = false
                offlineToast = nil
            } else {
                maybeShowOfflineToast()
            }
        }
        .onAppear {
            if showOfflineBanner { maybeShowOfflineToast() }
        }
        .task {
            // Warm secondary tabs without blocking Clock first paint.
            mountedTabs.insert(1)
            if env.router.selectedTab == 2 {
                mountedTabs.insert(2)
                applyPendingAlertsFilter()
            }
            await env.devices.refreshAndRegister()
            let deviceName = env.devices.devices.first(where: \.isCurrent)?.name
                ?? env.devices.devices.first?.name
                ?? "This device"
            env.alerts.observeDeviceStatus(env.devices.approvalState, deviceName: deviceName)
            if env.devices.approvalState == .blocked {
                env.router.root = .deviceBlocked
            }
            env.startSmartAttendanceIfNeeded()
            if let userId = env.auth.user?.id {
                await env.leaves.ensureLoaded(userId: userId)
                env.alerts.syncLeaveAlerts(from: env.leaves.requests, notify: true)
                env.startLeaveAlertPolling(userId: userId)
            }
            env.startDeviceStatusPolling()
        }
        .onDisappear {
            env.stopDeviceStatusPolling()
        }
        .onChange(of: env.router.selectedTab) { _, tab in
            mountedTabs.insert(tab)
            if tab == 2 {
                applyPendingAlertsFilter()
            }
        }
    }

    /// Flutter `ToastHelper.noInternet` — once per offline stretch.
    private func maybeShowOfflineToast() {
        guard showOfflineBanner, !offlineToastShown else { return }
        offlineToastShown = true
        offlineToast = "Internet not available"
        Task {
            try? await Task.sleep(nanoseconds: 2_400_000_000)
            withAnimation { offlineToast = nil }
        }
    }

    private func applyPendingAlertsFilter() {
        let (filter, leaveKey) = env.router.takePendingAlertsFilter()
        if filter != nil || leaveKey != nil {
            env.alerts.applyFilter(filter, leaveKey: leaveKey)
        }
    }

    @ViewBuilder
    private func tabPage<Content: View>(_ index: Int, @ViewBuilder content: () -> Content) -> some View {
        if mountedTabs.contains(index) {
            let selected = env.router.selectedTab == index
            content()
                .opacity(selected ? 1 : 0)
                .scaleEffect(selected ? 1 : 0.985)
                .allowsHitTesting(selected)
                // Soft cross-fade + tiny scale when switching tabs (keeps list content mounted).
                .animation(.easeInOut(duration: 0.18), value: env.router.selectedTab)
        }
    }

    // MARK: - Bar (Flutter `bottomNavigationBar` Container)

    private func employeeBottomBar(metrics: BottomNavMetrics) -> some View {
        HStack(alignment: .center, spacing: 10) {
            navItem(0, "Clock", ObecnoAsset.navClockActive, ObecnoAsset.navClockInactive, metrics: metrics)
            navItem(1, "Attendance", ObecnoAsset.navAttendanceActive, ObecnoAsset.navAttendanceInactive, metrics: metrics)
            navItem(
                2,
                "Alerts",
                ObecnoAsset.navAlertsActive,
                ObecnoAsset.navAlertsInactive,
                metrics: metrics,
                badge: env.alerts.showNavBadge
            )
            navItem(3, "More", ObecnoAsset.navMoreActive, ObecnoAsset.navMoreInactive, metrics: metrics)
        }
        .padding(.horizontal, metrics.paddingH)
        .padding(.top, metrics.paddingV)
        // Leave a clear band above the home-indicator (reference AppNav gap),
        // without going back to the full safe-area inset.
        .padding(.bottom, metrics.bottomPadding)
        .frame(maxWidth: .infinity)
        // ZStack proposes full height — keep the bar hug its content.
        .fixedSize(horizontal: false, vertical: true)
        .background {
            // Flutter: `color: kWhite` + `BoxShadow(black 0.05, blur 10)`.
            ObecnoColors.white
                .shadow(color: .black.opacity(0.05), radius: 10, x: 0, y: -2)
        }
    }

    private func navItem(
        _ index: Int,
        _ title: String,
        _ active: String,
        _ inactive: String,
        metrics: BottomNavMetrics,
        badge: Bool = false
    ) -> some View {
        let selected = env.router.selectedTab == index
        let labelColor = selected ? ObecnoColors.primary : ObecnoColors.grey
        return Button {
            let previous = env.router.selectedTab
            mountedTabs.insert(index)
            withAnimation(.easeInOut(duration: 0.18)) {
                env.router.selectedTab = index
            }
            if index == 2 {
                env.alerts.setTabVisible(true)
                applyPendingAlertsFilter()
            } else if previous == 2 {
                env.alerts.setTabVisible(false)
            }
        } label: {
            // Flutter `BottomNavItem`: equal-width column, icon slot + gap + label.
            VStack(spacing: metrics.iconLabelGap) {
                ZStack {
                    ObecnoImage(
                        name: selected ? active : inactive,
                        folder: "Navigation",
                        height: metrics.iconSize,
                        width: metrics.iconSize
                    )
                    if badge && index == 2 {
                        // Flutter `AlertsNavIcon` badge ≈ 0.45 * iconSize.
                        Circle()
                            .fill(ObecnoColors.redBrand)
                            .frame(width: metrics.iconSize * 0.45, height: metrics.iconSize * 0.45)
                            .offset(x: metrics.iconSize * 0.38, y: -metrics.iconSize * 0.28)
                    }
                }
                .frame(width: metrics.slotSize, height: metrics.slotSize)

                Text(title)
                    .font(ObecnoFont.poppins(metrics.labelSize))
                    .foregroundStyle(labelColor)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
            }
            .frame(maxWidth: .infinity)
            .fixedSize(horizontal: false, vertical: true)
            .contentShape(Rectangle())
        }
        .buttonStyle(NavPressButtonStyle())
    }
}

/// Flutter `OfflineBanner` — yellow strip, red copy.
struct OfflineBanner: View {
    var body: some View {
        Text("No internet connection")
            .font(ObecnoFont.poppins(14, weight: .medium))
            .foregroundStyle(ObecnoColors.red)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .padding(.horizontal, 16)
            .background(Color(hex: 0xFFE6A1))
    }
}

/// Flutter `ButtonAnimations.press(pressedScale: 0.97)`.
private struct NavPressButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.28, dampingFraction: 0.72), value: configuration.isPressed)
    }
}

/// Flutter `BottomNavMetrics.of(context)` — width-based phone continuum.
private struct BottomNavMetrics {
    var iconSize: CGFloat
    var labelSize: CGFloat
    var iconLabelGap: CGFloat
    var paddingH: CGFloat
    var paddingV: CGFloat
    var bottomPadding: CGFloat

    var slotSize: CGFloat { iconSize + 6 }

    /// Intrinsic bar height (top pad + icons/labels + bottom pad).
    var barHeight: CGFloat {
        paddingV + slotSize + iconLabelGap + labelSize + bottomPadding
    }

    static func current() -> BottomNavMetrics {
        let width = UIScreen.main.bounds.width
        let textScale = min(max(UIFont.preferredFont(forTextStyle: .body).pointSize / 17, 0.9), 1.15)
        // Prefer home-indicator inset so labels never sit under the system bar (HIG).
        let safeBottom = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)?
            .safeAreaInsets.bottom ?? 20
        let bottomPad = max(safeBottom + 4, 20)
        let base: BottomNavMetrics
        if width < 360 {
            base = BottomNavMetrics(iconSize: 16, labelSize: 11, iconLabelGap: 4, paddingH: 8, paddingV: 10, bottomPadding: bottomPad)
        } else if width < 400 {
            base = BottomNavMetrics(iconSize: 18, labelSize: 12, iconLabelGap: 5, paddingH: 12, paddingV: 12, bottomPadding: bottomPad)
        } else if width < 600 {
            base = BottomNavMetrics(iconSize: 20, labelSize: 13, iconLabelGap: 5, paddingH: 16, paddingV: 12, bottomPadding: bottomPad)
        } else {
            base = BottomNavMetrics(iconSize: 22, labelSize: 13, iconLabelGap: 5, paddingH: 20, paddingV: 14, bottomPadding: bottomPad)
        }
        guard textScale != 1 else { return base }
        return BottomNavMetrics(
            iconSize: base.iconSize * textScale,
            labelSize: base.labelSize * textScale,
            iconLabelGap: base.iconLabelGap,
            paddingH: base.paddingH,
            paddingV: base.paddingV,
            bottomPadding: base.bottomPadding
        )
    }
}

struct ManagerUnsupportedScreen: View {
    @Environment(AppEnvironment.self) private var env
    var body: some View {
        VStack(spacing: 16) {
            AppText.h4("Managers use a different app")
            AppText.p1("This iOS build is the employee client only.", color: ObecnoColors.subText)
            MyButton(title: "Sign out", backgroundColor: ObecnoColors.primary) {
                Task { await env.auth.logout(); env.router.resetToLogin() }
            }
        }
        .padding(24)
        .background(ObecnoColors.background.ignoresSafeArea())
    }
}
