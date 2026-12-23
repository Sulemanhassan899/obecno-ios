import SwiftUI

struct AlertsScreen: View {
    @Environment(AppEnvironment.self) private var env
    @State private var showMonthPicker = false
    @State private var leaveDetail: LeaveRequest?

    var body: some View {
        let vm = env.alerts
        VStack(spacing: 0) {
            header(vm)
                .padding(.top, 8)
            filterRow(vm)
                .padding(.top, 16)
                .padding(.bottom, 20)

            if vm.isLoading && vm.filtered.isEmpty {
                Spacer()
                ProgressView()
                Spacer()
            } else if vm.filtered.isEmpty {
                Spacer()
                AppText.h6("No alerts", color: ObecnoColors.grey)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        ForEach(grouped(vm.filtered), id: \.label) { group in
                            AppText.h5(group.label, weight: .semibold, align: .leading)
                                .padding(.top, 4)
                            ForEach(group.items) { item in
                                alertCard(item, highlighted: isHighlighted(item, vm: vm))
                            }
                        }
                    }
                    .padding(.bottom, 24)
                }
            }
        }
        .padding(.horizontal, ObecnoPage.horizontal)
        .padding(.top, 8)
        .background(ObecnoColors.background.ignoresSafeArea())
        .sheet(isPresented: $showMonthPicker) {
            MonthYearPickerSheet(initial: vm.month) { date in
                vm.month = date
                showMonthPicker = false
            }
        }
        .sheet(item: $leaveDetail) { req in
            LeaveDetailSheet(request: req)
        }
        .onAppear {
            vm.setTabVisible(true)
            vm.syncLeaveAlerts(from: env.leaves.requests, notify: true)
            if let userId = env.auth.user?.id {
                env.startLeaveAlertPolling(userId: userId)
            }
        }
        .onDisappear { vm.setTabVisible(false) }
        .onChange(of: env.router.pendingAlertsFilter) { _, filter in
            if let filter {
                vm.applyFilter(filter, leaveKey: env.router.pendingAlertsLeaveKey)
                env.router.pendingAlertsFilter = nil
                env.router.pendingAlertsLeaveKey = nil
            }
        }
    }

    private func isHighlighted(_ item: AlertItem, vm: AlertsViewModel) -> Bool {
        guard let key = vm.highlightedLeaveKey else { return false }
        return item.leaveKey == key
            || item.leaveRequestId == key
            || item.leaveKey == "leave_\(key)"
            || item.id == key
    }

    private func header(_ vm: AlertsViewModel) -> some View {
        HStack {
            Button { showMonthPicker = true } label: {
                HStack(spacing: 8) {
                    ObecnoImage(name: ObecnoAsset.calendar, height: 18, width: 18)
                    AppText.p2(monthLabel(vm.month), color: ObecnoColors.subText)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(ObecnoColors.black)
                }
            }
            .buttonStyle(.plain)
            Spacer()
        }
        .frame(height: 42)
    }

    private func filterRow(_ vm: AlertsViewModel) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(AlertFilter.allCases.filter { $0 != .all }.prepending(.all)) { filter in
                    let selected = vm.filter == filter
                    Button {
                        vm.applyFilter(filter)
                    } label: {
                        Text(filter.label)
                            .font(ObecnoFont.poppins(14, weight: .medium))
                            .foregroundStyle(ObecnoColors.black)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(
                                Capsule()
                                    .fill(selected ? ObecnoColors.primarySoft : ObecnoColors.white)
                                    .overlay(
                                        Capsule()
                                            .stroke(selected ? ObecnoColors.primarySoft : ObecnoColors.border, lineWidth: 1)
                                    )
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder
    private func alertCard(_ item: AlertItem, highlighted: Bool) -> some View {
        switch item.category {
        case .reminder, .checkIn, .checkOut:
            reminderStyleCard(item)
        case .leaves:
            leaveStyleCard(item, highlighted: highlighted)
        case .device:
            deviceStyleCard(item)
        case .all:
            reminderStyleCard(item)
        }
    }

    private func reminderStyleCard(_ item: AlertItem) -> some View {
        HStack(alignment: .top, spacing: 10) {
            ObecnoImage(name: ObecnoAsset.reminderClock, height: 18, width: 18)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 12) {
                AppText(text: item.title, size: 16, weight: .semibold, color: ObecnoColors.black, align: .leading)
                HStack(alignment: .top) {
                    AppText.p2(item.body, color: ObecnoColors.grey, align: .leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    AppText.p2(timeLabel(item.createdAt), color: ObecnoColors.grey)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 16)
        .background(cardBackground(highlighted: false))
    }

    private func leaveStyleCard(_ item: AlertItem, highlighted: Bool) -> some View {
        Button {
            openLeave(item)
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 10) {
                    ObecnoImage(name: ObecnoAsset.userImage, height: 40, width: 40)
                        .clipShape(Circle())
                    AppText(text: item.title, size: 16, weight: .semibold, color: ObecnoColors.black, align: .leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    statusChip(item.leaveStatus)
                }
                HStack {
                    AppText.p2(leaveTypeLabel(item), color: ObecnoColors.grey, align: .leading)
                    Spacer()
                    AppText.p2(dateLabel(item.createdAt), color: ObecnoColors.grey)
                }
            }
            .padding(14)
            .background(cardBackground(highlighted: highlighted))
        }
        .buttonStyle(.plain)
    }

    private func deviceStyleCard(_ item: AlertItem) -> some View {
        HStack(alignment: .top, spacing: 10) {
            ObecnoImage(name: ObecnoAsset.linkDevices, height: 22, width: 22)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 8) {
                AppText(text: item.title, size: 16, weight: .semibold, color: ObecnoColors.black, align: .leading)
                AppText.p2(item.body, color: ObecnoColors.grey, align: .leading)
            }
            Spacer()
            AppText.p2(timeLabel(item.createdAt), color: ObecnoColors.grey)
        }
        .padding(14)
        .background(cardBackground(highlighted: false))
    }

    private func statusChip(_ status: LeaveStatus?) -> some View {
        let style: (String, Color) = {
            switch status {
            case .approved: return ("Approved", ObecnoColors.primary)
            case .rejected: return ("Rejected", ObecnoColors.redBrand)
            case .pending: return ("Pending", ObecnoColors.secondaryYellow)
            default: return ("Updated", ObecnoColors.grey)
            }
        }()
        return Text(style.0)
            .font(ObecnoFont.poppins(12, weight: .semibold))
            .foregroundStyle(style.1)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Capsule().fill(style.1.opacity(0.12)))
    }

    private func openLeave(_ item: AlertItem) {
        if let id = item.leaveRequestId,
           let match = env.leaves.requests.first(where: { $0.id == id }) {
            leaveDetail = match
            return
        }
        if let key = item.leaveKey {
            let stripped = key.hasPrefix("leave_") ? String(key.dropFirst(6)) : key
            if let match = env.leaves.requests.first(where: { $0.id == stripped || $0.id == key }) {
                leaveDetail = match
                return
            }
        }
        if let match = env.leaves.requests.first(where: {
            $0.status == item.leaveStatus && item.body.contains($0.typeName)
        }) {
            leaveDetail = match
        }
    }

    private func leaveTypeLabel(_ item: AlertItem) -> String {
        if let id = item.leaveRequestId,
           let match = env.leaves.requests.first(where: { $0.id == id }) {
            return match.typeName
        }
        return item.body.components(separatedBy: " · ").first ?? item.body
    }

    private func cardBackground(highlighted: Bool) -> some View {
        RoundedRectangle(cornerRadius: 18, style: .continuous)
            .fill(ObecnoColors.white)
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(highlighted ? ObecnoColors.primary : ObecnoColors.border, lineWidth: highlighted ? 1.6 : 1)
            )
    }

    private struct AlertGroup {
        let label: String
        let items: [AlertItem]
    }

    private func grouped(_ items: [AlertItem]) -> [AlertGroup] {
        let cal = Calendar.current
        let sorted = items.sorted { $0.createdAt > $1.createdAt }
        var result: [AlertGroup] = []
        var bucket: [AlertItem] = []
        var currentLabel: String?
        for item in sorted {
            let label = groupLabel(item.createdAt, calendar: cal)
            if label != currentLabel {
                if let currentLabel, !bucket.isEmpty {
                    result.append(AlertGroup(label: currentLabel, items: bucket))
                }
                currentLabel = label
                bucket = [item]
            } else {
                bucket.append(item)
            }
        }
        if let currentLabel, !bucket.isEmpty {
            result.append(AlertGroup(label: currentLabel, items: bucket))
        }
        return result
    }

    private func groupLabel(_ date: Date, calendar: Calendar) -> String {
        let day = calendar.startOfDay(for: date)
        let today = calendar.startOfDay(for: Date())
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "d MMM"
        let base = f.string(from: date)
        if day == today { return "\(base) - Today" }
        if let y = calendar.date(byAdding: .day, value: -1, to: today), day == y {
            return "\(base) - Yesterday"
        }
        return base
    }

    private func monthLabel(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "MMMM yyyy"
        return f.string(from: date)
    }

    private func timeLabel(_ date: Date) -> String {
        let cal = Calendar.current
        var hour = cal.component(.hour, from: date)
        let min = cal.component(.minute, from: date)
        let period = hour >= 12 ? "pm" : "am"
        hour = hour % 12
        if hour == 0 { hour = 12 }
        return "\(hour):\(String(format: "%02d", min)) \(period)"
    }

    private func dateLabel(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "MMM d, yyyy"
        return f.string(from: date)
    }
}

private extension Array where Element == AlertFilter {
    func prepending(_ value: AlertFilter) -> [AlertFilter] {
        [value] + filter { $0 != value }
    }
}
