import CoreLocation
import SwiftUI
import UIKit

struct ClockScreen: View {
    @Environment(AppEnvironment.self) private var env
    @State private var showOfficePicker = false
    @State private var showAttendanceDetails = false
    @State private var showAddAttendance = false
    @State private var entrance = false
    @State private var toastTask: Task<Void, Never>?
    @State private var permissionPollTask: Task<Void, Never>?
    @State private var statusSyncTask: Task<Void, Never>?
    @State private var permissionAlert: String?
    @State private var punchPermissionDeniedMessage: String?
    @State private var lastPermissionSnapshot: String?
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        let clock = env.clock
        let office = env.auth.selectedLocation
        let company = env.auth.user?.company?.name ?? "Company"
        let onBreak = clock.sessionState == .onBreak

        ZStack(alignment: .top) {
            ScrollView {
                VStack(spacing: 0) {
                    staggered(0) {
                        companyHeader(company)
                            .padding(.bottom, 20)
                    }

                    if onBreak {
                        staggered(1) {
                            AppText.p1(
                                "Break started at \(shortTime(clock.breakStartedAt ?? clock.liveClock))",
                                color: ObecnoColors.yellowLight
                            )
                            .padding(.top, 30)
                            .padding(.bottom, 4)
                        }
                    }

                    staggered(onBreak ? 2 : 1) {
                        // Flutter `AppText.bigNumber3(_formattedClock)` — h:mm, no seconds.
                        AppText.bigNumber3(timeString(clock.liveClock))
                            .padding(.vertical, 4)
                    }

                    if clock.sessionEnded {
                        staggered(2) {
                            AppText.p2(
                                "Session has ended. Please login again",
                                color: ObecnoColors.redBrand
                            )
                            .padding(.top, 6)
                        }
                    }

                    if !onBreak {
                        staggered(2) {
                            // Flutter `AttendanceFormat.weekdayDate` → "Thursday, 10 Dec"
                            AppText(text: weekdayDate(clock.liveClock), size: 18, weight: .medium, color: ObecnoColors.grey)
                                .padding(.top, 8)
                                .padding(.bottom, 12)
                        }
                    }

                    // Keep CheckInButton outside stagger `.animation` so color
                    // snaps like Flutter `CheckInButton` (no tween on status).
                    checkInArea(clock: clock, office: office)
                        .opacity(entrance ? 1 : 0)
                        .offset(y: entrance ? 0 : 18)
                        .padding(.bottom, 8)
                        .transaction { $0.animation = nil }

                    if onBreak {
                        staggered(4) {
                            breakDurationInfo(clock)
                                .padding(.bottom, 20)
                        }
                    } else {
                        staggered(4) {
                            locationRow(clock: clock, office: office)
                                .padding(.top, 4)
                                // Flutter ~30pt between location row and leaves/attendance cards.
                                .padding(.bottom, 30)
                        }
                    }

                    if !onBreak {
                        // Flutter: only show AttendanceCard when `hasAnyEventToday`
                        if !clock.todayEvents.isEmpty {
                            staggered(5) {
                                attendanceCard(clock: clock)
                                    .padding(.bottom, 12)
                            }
                        }
                        staggered(6) {
                            leavesCard
                        }
                    }

                }
                .padding(.horizontal, ObecnoPage.horizontal)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            // Let Check-In ripples / glow paint outside the scroll clip box.
            .scrollClipDisabled()

            // Flutter SnackbarHelper — no `.animation` on this ZStack (it was
            // tweening CheckInButton green↔red). Toast appears without anim.
            if clock.toastEvent != .none {
                clockToastBanner(clock.toastEvent)
                    .padding(.top, 8)
                    .zIndex(20)
            }
        }
        .background(ObecnoColors.background.ignoresSafeArea())
        .task {
            // Paint Clock immediately — never hold opacity 0 for network/GPS (HIG + UX).
            if let userId = env.auth.user?.id {
                clock.applyPolicy(from: env.auth.user)
                clock.start(userId: userId)
            }
            withAnimation(.easeOutCubic(duration: 0.45)) {
                entrance = true
            }
            if let userId = env.auth.user?.id {
                await clock.hydrateTodayFromServer()
                await env.leaves.ensureLoaded(userId: userId)
            }
            await clock.refreshGeofence(
                office: office,
                allOffices: env.auth.user?.locations ?? []
            )
            startClockMonitors()
            await recheckClockPermissions()
        }
        .onDisappear {
            clock.stop()
            stopClockMonitors()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task {
                    await recheckClockPermissions()
                    await clock.hydrateTodayFromServer()
                }
            }
        }
        .alert(permissionAlert ?? "", isPresented: Binding(
            get: { permissionAlert != nil },
            set: { if !$0 { permissionAlert = nil } }
        )) {
            Button("OK", role: .cancel) { permissionAlert = nil }
        }
        .alert("Permission Required", isPresented: Binding(
            get: { punchPermissionDeniedMessage != nil },
            set: { if !$0 { punchPermissionDeniedMessage = nil } }
        )) {
            Button("Later", role: .cancel) { punchPermissionDeniedMessage = nil }
            Button("Open Settings") {
                punchPermissionDeniedMessage = nil
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
        } message: {
            Text(punchPermissionDeniedMessage ?? "")
        }
        .onChange(of: clock.toastEvent) { _, newValue in
            guard newValue != .none else { return }
            toastTask?.cancel()
            toastTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 3_500_000_000)
                guard !Task.isCancelled else { return }
                clock.clearToast()
            }
        }
        .onChange(of: env.router.selectedTab) { _, tab in
            if tab == 0 {
                entrance = false
                withAnimation(.easeOutCubic(duration: 0.9)) {
                    entrance = true
                }
            }
        }
        .sheet(isPresented: $showOfficePicker) {
            LocationBottomSheet(
                locations: env.auth.user?.locations ?? [],
                selectedId: env.auth.selectedLocation?.id,
                nearIds: nearOfficeIds(clock: clock)
            ) { loc in
                AppPreferences.shared.selectedLocationId = loc.id
                showOfficePicker = false
                Task {
                    await env.clock.refreshGeofence(
                        office: loc,
                        allOffices: env.auth.user?.locations ?? []
                    )
                }
            }
        }
        .sheet(isPresented: $showAttendanceDetails) {
            ClockAttendanceDetailsSheet(
                day: Calendar.current.startOfDay(for: clock.liveClock),
                events: clock.todayEvents,
                liveClock: clock.liveClock,
                workingElapsed: clock.workingElapsed,
                officeName: env.auth.selectedLocation?.name,
                onEditAttendance: { showAddAttendance = true }
            )
        }
        .sheet(isPresented: $showAddAttendance) {
            AddAttendanceSheet(
                day: Calendar.current.startOfDay(for: clock.liveClock),
                initialCheckIn: clock.todayEvents.first(where: { $0.action == AttendanceAction.checkIn })?.at,
                initialCheckOut: clock.todayEvents.last(where: { $0.action == AttendanceAction.checkOut })?.at,
                initialBreakStart: clock.todayEvents.first(where: { $0.action == AttendanceAction.breakStart })?.at,
                initialBreakEnd: clock.todayEvents.last(where: { $0.action == AttendanceAction.breakEnd })?.at
            ) { draft in
                env.attendance.submitAttendanceDraft(draft, isCreating: false)
            }
        }
    }

    private func nearOfficeIds(clock: ClockViewModel) -> Set<String> {
        guard clock.geofence?.isInside == true,
              let selected = env.auth.selectedLocation?.id else { return [] }
        return [selected]
    }

    // MARK: - Stagger (Flutter `_staggered`)

    @ViewBuilder
    private func staggered<Content: View>(_ index: Int, @ViewBuilder content: () -> Content) -> some View {
        let delay = Double(index) * 0.08
        content()
            .opacity(entrance ? 1 : 0)
            .offset(y: entrance ? 0 : 18)
            // Entrance only — never animate session/button state through this.
            .animation(entrance ? .easeOutCubic(duration: 0.55).delay(delay) : nil, value: entrance)
            .transaction { txn in
                if !entrance { txn.animation = nil }
            }
    }

    // MARK: - Toast

    private func clockToastBanner(_ event: ClockToastEvent) -> some View {
        // Flutter `ToastHelper.checkedIn/Out` uses `kBlack` + leading toast icons.
        ToastBanner(
            message: event.message,
            isError: event.isError,
            background: event.isError ? ObecnoColors.redBrand : ObecnoColors.black,
            foreground: ObecnoColors.white,
            iconName: event.iconName
        )
    }

    // MARK: - Sections

    private func companyHeader(_ name: String) -> some View {
        AppText(text: name, size: 18, weight: .semibold, color: ObecnoColors.black)
            .frame(height: 42)
            .frame(maxWidth: .infinity)
    }

    private func checkInArea(clock: ClockViewModel, office: AuthLocation?) -> some View {
        // Flutter `_configFor` + CheckInButton.
        // Pass `pending*` so the button can flash next color in its own @State
        // on press (video showed ViewModel updates only after GPS completed).
        // Use committed `sessionState` (punch is sync on tap) so UIKit fill and
        // label never diverge the way `pendingDisplayState` did in testing.
        let config = buttonConfig(for: clock.sessionState)
        let nextMain = buttonConfig(for: nextMainState(from: clock.sessionState))
        let breakNext = buttonConfig(for: .onBreak)
        let liveOffice = env.auth.selectedLocation ?? office
        return CheckInButton(
            title: config.title,
            color: config.color,
            uiColor: config.uiColor,
            isOnBreak: clock.sessionState == .onBreak,
            isLoading: clock.showsButtonLoader,
            enabled: clock.canInteract,
            showBreakBadge: config.showBreak,
            pendingTitle: nextMain.title,
            pendingColor: nextMain.color,
            pendingUIColor: nextMain.uiColor,
            pendingIsOnBreak: nextMain.title == "End Break",
            onBreakTap: {
                punchAfterPermissions(clock: clock) {
                    clock.startBreak(office: liveOffice)
                }
            },
            breakPendingTitle: breakNext.title,
            breakPendingColor: breakNext.color,
            breakPendingUIColor: breakNext.uiColor,
            isActive: env.router.selectedTab == 0 && !clock.isSubmitting && clock.canInteract
        ) {
            // Sync punch + hard-disable animations so Color/UIKit fill can't tween.
            var txn = Transaction()
            txn.disablesAnimations = true
            txn.animation = nil
            return punchAfterPermissions(clock: clock) {
                var punched = false
                withTransaction(txn) {
                    switch clock.sessionState {
                    case .idle: punched = clock.checkIn(office: liveOffice)
                    case .checkedIn: punched = clock.checkOut(office: liveOffice)
                    case .onBreak: punched = clock.endBreak(office: liveOffice)
                    }
                }
                return punched
            }
        }
    }

    private func nextMainState(from state: ClockSessionState) -> ClockSessionState {
        switch state {
        case .idle: return .checkedIn
        case .checkedIn: return .idle
        case .onBreak: return .checkedIn
        }
    }

    private func locationRow(clock: ClockViewModel, office: AuthLocation?) -> some View {
        let inside = clock.geofence?.isInside == true
        let officeName = office?.name ?? ""
        let label: String = {
            if inside { return officeName.isEmpty ? "In range" : officeName }
            if officeName.isEmpty { return "Not in range" }
            return "Not in [\(officeName)] range"
        }()

        return Button { showOfficePicker = true } label: {
            HStack(spacing: 6) {
                ObecnoImage(name: ObecnoAsset.locationDot, height: 12, width: 12)
                AppText.p2("Location:", color: ObecnoColors.grey)
                AppText(text: label, size: 14, weight: .semibold, color: inside ? ObecnoColors.primary : ObecnoColors.red)
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(ObecnoColors.black)
            }
        }
        .buttonStyle(.plain)
    }

    /// Flutter `AttendanceCard` — times, locations, Fix time / View details footer.
    private func attendanceCard(clock: ClockViewModel) -> some View {
        let sorted = clock.todayEvents.sorted { $0.at < $1.at }
        let firstIn = AttendanceDisplayTimes.displayCheckIn(
            firstCheckIn: sorted.first(where: { $0.action == AttendanceAction.checkIn })?.at
        )
        let checkIn = sorted.first(where: { $0.at == firstIn && $0.action == AttendanceAction.checkIn })
        // Flutter `AttendanceDisplayTimes` — hide checkout while day still open.
        let lastOut = sorted.last(where: { $0.action == AttendanceAction.checkOut })
        let checkOutAt = AttendanceDisplayTimes.displayCheckOut(
            dayStillOpen: clock.sessionState != .idle,
            lastCheckOut: lastOut?.at
        )
        let checkOut = checkOutAt.flatMap { at in
            sorted.last(where: { $0.action == AttendanceAction.checkOut && $0.at == at })
        }
        let elapsed = flutterDuration(clock.workingElapsed)
        let known = ResolvedLocationDisplay.knownLocations(from: env.auth.user?.locations ?? [])
        let selectedName = env.auth.selectedLocation?.name
        // Flutter `ResolvedLocationText(onlyKnownLocations: true)` — never fall back to office name.
        let checkInLocation: String = {
            guard checkIn != nil else { return "--" }
            return ResolvedLocationDisplay.onlyKnown(
                rawLocation: displayLocation(
                    for: AttendanceAction.checkIn,
                    matching: checkIn?.at,
                    in: sorted
                ),
                knownLocations: known,
                selectedOfficeName: selectedName,
                radiusMeters: clock.policyRadiusMeters ?? GeofenceHelper.defaultRadiusMeters
            )
        }()
        let checkOutLocation: String = {
            guard checkOut != nil else { return "--" }
            return ResolvedLocationDisplay.onlyKnown(
                rawLocation: displayLocation(
                    for: AttendanceAction.checkOut,
                    matching: checkOut?.at,
                    in: sorted
                ),
                knownLocations: known,
                selectedOfficeName: selectedName,
                radiusMeters: clock.policyRadiusMeters ?? GeofenceHelper.defaultRadiusMeters
            )
        }()

        return VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    AppText.p2("Check-In", color: ObecnoColors.primary, align: .leading)
                    Spacer().frame(height: 4)
                    AppText.h4(
                        AttendanceFormatters.time(checkIn?.at),
                        color: ObecnoColors.primary,
                        align: .leading
                    )
                    Spacer().frame(height: 6)
                    AttendanceLocationLabel(text: checkInLocation, isRight: false)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 0) {
                    Circle().fill(ObecnoColors.grey.opacity(0.3)).frame(width: 10, height: 10)
                    Rectangle().fill(ObecnoColors.grey.opacity(0.3)).frame(width: 15, height: 2)
                    AppText(
                        text: checkIn == nil ? "--" : elapsed,
                        size: 14,
                        weight: .semibold
                    )
                    .padding(.horizontal, 6)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    Rectangle().fill(ObecnoColors.grey.opacity(0.3)).frame(width: 15, height: 2)
                    Circle().fill(ObecnoColors.grey.opacity(0.3)).frame(width: 10, height: 10)
                }
                .padding(.top, 22)
                .fixedSize(horizontal: true, vertical: false)

                VStack(alignment: .trailing, spacing: 0) {
                    AppText.p2("Check-Out", color: ObecnoColors.redBrand, align: .trailing)
                    Spacer().frame(height: 4)
                    AppText.h4(
                        AttendanceFormatters.time(checkOut?.at),
                        color: ObecnoColors.redBrand,
                        align: .trailing
                    )
                    Spacer().frame(height: 6)
                    AttendanceLocationLabel(text: checkOutLocation, isRight: true)
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(.horizontal, 16)

            Spacer().frame(height: 16)
            Rectangle()
                .fill(ObecnoColors.border)
                .frame(height: 1)

            // Flutter wraps the whole footer in one InkWell → details.
            // Keep Fix time / View details as separate affordances matching labels.
            HStack {
                Button { showAddAttendance = true } label: {
                    HStack(spacing: 6) {
                        ObecnoImage(name: ObecnoAsset.pen, height: 12, width: 12)
                        AppText.p2("Fix time")
                    }
                }
                .buttonStyle(.plain)
                Spacer()
                Button { showAttendanceDetails = true } label: {
                    HStack(spacing: 6) {
                        AppText.p2("View details")
                        ObecnoImage(name: ObecnoAsset.arrowNextBlack, height: 12, width: 12)
                    }
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 25, style: .continuous)
                .fill(ObecnoColors.white)
                .overlay(
                    RoundedRectangle(cornerRadius: 25, style: .continuous)
                        .stroke(ObecnoColors.border, lineWidth: 1)
                )
        )
    }

    /// Flutter `ClockLeavesCard`
    private var leavesCard: some View {
        NavigationLink {
            LeavesScreen()
                .hidesEmployeeTabBar()
        } label: {
            HStack(spacing: 12) {
                ObecnoImage(name: ObecnoAsset.leavesBg, height: 44, width: 44)
                VStack(alignment: .leading, spacing: 2) {
                    AppText(text: "Leaves", size: 16, weight: .semibold, align: .leading)
                    AppText.caption(
                        "\(env.leaves.totalAvailable) Available",
                        color: ObecnoColors.grey,
                        align: .leading
                    )
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                AppText.p2("Apply for Leave")
                Image(systemName: "chevron.right")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(ObecnoColors.black)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 25, style: .continuous)
                    .fill(ObecnoColors.white)
                    .overlay(
                        RoundedRectangle(cornerRadius: 25, style: .continuous)
                            .stroke(ObecnoColors.border, lineWidth: 1)
                    )
            )
        }
        .buttonStyle(.plain)
    }

    /// Flutter `_buildBreakDurationInfo` — policy duration + ends-at clock time.
    private func breakDurationInfo(_ clock: ClockViewModel) -> some View {
        let policyLabel: String = {
            guard clock.policyBreakMinutes > 0 else { return "--" }
            return flutterDuration(TimeInterval(clock.policyBreakMinutes * 60))
        }()
        let endsLabel = clock.breakEndsAt.map { shortTime($0) } ?? "--"
        return VStack(spacing: 4) {
            AppText.p2("Break duration: \(policyLabel)", color: ObecnoColors.yellowLight)
            AppText.p2("Break ends at: \(endsLabel)", color: ObecnoColors.yellowLight)
        }
    }

    private func buttonConfig(for state: ClockSessionState) -> (title: String, color: Color, uiColor: UIColor, showBreak: Bool) {
        switch state {
        case .idle:
            // Flutter kPrimaryColor 0xFF0ED574
            return ("Check In", ObecnoColors.primary, UIColor(red: 14 / 255, green: 213 / 255, blue: 116 / 255, alpha: 1), false)
        case .checkedIn:
            // Flutter kredColor 0xFFCF1B2B
            return ("Check Out", ObecnoColors.redBrand, UIColor(red: 207 / 255, green: 27 / 255, blue: 43 / 255, alpha: 1), true)
        case .onBreak:
            // Flutter kYellowColor 0xFFF9C433
            return ("End Break", ObecnoColors.yellow, UIColor(red: 249 / 255, green: 196 / 255, blue: 51 / 255, alpha: 1), false)
        }
    }

    /// Flutter `_formattedClock` — 12h without seconds / leading zero (`9:10`).
    private func timeString(_ date: Date) -> String {
        let cal = Calendar.current
        var hour = cal.component(.hour, from: date) % 12
        if hour == 0 { hour = 12 }
        let minute = cal.component(.minute, from: date)
        return String(format: "%d:%02d", hour, minute)
    }

    private func shortTime(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "h:mm a"
        return f.string(from: date)
    }

    /// Flutter `AttendanceFormat.weekdayDate` — `"Thursday, 10 Dec"`.
    private func weekdayDate(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "EEEE, d MMM"
        return f.string(from: date)
    }

    /// Flutter `AttendanceFormat.duration` → `"3h 29m"`.
    private func flutterDuration(_ interval: TimeInterval) -> String {
        let total = max(0, Int(interval))
        let h = total / 3600
        let m = (total % 3600) / 60
        return String(format: "%dh %02dm", h, m)
    }

    /// Flutter `_displayCheckInLocation` / `_displayCheckOutLocation` — location
    /// on the event whose time matches the displayed punch (not a blind fallback).
    private func displayLocation(
        for action: String,
        matching target: Date?,
        in events: [ClockEvent]
    ) -> String? {
        let oldestFirst = events.sorted { $0.at < $1.at }
        if let target {
            if action == AttendanceAction.checkOut {
                var location: String?
                for event in oldestFirst where event.action == action && event.at == target {
                    location = event.location
                }
                return location
            }
            if let match = oldestFirst.first(where: { $0.action == action && $0.at == target }) {
                return match.location
            }
        }
        return oldestFirst.first(where: { $0.action == action })?.location
    }

    /// Keep the existing sync punch when location + motion are already granted.
    /// If a grant is missing: never asked → system dialog; already denied → permission dialog again.
    private func punchAfterPermissions(clock: ClockViewModel, punch: @escaping () -> Bool) -> Bool {
        if clock.punchPermissionsReady {
            return punch()
        }
        Task { @MainActor in
            switch PunchPermissionGate.current() {
            case .punch:
                _ = punch()
            case .requestSystem:
                let ok = await clock.requestPunchPermissions()
                if ok {
                    _ = punch()
                } else if PunchPermissionGate.current() == .showDeniedDialog {
                    presentPunchPermissionDialog()
                } else {
                    clock.statusMessage = "Location and motion permissions are required to record attendance."
                }
            case .showDeniedDialog:
                presentPunchPermissionDialog()
            }
        }
        return false
    }

    private func presentPunchPermissionDialog() {
        if !LocationService.shared.hasWhenInUse && LocationService.shared.cachedPoint == nil {
            punchPermissionDeniedMessage = "Location permission is turned OFF"
        } else if !MotionPermission.isGranted {
            punchPermissionDeniedMessage = "Motion & Fitness permission is turned OFF"
        } else {
            punchPermissionDeniedMessage = "Location and motion permissions are required to record attendance."
        }
    }

    private func startClockMonitors() {
        permissionPollTask?.cancel()
        statusSyncTask?.cancel()
        permissionPollTask = Task { @MainActor in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: UInt64(ClockPollIntervals.permissionSeconds * 1_000_000_000))
                guard !Task.isCancelled else { return }
                await recheckClockPermissions()
            }
        }
        statusSyncTask = Task { @MainActor in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: UInt64(ClockPollIntervals.statusSyncSeconds * 1_000_000_000))
                guard !Task.isCancelled else { return }
                await env.clock.hydrateTodayFromServer()
            }
        }
    }

    private func stopClockMonitors() {
        permissionPollTask?.cancel()
        permissionPollTask = nil
        statusSyncTask?.cancel()
        statusSyncTask = nil
    }

    private func recheckClockPermissions() async {
        guard env.router.selectedTab == 0 else { return }
        let location = LocationService.shared.hasWhenInUse
        let motion = MotionPermission.isGranted
        let gps = CLLocationManager.locationServicesEnabled()
        let snapshot = "\(location)|\(motion)|\(gps)"
        if snapshot == lastPermissionSnapshot { return }
        lastPermissionSnapshot = snapshot
        if !gps {
            permissionAlert = "Turn on Location Services"
            return
        }
        if !location {
            permissionAlert = "Location permission is turned OFF"
            return
        }
        if !motion {
            permissionAlert = "Motion & Fitness permission is turned OFF"
        }
    }
}

private extension Animation {
    static func easeOutCubic(duration: Double) -> Animation {
        .timingCurve(0.33, 1, 0.68, 1, duration: duration)
    }
}
