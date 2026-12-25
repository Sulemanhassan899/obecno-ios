import SwiftUI

/// Flutter `LeaveFormat` helpers for leave UI strings.
enum LeaveFormat {
    private static let dayMonthYearFmt: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "d MMM yyyy"
        return f
    }()

    private static let dayMonthYearCommaFmt: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "d MMM, yyyy"
        return f
    }()

    private static let headerFullFmt: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "d MMMM yyyy"
        return f
    }()

    private static let timelineFmt: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "d MMM - yyyy h:mma"
        return f
    }()

    private static let dayMonthYearShortFmt: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "d MMM yy"
        return f
    }()

    private static let weekdayFullFmt: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "EEEE - dd MMM yyyy"
        return f
    }()

    private static let monthYearFmt: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "MMMM yyyy"
        return f
    }()

    private static let monthYearShortFmt: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "MMM yy"
        return f
    }()

    static func dayMonthYear(_ date: Date) -> String { dayMonthYearFmt.string(from: date) }
    static func headerFull(_ date: Date) -> String { headerFullFmt.string(from: date) }
    static func timelineStamp(_ date: Date) -> String { timelineFmt.string(from: date) }
    static func weekdayFull(_ date: Date) -> String { weekdayFullFmt.string(from: date) }
    static func monthYear(_ date: Date) -> String { monthYearFmt.string(from: date) }
    static func monthYearShort(_ date: Date) -> String { monthYearShortFmt.string(from: date) }

    /// Default Leave History Duration chip — `Jul 25 – Dec 25` (joining → now).
    static func historyDefaultDurationLabel(start: Date, end: Date) -> String {
        "\(monthYearShort(start)) – \(monthYearShort(end))"
    }

    /// Flutter `DateTime.tryParse` — handles ISO and `yyyy-MM-dd HH:mm:ss`.
    static func parseDateTime(_ raw: String) -> Date? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let isoFrac = ISO8601DateFormatter()
        isoFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = isoFrac.date(from: trimmed) { return d }

        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        if let d = iso.date(from: trimmed) { return d }

        let formats = [
            "yyyy-MM-dd HH:mm:ss",
            "yyyy-MM-dd'T'HH:mm:ss",
            "yyyy-MM-dd'T'HH:mm:ssZ",
            "yyyy-MM-dd'T'HH:mm:ssXXXXX",
            "yyyy-MM-dd HH:mm",
            "yyyy-MM-dd",
        ]
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        for fmt in formats {
            f.dateFormat = fmt
            if let d = f.date(from: trimmed) { return d }
        }
        if trimmed.contains(" "), !trimmed.contains("T") {
            let asISO = trimmed.replacingOccurrences(of: " ", with: "T")
            if let d = iso.date(from: asISO) { return d }
            if let d = iso.date(from: asISO + "Z") { return d }
            f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
            if let d = f.date(from: asISO) { return d }
        }
        return nil
    }

    static func timelineStamp(_ raw: String) -> String {
        guard let d = parseDateTime(raw) else { return raw }
        return timelineStamp(d)
    }

    static func dayMonthYearShort(_ date: Date) -> String {
        dayMonthYearShortFmt.string(from: date).lowercased()
    }

    static func daysLabel(_ days: Int) -> String {
        "\(days) \(days == 1 ? "Day" : "Days")"
    }

    static func availableLabel(_ available: Double) -> String {
        let n = Int(available.rounded())
        let padded = n < 10 ? String(format: "%02d", n) : "\(n)"
        return "\(padded) Available"
    }

    static func range(start: Date, end: Date) -> String {
        if Calendar.current.isDate(start, inSameDayAs: end) {
            return dayMonthYear(start)
        }
        return "\(dayMonthYearFmt.string(from: start)) - \(dayMonthYearCommaFmt.string(from: end))"
    }

    static func rangeWithDays(start: String, end: String, days: Int) -> String {
        guard let s = AttendanceFormatters.parseISODate(start),
              let e = AttendanceFormatters.parseISODate(end) else {
            return "\(start) → \(end) • \(daysLabel(days))"
        }
        return "\(range(start: s, end: e)) • \(daysLabel(days))"
    }

    static func statusColor(_ status: LeaveStatus) -> Color {
        switch status {
        case .approved: return ObecnoColors.primary
        case .rejected: return ObecnoColors.danger
        case .pending: return ObecnoColors.warning
        default: return ObecnoColors.grey
        }
    }
}

/// Shared leave push-screen chrome — Flutter `BackButtonBg` (Book-a-Demo circle).
struct LeaveScreenChrome<Content: View>: View {
    let title: String
    @ViewBuilder var content: () -> Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            BackButtonBg(title: title) { dismiss() }
                .padding(.horizontal, ObecnoPage.horizontal)
            content()
        }
        .background(ObecnoColors.background.ignoresSafeArea())
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
    }
}

struct LeaveStatusChip: View {
    let status: LeaveStatus

    private var colors: (bg: Color, fg: Color) {
        switch status {
        case .pending:
            return (Color(hex: 0xFFF4E5), Color(hex: 0xD4920A))
        case .approved:
            return (Color(hex: 0xE6F8EF), ObecnoColors.primary)
        case .rejected:
            return (Color(hex: 0xFFE8EA), ObecnoColors.danger)
        default:
            return (ObecnoColors.greyContainer, ObecnoColors.grey)
        }
    }

    var body: some View {
        Text(status.label)
            .font(ObecnoFont.poppins(11, weight: .semibold))
            .foregroundStyle(colors.fg)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Capsule().fill(colors.bg))
    }
}

struct LeaveRequestCardView: View {
    let request: LeaveRequest

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                AppText(text: request.typeName, size: 16, weight: .semibold, align: .leading)
                Spacer()
                LeaveStatusChip(status: request.status)
            }
            AppText.p2(
                LeaveFormat.rangeWithDays(start: request.startDate, end: request.endDate, days: request.dayCount),
                color: ObecnoColors.grey,
                align: .leading
            )
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .appSheetCard(radius: 18)
    }
}

/// Flutter `LeavesScreen`.
struct LeavesScreen: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var showApply = false
    @State private var detailRequest: LeaveRequest?
    @State private var editRequest: LeaveRequest?

    var body: some View {
        let vm = env.leaves
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                BackButtonBg(title: "Leaves") { dismiss() }
                    .padding(.horizontal, ObecnoPage.horizontal)

                ShimmerRefreshView(onRefresh: {
                    guard let userId = env.auth.user?.id else { return }
                    await vm.load(userId: userId)
                }) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            summaryCard(vm)
                            linksCard
                            if !vm.recentRequests.isEmpty {
                                AppText(text: "Recent Requests", size: 16, weight: .semibold, align: .leading)
                                    .padding(.top, 8)
                                ForEach(vm.recentRequests) { req in
                                    Button { detailRequest = req } label: {
                                        LeaveRequestCardView(request: req)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            Spacer().frame(height: 100)
                        }
                        .padding(.horizontal, ObecnoPage.horizontal)
                        .padding(.top, 16)
                    }
                }
            }

            Button { showApply = true } label: {
                Text("Apply for Leave")
                    .font(ObecnoFont.poppins(16, weight: .medium))
                    .foregroundStyle(ObecnoColors.white)
                    .frame(width: 200)
                    .padding(.vertical, 14)
                    .background(Capsule().fill(ObecnoColors.black))
                    .shadow(color: .black.opacity(0.25), radius: 10, y: 4)
            }
            .buttonStyle(.plain)
            .padding(.bottom, 16)
        }
        .background(ObecnoColors.background.ignoresSafeArea())
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .task {
            if let userId = env.auth.user?.id {
                await vm.ensureLoaded(userId: userId)
                vm.watchPendingStatuses(userId: userId)
            }
        }
        .onDisappear { vm.unwatchPendingStatuses() }
        .sheet(isPresented: $showApply) { ApplyLeaveSheet() }
        .sheet(item: $detailRequest) { req in
            LeaveDetailSheet(request: req, onEdit: { editRequest = req })
        }
        .sheet(item: $editRequest) { req in
            ApplyLeaveSheet(existing: req)
        }
    }

    private func summaryCard(_ vm: LeavesViewModel) -> some View {
        let b = vm.balances
        return VStack(spacing: 0) {
            HStack(spacing: 0) {
                leaveStatCell(value: "\(b.allAvailable)", total: "\(b.allTotal)", label: "All Leaves", color: ObecnoColors.primary)
                Rectangle().fill(ObecnoColors.border).frame(width: 1, height: 48)
                leaveStatCell(value: "\(b.casualAvailable)", total: "\(b.casualTotal)", label: "Casual Leaves", color: ObecnoColors.purple)
                Rectangle().fill(ObecnoColors.border).frame(width: 1, height: 48)
                leaveStatCell(value: "\(b.sickAvailable)", total: "\(b.sickTotal)", label: "Sick Leaves", color: ObecnoColors.purple)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 18)

            Divider().overlay(ObecnoColors.border)

            NavigationLink {
                LeaveTypesScreen()
                    .hidesEmployeeTabBar()
            } label: {
                HStack {
                    AppText.p1("Leave types", align: .leading)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(ObecnoColors.grey)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(ObecnoColors.white)
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(ObecnoColors.border, lineWidth: 1)
                )
        )
    }

    private func leaveStatCell(value: String, total: String, label: String, color: Color) -> some View {
        VStack(spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(value)
                    .font(ObecnoFont.poppins(22, weight: .semibold))
                    .foregroundStyle(color)
                Text(" / \(total)")
                    .font(ObecnoFont.poppins(22, weight: .medium))
                    .foregroundStyle(ObecnoColors.black)
            }
            AppText.caption(label, color: ObecnoColors.grey)
        }
        .frame(maxWidth: .infinity)
    }

    private var linksCard: some View {
        VStack(spacing: 0) {
            NavigationLink {
                LeaveHistoryScreen()
                    .hidesEmployeeTabBar()
            } label: {
                linkRow(
                    "Leaves History",
                    icon: ObecnoAsset.calendarDay,
                    iconSize: 20,
                    paddingLeft: 14
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Divider().overlay(ObecnoColors.border).padding(.horizontal, 16)
            NavigationLink {
                HolidaysCalendarScreen()
                    .hidesEmployeeTabBar()
            } label: {
                linkRow(
                    "Holidays Calendar",
                    icon: ObecnoAsset.leavesFilledIcon,
                    iconSize: 26,
                    paddingLeft: 10
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(6)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(ObecnoColors.white)
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(ObecnoColors.border, lineWidth: 1)
                )
        )
    }

    private func linkRow(_ title: String, icon: String, iconSize: CGFloat, paddingLeft: CGFloat) -> some View {
        HStack(spacing: 12) {
            ObecnoImage(name: icon, height: iconSize, width: iconSize)
            AppText.p1(title, align: .leading)
            Spacer()
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(ObecnoColors.grey)
        }
        .padding(.leading, paddingLeft)
        .padding(.trailing, 10)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

struct LeaveApplyScreen: View {
    var body: some View { ApplyLeaveSheet() }
}

struct LeaveTypesScreen: View {
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        LeaveScreenChrome(title: "Leave types") {
            let vm = env.leaves
            ShimmerRefreshView(onRefresh: {
                guard let userId = env.auth.user?.id else { return }
                await vm.load(userId: userId)
            }) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 8) {
                            ObecnoImage(name: ObecnoAsset.infoCircle, height: 25, width: 25)
                            AppText.p2(vm.quotaResetLabel, color: ObecnoColors.subText, align: .leading)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Color(red: 0.918, green: 0.949, blue: 1.0))
                        )

                        ForEach(vm.types) { type in
                            leaveTypeCard(type)
                        }
                    }
                    .padding(.horizontal, ObecnoPage.horizontal)
                    .padding(.top, 12)
                    .padding(.bottom, 24)
                }
            }
        }
        .task {
            if let userId = env.auth.user?.id {
                await env.leaves.ensureLoaded(userId: userId)
            }
        }
    }

    private func leaveTypeCard(_ type: LeaveType) -> some View {
        let used = Int(type.used.rounded())
        let total = Int(type.total.rounded())
        let progress = type.progress
        let accent: Color = {
            if progress <= 0 { return ObecnoColors.primary }
            if progress <= 0.33 { return ObecnoColors.primary }
            if progress < 0.7 { return ObecnoColors.purple }
            return ObecnoColors.danger
        }()
        let usedLabel = used == 0 ? "0" : String(format: "%02d", used)
        let totalLabel = String(format: "%02d", total)

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                AppText(text: type.name, size: 16, weight: .medium, align: .leading)
                Spacer()
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text(usedLabel)
                        .font(ObecnoFont.poppins(18, weight: .bold))
                        .foregroundStyle(progress <= 0 ? ObecnoColors.primary : accent)
                    Text(" / \(totalLabel)")
                        .font(ObecnoFont.poppins(16, weight: .medium))
                        .foregroundStyle(ObecnoColors.black)
                }
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(ObecnoColors.greyContainer.opacity(0.7)).frame(height: 6)
                    Capsule()
                        .fill(progress <= 0 ? ObecnoColors.greyContainer : accent)
                        .frame(width: max(progress <= 0 ? 0 : 4, geo.size.width * progress), height: 6)
                }
            }
            .frame(height: 6)

            HStack {
                AppText.caption(type.resetLabel, color: ObecnoColors.grey, align: .leading)
                Spacer()
                HStack(spacing: 2) {
                    AppText.caption("View details", color: ObecnoColors.subText)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(ObecnoColors.subText)
                }
            }
        }
        .padding(16)
        .appSheetCard(radius: 16)
    }
}

struct LeaveHistoryScreen: View {
    @Environment(AppEnvironment.self) private var env
    @State private var statusFilter: LeaveStatus?
    @State private var rangeStart: Date?
    @State private var rangeEnd: Date?
    @State private var showStatusFilter = false
    @State private var showDateFilter = false
    @State private var detailRequest: LeaveRequest?

    private var filtered: [LeaveRequest] {
        env.leaves.requests.filter { req in
            if let statusFilter, req.status != statusFilter { return false }
            if let start = rangeStart {
                let end = rangeEnd ?? start
                guard let rs = AttendanceFormatters.parseISODate(req.startDate),
                      let re = AttendanceFormatters.parseISODate(req.endDate) else { return true }
                return re >= Calendar.current.startOfDay(for: start)
                    && rs <= Calendar.current.startOfDay(for: end)
            }
            return true
        }
    }

    private var durationLabel: String {
        if let start = rangeStart {
            let end = rangeEnd ?? start
            if Calendar.current.isDate(start, inSameDayAs: end) {
                return LeaveFormat.dayMonthYearShort(start)
            }
            return "\(LeaveFormat.dayMonthYearShort(start)) - \(LeaveFormat.dayMonthYearShort(end))"
        }
        // Default chip (no active filter): joining month → current month → `Jul 25 – Dec 25`.
        let end = Date()
        let start: Date = {
            if let raw = env.auth.user?.joiningDate,
               let d = AttendanceFormatters.parseISODate(String(raw.prefix(10))) {
                return d
            }
            return Calendar.current.date(byAdding: .month, value: -5, to: end) ?? end
        }()
        return LeaveFormat.historyDefaultDurationLabel(start: start, end: end)
    }

    private var statusLabel: String {
        statusFilter?.label ?? "All types"
    }

    var body: some View {
        LeaveScreenChrome(title: "Leave History") {
            VStack(spacing: 0) {
                filtersCard
                    .padding(.horizontal, ObecnoPage.horizontal)
                    .padding(.top, 12)
                    .padding(.bottom, 14)

                ShimmerRefreshView(onRefresh: {
                    guard let userId = env.auth.user?.id else { return }
                    await env.leaves.load(userId: userId)
                }) {
                    ScrollView {
                        LazyVStack(spacing: 10) {
                            if filtered.isEmpty {
                                AppText.p2("No leave history", color: ObecnoColors.subText)
                                    .padding(.top, 40)
                            } else {
                                ForEach(filtered) { req in
                                    Button { detailRequest = req } label: {
                                        LeaveRequestCardView(request: req)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(.horizontal, ObecnoPage.horizontal)
                        .padding(.bottom, 24)
                    }
                }
            }
        }
        .task {
            if let userId = env.auth.user?.id {
                await env.leaves.ensureLoaded(userId: userId)
                env.leaves.watchPendingStatuses(userId: userId)
            }
        }
        .onDisappear { env.leaves.unwatchPendingStatuses() }
        .sheet(isPresented: $showStatusFilter) {
            LeaveStatusFilterSheet(selected: statusFilter) { statusFilter = $0 }
        }
        .sheet(isPresented: $showDateFilter) {
            LeaveHistoryDatePickerSheet(initialStart: rangeStart, initialEnd: rangeEnd) { start, end in
                rangeStart = start
                rangeEnd = end
            }
        }
        .sheet(item: $detailRequest) { req in
            LeaveDetailSheet(request: req)
        }
    }

    private var filtersCard: some View {
        // Figma ~90 hug. `fixedSize(vertical:)` stops HStack from eating leftover VStack height.
        HStack(alignment: .center, spacing: 0) {
            Button { showDateFilter = true } label: {
                filterHalf(label: "Duration", value: durationLabel) {
                    ObecnoImage(name: ObecnoAsset.calendarDay, height: 16, width: 16)
                }
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity)

            Rectangle()
                .fill(ObecnoColors.border)
                .frame(width: 1)
                .padding(.vertical, 10)
                .padding(.horizontal, 8)

            Button { showStatusFilter = true } label: {
                filterHalf(label: "Show", value: statusLabel) {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(ObecnoColors.grey)
                }
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 4)
        .fixedSize(horizontal: false, vertical: true)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(ObecnoColors.white)
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(ObecnoColors.border, lineWidth: 1)
                )
        )
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func filterHalf<Trailing: View>(
        label: String,
        value: String,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(ObecnoFont.poppins(12, weight: .regular))
                .foregroundStyle(ObecnoColors.grey)
                .lineLimit(1)
            HStack(spacing: 6) {
                Text(value)
                    .font(ObecnoFont.poppins(14, weight: .semibold))
                    .foregroundStyle(ObecnoColors.black)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                trailing()
                    .frame(width: 16, height: 16)
                    .fixedSize()
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// Flutter `HolidaysCalendarScreen` — company calendar card + public holidays / birthdays / events.
struct HolidaysCalendarScreen: View {
    @Environment(AppEnvironment.self) private var env
    @State private var month = Calendar.current.date(
        from: Calendar.current.dateComponents([.year, .month], from: Date())
    ) ?? Date()

    private var allowedYears: Set<Int> {
        let y = Calendar.current.component(.year, from: Date())
        return [y, y + 1]
    }

    private var upcomingItems: [CompanyCalendarListItem] {
        env.leaves.upcomingCalendarListItems(years: allowedYears)
    }

    private var groupedUpcoming: [(year: Int, items: [CompanyCalendarListItem])] {
        var map: [Int: [CompanyCalendarListItem]] = [:]
        for item in upcomingItems {
            guard let d = AttendanceFormatters.parseISODate(item.date) else { continue }
            let year = Calendar.current.component(.year, from: d)
            map[year, default: []].append(item)
        }
        return map.keys.sorted().map { year in
            (year, (map[year] ?? []).sorted { $0.date < $1.date })
        }
    }

    var body: some View {
        LeaveScreenChrome(title: "Holidays Calendar") {
            ShimmerRefreshView(onRefresh: {
                guard let userId = env.auth.user?.id else { return }
                await env.leaves.load(userId: userId)
                await env.leaves.loadCalendarMonth(month)
            }) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        companyCalendarCard

                        AppText(text: "Public holidays", size: 16, weight: .semibold, align: .leading)

                        if groupedUpcoming.isEmpty {
                            AppText.p2("No holidays found", color: ObecnoColors.grey)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 28)
                        } else {
                            ForEach(Array(groupedUpcoming.enumerated()), id: \.element.year) { idx, group in
                                if idx > 0 {
                                    AppText.h5("\(group.year)", weight: .semibold, align: .leading)
                                        .padding(.top, 4)
                                }
                                ForEach(group.items) { item in
                                    upcomingCard(item)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, ObecnoPage.horizontal)
                    .padding(.top, 12)
                    .padding(.bottom, 24)
                }
            }
        }
        .task {
            if let userId = env.auth.user?.id {
                await env.leaves.ensureLoaded(userId: userId)
            }
            await env.leaves.loadCalendarMonth(month)
        }
        .onChange(of: month) { _, newMonth in
            Task { await env.leaves.loadCalendarMonth(newMonth) }
        }
    }

    private var companyCalendarCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                ObecnoImage(name: ObecnoAsset.calendarDay, height: 16, width: 16)
                AppText(text: "Company calendar", size: 16, weight: .semibold, align: .leading)
            }

            HStack {
                Button {
                    month = Calendar.current.date(byAdding: .month, value: -1, to: month) ?? month
                } label: {
                    Image(systemName: "chevron.left").foregroundStyle(ObecnoColors.black)
                }
                Spacer()
                AppText(text: LeaveFormat.monthYear(month), size: 16, weight: .bold)
                Spacer()
                Button {
                    month = Calendar.current.date(byAdding: .month, value: 1, to: month) ?? month
                } label: {
                    Image(systemName: "chevron.right").foregroundStyle(ObecnoColors.black)
                }
            }

            legendRow

            calendarGrid
        }
        .padding(20)
        .appSheetCard(radius: 18)
        .gesture(
            DragGesture(minimumDistance: 24)
                .onEnded { value in
                    let delta = HolidaysCalendarSwipe.monthDelta(
                        primaryVelocity: Double(value.velocity.width)
                    )
                    guard delta != 0 else { return }
                    month = Calendar.current.date(byAdding: .month, value: delta, to: month) ?? month
                }
        )
    }

    private var legendRow: some View {
        FlowLegend(items: [
            (Color(hex: 0xDDE1E6), "Sat / Sun"),
            (Color(hex: 0x5B8DEF), "Public holiday"),
            (Color(hex: 0xF48FB1), "Birthday"),
            (ObecnoColors.primary, "Approved leave"),
            (ObecnoColors.warning, "Pending leave"),
        ])
    }

    private var daysInMonth: [Date?] {
        let cal = Calendar.current
        guard let range = cal.range(of: .day, in: .month, for: month),
              let first = cal.date(from: cal.dateComponents([.year, .month], from: month))
        else { return [] }
        let weekday = cal.component(.weekday, from: first)
        let leading = (weekday + 5) % 7 // Monday-first
        var cells: [Date?] = Array(repeating: nil, count: leading)
        for day in range {
            if let date = cal.date(byAdding: .day, value: day - 1, to: first) {
                cells.append(date)
            }
        }
        while cells.count % 7 != 0 { cells.append(nil) }
        return cells
    }

    private var calendarGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
            ForEach(["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"], id: \.self) { d in
                AppText.caption(d, color: ObecnoColors.grey)
                    .frame(maxWidth: .infinity)
            }
            ForEach(Array(daysInMonth.enumerated()), id: \.offset) { _, day in
                calendarCell(day)
            }
        }
    }

    @ViewBuilder
    private func calendarCell(_ day: Date?) -> some View {
        if let day {
            let iso = AttendanceViewModel.dayString(from: day)
            let holiday = env.leaves.holidays.first { $0.date == iso }
            let dayBirthdays = env.leaves.birthdaysMatching(day: day)
            let dayEvents = env.leaves.eventsOn(day: day)
            let leaveReqs = env.leaves.requestsForDay(day)
            let approved = leaveReqs.contains { $0.status == .approved }
            let pending = leaveReqs.contains { $0.status == .pending }
            let hasLeave = approved || pending
            let hasPendingOnly = pending && !approved
            let hasBirthday = !dayBirthdays.isEmpty
            let isWeekend = Calendar.current.isDateInWeekend(day)
            let isToday = Calendar.current.isDateInToday(day)

            // Flutter `_buildCell` fill / border priority.
            let fill: Color = {
                if hasLeave { return hasPendingOnly ? Color(hex: 0xFFF8E1) : Color(hex: 0xE6F9F0) }
                if holiday != nil { return Color(hex: 0xE8F0FE) }
                if hasBirthday { return Color(hex: 0xFDE8F0) }
                if !dayEvents.isEmpty { return Color(hex: 0xE8F0FE) }
                if isWeekend { return Color(hex: 0xF3F4F6) }
                return ObecnoColors.white
            }()
            let border: Color = {
                if isToday { return Color(hex: 0x1A2332) }
                if hasLeave { return hasPendingOnly ? ObecnoColors.warning : ObecnoColors.primary }
                if holiday != nil { return Color(hex: 0x5B8DEF) }
                if hasBirthday { return Color(hex: 0xF48FB1) }
                if isWeekend { return Color(hex: 0xDDE1E6) }
                return ObecnoColors.border
            }()
            let dayNumberColor: Color = hasLeave ? Color(hex: 0x0A7A45) : Color(hex: 0x333333)

            VStack(alignment: .leading, spacing: 2) {
                Text("\(Calendar.current.component(.day, from: day))")
                    .font(ObecnoFont.poppins(10, weight: isToday ? .bold : .semibold))
                    .foregroundStyle(dayNumberColor)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if let holiday {
                    eventChip(holiday.name, color: Color(hex: 0x5B8DEF))
                }
                ForEach(dayBirthdays.prefix(2)) { bday in
                    eventChip(bday.name, color: Color(hex: 0xAD1457))
                }
                ForEach(dayEvents.prefix(1)) { event in
                    eventChip(event.name, color: Color(hex: 0x5B8DEF))
                }
                if approved, let req = leaveReqs.first(where: { $0.status == .approved }) {
                    eventChip(req.typeName, color: Color(hex: 0x0A7A45))
                } else if pending, let req = leaveReqs.first(where: { $0.status == .pending }) {
                    eventChip(req.typeName, color: Color(hex: 0x8A6A00))
                }
            }
            .padding(3)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(fill)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(border, lineWidth: isToday ? 1.8 : 1)
                    )
            )
        } else {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.clear)
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(ObecnoColors.border.opacity(0.45), lineWidth: 1)
                )
                .frame(height: 48)
        }
    }

    private func eventChip(_ text: String, color: Color) -> some View {
        Text(text)
            .font(ObecnoFont.poppins(8, weight: .semibold))
            .foregroundStyle(color)
            .lineLimit(1)
            .padding(.horizontal, 3)
            .padding(.vertical, 2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                Capsule().fill(ObecnoColors.white.opacity(0.92))
            )
    }

    private func upcomingCard(_ item: CompanyCalendarListItem) -> some View {
        let accent: Color = {
            switch item.kind {
            case .birthday: return Color(hex: 0xF48FB1)
            case .event: return Color(hex: 0x5B8DEF)
            case .holiday: return Color(hex: 0x5B8DEF)
            }
        }()
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                if let d = AttendanceFormatters.parseISODate(item.date) {
                    AppText.p2(LeaveFormat.weekdayFull(d), color: ObecnoColors.grey, align: .leading)
                }
                Spacer()
                Text(item.kindLabel)
                    .font(ObecnoFont.poppins(11, weight: .medium))
                    .foregroundStyle(accent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(accent.opacity(0.12)))
            }
            HStack {
                AppText.p2(item.name, align: .leading)
                Spacer()
                AppText.p2(LeaveFormat.daysLabel(item.days), color: ObecnoColors.grey)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .appSheetCard(radius: 16)
    }
}

/// Simple wrapping legend for company calendar.
private struct FlowLegend: View {
    let items: [(Color, String)]

    var body: some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 130), alignment: .leading)],
            alignment: .leading,
            spacing: 8
        ) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                HStack(spacing: 6) {
                    Circle().fill(item.0).frame(width: 8, height: 8)
                    AppText.caption(item.1, color: ObecnoColors.subText, align: .leading)
                }
            }
        }
    }
}
