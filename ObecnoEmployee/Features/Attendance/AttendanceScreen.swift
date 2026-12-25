import SwiftUI

/// Flutter `EmployeeAttendanceScreen` — month list, summary filters, sheets, entrance.
struct AttendanceScreen: View {
    @Environment(AppEnvironment.self) private var env
    @State private var showMonthPicker = false
    @State private var showAddAttendance = false
    @State private var addAttendanceDay = Date()
    @State private var addAttendanceCreating = true
    @State private var addInitialCheckIn: Date?
    @State private var addInitialCheckOut: Date?
    @State private var addInitialBreakStart: Date?
    @State private var addInitialBreakEnd: Date?
    @State private var applyLeaveDay: IdentifiableDate?
    @State private var leaveDetailRequest: LeaveRequest?
    @State private var entranceProgress: CGFloat = 0
    /// Programmatic orb (month change / tab) — pull refresh uses `ShimmerRefreshView`.
    @State private var isOrbRefreshing = false

    var body: some View {
        let vm = env.attendance
        VStack(spacing: 0) {
            staggered(index: 0) {
                Color.clear.frame(height: 16)
            }

            staggered(index: 1) {
                monthHeader(vm)
                    .padding(.bottom, 12)
            }

            staggered(index: 2) {
                listBody(vm)
            }
        }
        .padding(.horizontal, ObecnoPage.horizontal)
        .background(ObecnoColors.background.ignoresSafeArea())
        .sheet(item: Binding(
            get: { vm.selectedDay },
            set: { vm.selectedDay = $0 }
        )) { day in
            attendanceSheet(for: day)
        }
        .sheet(isPresented: $showMonthPicker) {
            MonthYearPickerSheet(
                initial: vm.monthDate,
                minDate: joiningMinDate,
                onSelected: { date in
                    vm.setMonth(date)
                    showMonthPicker = false
                    Task { await reload(vm, withOrb: true) }
                }
            )
        }
        .sheet(isPresented: $showAddAttendance) {
            AddAttendanceSheet(
                day: addAttendanceDay,
                initialCheckIn: addInitialCheckIn,
                initialCheckOut: addInitialCheckOut,
                initialBreakStart: addInitialBreakStart,
                initialBreakEnd: addInitialBreakEnd,
                isCreating: addAttendanceCreating
            ) { draft in
                env.attendance.submitAttendanceDraft(draft, isCreating: addAttendanceCreating)
            }
        }
        .sheet(item: $applyLeaveDay) { item in
            ApplyLeaveSheet(initialDate: item.date)
        }
        .sheet(item: $leaveDetailRequest) { req in
            LeaveDetailSheet(request: req)
        }
        .task {
            vm.applyJoiningDate(env.auth.user?.joiningDate)
            if let userId = env.auth.user?.id {
                await vm.load(userId: userId, mergeTodayEvents: env.clock.todayEvents)
                await env.leaves.ensureLoaded(userId: userId)
                vm.applyLeaveOverlays(env.leaves.requests)
            }
            playEntrance()
        }
        .onChange(of: env.router.selectedTab) { _, tab in
            // Tab resume: soft-refresh only. Replaying `playEntrance()` zeros opacity
            // for ~0.55s and feels like the module is still loading.
            guard tab == 1 else { return }
            Task { await reload(vm, withOrb: false) }
        }
    }

    private var joiningMinDate: Date? {
        guard let raw = env.auth.user?.joiningDate else { return nil }
        return AttendanceFormatters.parseISODate(String(raw.prefix(10)))
    }

    @ViewBuilder
    private func listBody(_ vm: AttendanceViewModel) -> some View {
        let showInitialLoader = vm.isLoading && vm.days.isEmpty && !isOrbRefreshing
        OrbRefreshHost(
            isRefreshing: $isOrbRefreshing,
            revealDuration: .milliseconds(320),
            orbSpeed: 72
        ) {
            Group {
                if showInitialLoader {
                    AttendanceListShimmer()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let error = vm.errorMessage, vm.days.isEmpty {
                    emptyState(title: "No Record", subtitle: error)
                } else if vm.days.isEmpty && !vm.isLoading {
                    emptyState(title: "No Record", subtitle: "You don’t have any records yet")
                } else {
                    // Flutter `ShimmerRefreshIndicator(instagramStyle: true, showOrb: true)`.
                    ShimmerRefreshView(
                        triggerFraction: 0.40,
                        orbSize: 200,
                        revealDuration: .milliseconds(320),
                        orbColor: ObecnoColors.primary,
                        orbSpeed: 72
                    ) {
                        await reload(vm, withOrb: false)
                        await MainActor.run { playEntrance() }
                    } content: {
                        LazyVStack(spacing: 0) {
                            AttendanceSummaryCard(
                                summary: vm.monthSummary,
                                selectedFilter: vm.summaryFilter,
                                onFilterTap: { vm.toggleSummaryFilter($0) }
                            )
                            .padding(.bottom, 20)

                            if vm.summaryFilter != nil && vm.displayDays.isEmpty {
                                AppText.p2("No Attendance Found", color: ObecnoColors.grey, align: .center)
                                    .padding(.vertical, 40)
                            }

                            ForEach(Array(vm.displayDays.enumerated()), id: \.element.id) { index, day in
                                dayRow(day, vm: vm)
                                    .opacity(Double(entranceProgress))
                                    .offset(y: (1 - entranceProgress) * (8 + CGFloat(min(index, 8)) * 2))
                            }
                        }
                        .padding(.bottom, 24)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func staggered<Content: View>(index: Int, @ViewBuilder content: () -> Content) -> some View {
        let start = CGFloat(index) / 3.0 * 0.35
        let local = max(0, min(1, (entranceProgress - start) / 0.28))
        content()
            .opacity(Double(local))
            .offset(y: (1 - local) * 14)
    }

    private func playEntrance() {
        entranceProgress = 0
        withAnimation(.easeOut(duration: 0.55)) {
            entranceProgress = 1
        }
    }

    @ViewBuilder
    private func attendanceSheet(for day: AttendanceDay) -> some View {
        let parsed = AttendanceFormatters.parseISODate(day.date) ?? Date()
        let hasPunches = day.checkIn != nil || day.checkOut != nil
        let hasPendingAdd = env.attendance.editRequests.contains {
            $0.date == day.date && $0.status.lowercased() == "pending"
        }
        let decided = env.leaves.requestsForDay(parsed).first {
            $0.status == .approved || $0.status == .rejected
        }
        let destination = AttendanceDayRouting.destination(
            classification: day.classification,
            hasPunches: hasPunches,
            hasPendingAdd: hasPendingAdd,
            decidedLeave: decided != nil
        )
        switch destination {
        case .leaveDetail:
            if let decided {
                LeaveDetailSheet(request: decided)
            } else {
                AttendanceDayOverviewSheet(
                    day: parsed,
                    leaveType: day.leaveType,
                    leaveNote: day.note,
                    onAddAttendance: { prepareAddAttendance(day: parsed, creating: true) },
                    onApplyLeave: {
                        env.attendance.selectedDay = nil
                        applyLeaveDay = IdentifiableDate(date: parsed)
                    },
                    onOpenLeaveDetail: {}
                )
            }
        case .holiday:
            HolidayBottomSheet(
                day: parsed,
                title: day.note?.hasPrefix("Weekend") == true
                    || day.classification == .weekend
                    ? "Weekend Holiday"
                    : (day.note ?? "Public Holiday")
            ) {
                prepareAddAttendance(day: parsed, creating: true)
            }
        case .overview:
            AttendanceDayOverviewSheet(
                day: parsed,
                leaveType: day.leaveType ?? env.leaves.requestsForDay(parsed).first?.typeName,
                leaveNote: day.note ?? env.leaves.requestsForDay(parsed).first?.reason,
                onAddAttendance: {
                    prepareAddAttendance(day: parsed, creating: true)
                },
                onApplyLeave: {
                    env.attendance.selectedDay = nil
                    applyLeaveDay = IdentifiableDate(date: parsed)
                },
                onOpenLeaveDetail: {
                    if let match = env.leaves.requestsForDay(parsed).first {
                        leaveDetailRequest = match
                    }
                }
            )
        case .details:
            AttendanceDetailsSheet(
                day: day,
                onEditAttendance: {
                    prepareAddAttendance(
                        day: parsed,
                        creating: false,
                        checkIn: combineDayTime(parsed, day.checkIn),
                        checkOut: combineDayTime(parsed, day.checkOut)
                    )
                },
                onOpenLeave: {
                    if let match = env.leaves.requestsForDay(parsed).first {
                        leaveDetailRequest = match
                    }
                }
            )
        }
    }

    private func prepareAddAttendance(
        day: Date,
        creating: Bool,
        checkIn: Date? = nil,
        checkOut: Date? = nil,
        breakStart: Date? = nil,
        breakEnd: Date? = nil
    ) {
        addAttendanceDay = day
        addAttendanceCreating = creating
        addInitialCheckIn = checkIn
        addInitialCheckOut = checkOut
        addInitialBreakStart = breakStart
        addInitialBreakEnd = breakEnd
        showAddAttendance = true
    }

    private func combineDayTime(_ day: Date, _ clock: String?) -> Date? {
        guard let parts = MonthSummary.parseClockPublic(clock) else { return nil }
        var comps = Calendar.current.dateComponents([.year, .month, .day], from: day)
        comps.hour = parts.hour
        comps.minute = parts.minute
        comps.second = 0
        return Calendar.current.date(from: comps)
    }

    private func monthHeader(_ vm: AttendanceViewModel) -> some View {
        HStack {
            Button {
                guard vm.canGoPrevious else { return }
                vm.shiftMonth(-1)
                Task { await reload(vm, withOrb: true) }
            } label: {
                Image(systemName: "chevron.left")
                    .foregroundStyle(vm.canGoPrevious ? ObecnoColors.black : ObecnoColors.black.opacity(0.3))
                    .frame(width: 32, height: 32)
            }
            .disabled(!vm.canGoPrevious)

            Spacer()

            Button { showMonthPicker = true } label: {
                HStack(spacing: 8) {
                    ObecnoImage(name: ObecnoAsset.calendar, height: 18, width: 18)
                    AppText.p2(monthTitle(vm.monthDate), color: ObecnoColors.subText)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(ObecnoColors.black)
                }
            }
            .buttonStyle(.plain)

            Spacer()

            Button {
                guard vm.canGoNext else { return }
                vm.shiftMonth(1)
                Task { await reload(vm, withOrb: true) }
            } label: {
                Image(systemName: "chevron.right")
                    .foregroundStyle(vm.canGoNext ? ObecnoColors.black : ObecnoColors.black.opacity(0.3))
                    .frame(width: 32, height: 32)
            }
            .disabled(!vm.canGoNext)
        }
        .frame(height: 42)
    }

    @ViewBuilder
    private func dayRow(_ day: AttendanceDay, vm: AttendanceViewModel) -> some View {
        let weekendContext = AttendanceListGrouping.isWeekendContext(day)
        let workedOnHoliday = day.classification == .holiday
            && (day.checkIn != nil || day.checkOut != nil)

        switch day.classification {
        case .leave:
            AttendanceDayTile(
                day: day,
                weekendContext: false,
                workedOnHoliday: false
            ) {
                vm.select(day)
            }
            .padding(.vertical, 4)
        case .weekend where day.checkIn == nil && day.checkOut == nil && day.leaveType == nil:
            AttendanceWeekendCard(label: day.note ?? "Weekend")
                .padding(.vertical, 10)
        case .holiday where day.checkIn == nil && day.checkOut == nil:
            AttendanceHolidayCard(
                title: day.note ?? "Public Holiday",
                date: fullWeekdayDate(day.date)
            ) {
                vm.select(day)
            }
            .padding(.vertical, 6)
        default:
            AttendanceDayTile(
                day: day,
                weekendContext: weekendContext && !workedOnHoliday,
                workedOnHoliday: workedOnHoliday
            ) {
                vm.select(day)
            }
            .padding(.vertical, 4)
        }
    }

    private func emptyState(title: String, subtitle: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "tray")
                .font(.system(size: 48))
                .foregroundStyle(ObecnoColors.grey.opacity(0.7))
            AppText(text: title, size: 14, weight: .semibold, color: ObecnoColors.grey)
            AppText.p2(subtitle, color: ObecnoColors.grey.opacity(0.7))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func reload(_ vm: AttendanceViewModel, withOrb: Bool = false) async {
        if withOrb {
            await MainActor.run { isOrbRefreshing = true }
        }
        vm.applyJoiningDate(env.auth.user?.joiningDate)
        if let userId = env.auth.user?.id {
            await vm.load(userId: userId, mergeTodayEvents: env.clock.todayEvents)
            await env.leaves.ensureLoaded(userId: userId)
            vm.applyLeaveOverlays(env.leaves.requests)
        }
        if withOrb {
            // `OrbRefreshHost` runs the shimmer reveal when this flips false.
            await MainActor.run {
                isOrbRefreshing = false
                playEntrance()
            }
        }
    }

    private func monthTitle(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "MMMM yyyy"
        return f.string(from: date)
    }

    private func fullWeekdayDate(_ iso: String) -> String {
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.dateFormat = "yyyy-MM-dd"
        guard let date = parser.date(from: iso) else { return iso }
        let out = DateFormatter()
        out.locale = Locale(identifier: "en_US_POSIX")
        out.dateFormat = "EEE, d MMM yyyy"
        return out.string(from: date)
    }
}

/// Sheet(item:) wrapper so Apply Leave always seeds the tapped day.
struct IdentifiableDate: Identifiable, Hashable {
    var id: TimeInterval { date.timeIntervalSince1970 }
    let date: Date
}

// MARK: - Flutter-matching widgets

private struct AttendanceSummaryCard: View {
    let summary: MonthSummary
    let selectedFilter: AttendanceSummaryFilter?
    let onFilterTap: (AttendanceSummaryFilter) -> Void

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 0) {
                statItem(
                    value: "\(summary.workingDays)",
                    suffix: " / \(summary.totalDays)",
                    valueColor: ObecnoColors.primary,
                    label: "Working Days",
                    filter: .workingDays
                )
                dividerV
                statItem(
                    value: "\(summary.absentOrLeaves)",
                    valueColor: ObecnoColors.purple,
                    label: "Absent / Leaves",
                    filter: .absentOrLeaves
                )
            }
            Divider().overlay(ObecnoColors.divider)
            HStack(spacing: 0) {
                statItem(
                    value: String(format: "%02d", summary.lateCheckIns),
                    valueColor: ObecnoColors.red,
                    label: "Late Check-in",
                    filter: .lateCheckIn
                )
                dividerV
                statItem(
                    value: "\(summary.lateCheckOuts)",
                    valueColor: ObecnoColors.primary,
                    label: "Late Check-out",
                    filter: .lateCheckOut
                )
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(ObecnoColors.white)
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(ObecnoColors.border, lineWidth: 1)
                )
        )
    }

    private var dividerV: some View {
        Rectangle()
            .fill(ObecnoColors.divider)
            .frame(width: 1, height: 40)
            .padding(.horizontal, 14)
    }

    private func statItem(
        value: String,
        suffix: String? = nil,
        valueColor: Color,
        label: String,
        filter: AttendanceSummaryFilter
    ) -> some View {
        let selected = selectedFilter == filter
        return Button {
            onFilterTap(filter)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 0) {
                    AppText.h5(value, color: valueColor, weight: .semibold, align: .leading)
                    if let suffix {
                        AppText.h5(suffix, color: ObecnoColors.subText, weight: .semibold, align: .leading)
                    }
                }
                AppText(text: label, size: 12, weight: .medium, color: ObecnoColors.grey, align: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 10)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(selected ? valueColor.opacity(0.08) : .clear)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(selected ? valueColor.opacity(0.35) : .clear, lineWidth: 1)
                    )
            )
        }
        .buttonStyle(AttendancePressStyle())
    }
}

private struct AttendanceDayTile: View {
    let day: AttendanceDay
    var weekendContext: Bool = false
    var workedOnHoliday: Bool = false
    let onTap: () -> Void

    private var isOnLeave: Bool { day.classification == .leave }
    private var isAbsent: Bool { day.classification == .absent && day.checkIn == nil }
    private var missingOut: Bool {
        let out = AttendanceFormatters.displayClock(day.checkOut)
        return (out == nil || out == "--:-- PM")
            && (day.classification == .present || day.classification == .partial || workedOnHoliday)
    }

    private var tileTint: Color? {
        if workedOnHoliday { return Color(hex: 0xEFF6FF) }
        if weekendContext { return ObecnoColors.containerYellow }
        return nil
    }

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 0) {
                dateBox
                Spacer(minLength: 16)
                if missingOut {
                    ObecnoImage(name: ObecnoAsset.triangleExclamation, height: 20, width: 20)
                }
                Spacer(minLength: 30)
                trailingContent
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .background(
                Group {
                    if let tileTint {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(tileTint)
                    }
                }
            )
        }
        .buttonStyle(AttendancePressStyle())
    }

    private var dateBox: some View {
        VStack(spacing: 2) {
            AppText(text: dayNumber, size: 16, weight: .bold, color: ObecnoColors.black, align: .center)
            AppText.p2(weekday, color: ObecnoColors.grey)
        }
        .frame(width: 60, height: 60)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(ObecnoColors.white)
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(ObecnoColors.grey.opacity(0.3), lineWidth: 1)
                )
        )
    }

    @ViewBuilder
    private var trailingContent: some View {
        if isAbsent {
            Circle()
                .fill(ObecnoColors.grey.opacity(0.2))
                .frame(width: 22, height: 22)
                .overlay(AppText.caption("-", color: ObecnoColors.grey))
        } else if isOnLeave {
            HStack(spacing: 12) {
                Circle().fill(ObecnoColors.grey.opacity(0.3)).frame(width: 7, height: 7)
                Text("On Leave")
                    .font(ObecnoFont.poppins(14, weight: .medium))
                    .foregroundStyle(ObecnoColors.leaveChipText)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(ObecnoColors.leaveChipBg))
                Image(systemName: "chevron.right")
                    .font(.system(size: 14))
                    .foregroundStyle(ObecnoColors.grey)
            }
        } else {
            let inText = AttendanceFormatters.displayClock(day.checkIn)
            let outText = AttendanceFormatters.displayClock(day.checkOut)
            HStack(spacing: 10) {
                AppText.p1(
                    inText ?? "--:-- AM",
                    color: (inText == nil || inText == "--:-- AM") ? ObecnoColors.red : ObecnoColors.subText
                )
                HStack(spacing: 0) {
                    Circle().fill(ObecnoColors.grey.opacity(0.3)).frame(width: 7, height: 7)
                    Rectangle().fill(ObecnoColors.grey.opacity(0.3)).frame(width: 20, height: 2)
                    Circle().fill(ObecnoColors.grey.opacity(0.3)).frame(width: 7, height: 7)
                }
                AppText.p1(
                    outText ?? "--:-- PM",
                    color: (outText == nil || outText == "--:-- PM") ? ObecnoColors.red : ObecnoColors.subText
                )
                Image(systemName: "chevron.right")
                    .font(.system(size: 14))
                    .foregroundStyle(ObecnoColors.grey)
            }
        }
    }

    private var dayNumber: String {
        let parts = day.date.split(separator: "-")
        guard parts.count == 3 else { return "--" }
        return String(Int(parts[2]) ?? 0)
    }

    private var weekday: String {
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.dateFormat = "yyyy-MM-dd"
        guard let date = parser.date(from: day.date) else { return "" }
        let out = DateFormatter()
        out.locale = Locale(identifier: "en_US_POSIX")
        out.dateFormat = "EEE"
        return out.string(from: date)
    }
}

private struct AttendanceWeekendCard: View {
    let label: String

    var body: some View {
        let parts = label.split(separator: ",", maxSplits: 1).map(String.init)
        VStack(spacing: 6) {
            AppText(text: parts.first ?? label, size: 16, weight: .semibold)
            if parts.count > 1 {
                AppText.caption(parts[1].trimmingCharacters(in: .whitespaces), color: ObecnoColors.subText)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
        .padding(.horizontal, 16)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(ObecnoColors.containerYellow)
        )
    }
}

private struct AttendanceHolidayCard: View {
    let title: String
    let date: String
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 6) {
                AppText.h5(title, weight: .medium)
                AppText.p2(date, color: ObecnoColors.subText)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .padding(.horizontal, 16)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(ObecnoColors.holidayBlue)
            )
        }
        .buttonStyle(AttendancePressStyle())
    }
}

/// Flutter `ButtonAnimations.press` — light scale on press.
private struct AttendancePressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Flutter `MonthYearContent` — fixed 120pt wheels, grey capsules, Reset + Done.
struct MonthYearPickerSheet: View {
    let initial: Date
    var minDate: Date? = nil
    let onSelected: (Date) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var monthIndex: Int
    @State private var year: Int

    private static let months = [
        "January", "February", "March", "April", "May", "June",
        "July", "August", "September", "October", "November", "December",
    ]
    private static let wheelHeight: CGFloat = 176
    private static let itemHeight: CGFloat = 44
    /// Flutter sheet content ≈ 16+title+32+176+20+48+16 (+ safe area).
    init(initial: Date, minDate: Date? = nil, onSelected: @escaping (Date) -> Void) {
        self.initial = initial
        self.minDate = minDate
        self.onSelected = onSelected
        let cal = Calendar.current
        var m = cal.component(.month, from: initial) - 1
        var y = cal.component(.year, from: initial)
        Self.clamp(month: &m, year: &y, minDate: minDate)
        _monthIndex = State(initialValue: m)
        _year = State(initialValue: y)
    }

    private var nowMonth: Date {
        let now = Date()
        let cal = Calendar.current
        return cal.date(from: DateComponents(
            year: cal.component(.year, from: now),
            month: cal.component(.month, from: now),
            day: 1
        )) ?? now
    }

    private var minMonth: Date {
        guard let minDate else {
            return Calendar.current.date(from: DateComponents(year: 1800, month: 1, day: 1)) ?? Date()
        }
        let cal = Calendar.current
        return cal.date(from: DateComponents(
            year: cal.component(.year, from: minDate),
            month: cal.component(.month, from: minDate),
            day: 1
        )) ?? minDate
    }

    private var minYear: Int { Calendar.current.component(.year, from: minMonth) }
    private var maxYear: Int { Calendar.current.component(.year, from: nowMonth) }

    private var monthMinIndex: Int {
        year == Calendar.current.component(.year, from: minMonth)
            ? Calendar.current.component(.month, from: minMonth) - 1
            : 0
    }

    private var monthMaxIndex: Int {
        year == Calendar.current.component(.year, from: nowMonth)
            ? Calendar.current.component(.month, from: nowMonth) - 1
            : 11
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                AppText.h5("Select Month & Year", weight: .semibold, align: .leading)
                Spacer(minLength: 12)
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(ObecnoColors.black)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            Spacer().frame(height: 32)

            HStack(spacing: 24) {
                FlutterStyleWheel(
                    values: Array(monthMinIndex...monthMaxIndex),
                    selection: $monthIndex,
                    label: { Self.months[$0] }
                )
                .id("month-\(year)-\(monthMinIndex)-\(monthMaxIndex)")

                FlutterStyleWheel(
                    values: Array(minYear...maxYear),
                    selection: $year,
                    label: { String($0) }
                )
                .id("year-\(minYear)-\(maxYear)")
            }
            .frame(maxWidth: .infinity)
            .frame(height: Self.wheelHeight)

            Spacer().frame(height: 20)

            HStack(spacing: 10) {
                MyButton(
                    title: "Reset",
                    backgroundColor: ObecnoColors.white,
                    fontColor: ObecnoColors.black,
                    borderColor: ObecnoColors.border
                ) {
                    let cal = Calendar.current
                    monthIndex = cal.component(.month, from: initial) - 1
                    year = cal.component(.year, from: initial)
                    clampSelection()
                    dismiss()
                }

                MyButton(title: "Done", backgroundColor: ObecnoColors.secondaryButton) {
                    clampSelection()
                    var comps = DateComponents()
                    comps.year = year
                    comps.month = monthIndex + 1
                    comps.day = 1
                    let date = Calendar.current.date(from: comps) ?? initial
                    onSelected(date)
                    dismiss()
                }
            }
        }
        .padding(16)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        // Flutter `Material(color: kWhite, borderRadius: 25)` — opaque white sheet, no glass.
        .background {
            UnevenRoundedRectangle(
                topLeadingRadius: 25,
                bottomLeadingRadius: 0,
                bottomTrailingRadius: 0,
                topTrailingRadius: 25,
                style: .continuous
            )
            .fill(ObecnoColors.white)
            .ignoresSafeArea()
        }
        .onChange(of: year) { _, _ in clampSelection() }
        .onChange(of: monthIndex) { _, _ in clampSelection() }
        .appSheetPresentation(AppSheetDetents.medium)
    }

    private func clampSelection() {
        var m = monthIndex
        var y = year
        Self.clamp(month: &m, year: &y, minDate: minDate)
        if m != monthIndex { monthIndex = m }
        if y != year { year = y }
        if monthIndex < monthMinIndex { monthIndex = monthMinIndex }
        if monthIndex > monthMaxIndex { monthIndex = monthMaxIndex }
    }

    private static func clamp(month: inout Int, year: inout Int, minDate: Date?) {
        let cal = Calendar.current
        let now = Date()
        let maxY = cal.component(.year, from: now)
        let maxM = cal.component(.month, from: now) - 1
        let minY: Int
        let minM: Int
        if let minDate {
            minY = cal.component(.year, from: minDate)
            minM = cal.component(.month, from: minDate) - 1
        } else {
            minY = 1800
            minM = 0
        }
        if year < minY { year = minY }
        if year > maxY { year = maxY }
        let lower = year == minY ? minM : 0
        let upper = year == maxY ? maxM : 11
        if month < lower { month = lower }
        if month > upper { month = upper }
    }
}

/// Flutter `ListWheelScrollView` — 120×176, itemExtent 44, grey capsule highlight.
private struct FlutterStyleWheel: View {
    let values: [Int]
    @Binding var selection: Int
    let label: (Int) -> String

    private let height: CGFloat = 176
    private let itemHeight: CGFloat = 44
    private let width: CGFloat = 120

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(UIColor.systemGray5)) // ≈ Colors.grey.shade200
                .frame(height: itemHeight)
                .padding(.horizontal, 6)

            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: 0) {
                    ForEach(values, id: \.self) { value in
                        Text(label(value))
                            .font(.system(size: 17, weight: .medium))
                            .foregroundStyle(ObecnoColors.black)
                            .frame(maxWidth: .infinity)
                            .frame(height: itemHeight)
                            .id(value)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: Binding(
                get: { selection as Int? },
                set: { if let v = $0 { selection = v } }
            ))
            .safeAreaPadding(.vertical, (height - itemHeight) / 2)
            .mask(
                LinearGradient(
                    colors: [
                        .clear,
                        .black.opacity(0.35),
                        .black,
                        .black,
                        .black.opacity(0.35),
                        .clear,
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
        }
        .frame(width: width, height: height)
        .clipped()
        .onAppear {
            if !values.contains(selection), let first = values.first {
                selection = first
            }
        }
    }
}
