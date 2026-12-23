import SwiftUI

/// Flutter `LeaveHistoryDatePickerSheet` — range calendar with Reset / Done.
struct LeaveHistoryDatePickerSheet: View {
    var initialStart: Date?
    var initialEnd: Date?
    var minDate: Date?
    let onSelect: (Date?, Date?) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var rangeStart: Date?
    @State private var rangeEnd: Date?
    @State private var visibleMonth: Date
    @State private var showMonthYearPicker = false

    private let months = [
        "January", "February", "March", "April", "May", "June",
        "July", "August", "September", "October", "November", "December",
    ]
    private let weekdays = ["S", "M", "T", "W", "T", "F", "S"]
    private let weekRows = 6
    private let weekRowExtent: CGFloat = 48

    private var nowDay: Date {
        Calendar.current.startOfDay(for: Date())
    }

    private var minDay: Date {
        if let minDate {
            return Calendar.current.startOfDay(for: minDate)
        }
        return Calendar.current.date(byAdding: .year, value: -5, to: nowDay)
            .map { Calendar.current.date(from: Calendar.current.dateComponents([.year, .month, .day], from: $0)) ?? $0 }
            ?? nowDay
    }

    private var minMonth: Date {
        let c = Calendar.current.dateComponents([.year, .month], from: minDay)
        return Calendar.current.date(from: c) ?? minDay
    }

    private var maxMonth: Date {
        let c = Calendar.current.dateComponents([.year, .month], from: nowDay)
        return Calendar.current.date(from: c) ?? nowDay
    }

    private var canGoPrev: Bool {
        guard let prev = Calendar.current.date(byAdding: .month, value: -1, to: visibleMonth) else { return false }
        return prev >= minMonth
    }

    private var canGoNext: Bool {
        guard let next = Calendar.current.date(byAdding: .month, value: 1, to: visibleMonth) else { return false }
        return next <= maxMonth
    }

    private var monthTitle: String {
        let comps = Calendar.current.dateComponents([.year, .month], from: visibleMonth)
        let monthIdx = max(0, (comps.month ?? 1) - 1)
        return "\(months[monthIdx]) \(comps.year ?? 0)"
    }

    init(
        initialStart: Date? = nil,
        initialEnd: Date? = nil,
        minDate: Date? = nil,
        onSelect: @escaping (Date?, Date?) -> Void
    ) {
        self.initialStart = initialStart
        self.initialEnd = initialEnd
        self.minDate = minDate
        self.onSelect = onSelect

        let cal = Calendar.current
        var start = initialStart.map { cal.startOfDay(for: $0) }
        var end = initialEnd.map { cal.startOfDay(for: $0) }
        if let s = start, let e = end, cal.isDate(s, inSameDayAs: e) {
            end = nil
        }
        _rangeStart = State(initialValue: start)
        _rangeEnd = State(initialValue: end)
        let seed = start ?? Date()
        let month = cal.date(from: cal.dateComponents([.year, .month], from: seed)) ?? seed
        _visibleMonth = State(initialValue: month)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                AppText.h5("Select Date", weight: .semibold, align: .leading)
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(ObecnoColors.black)
                        .padding(4)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 20)

            monthHeader
                .padding(.horizontal, 16)

            weekdayRow
                .padding(.horizontal, 16)
                .padding(.top, 16)

            dayGrid(for: visibleMonth)
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .frame(height: CGFloat(weekRows) * weekRowExtent)

            HStack(spacing: 10) {
                Button("Reset") {
                    rangeStart = nil
                    rangeEnd = nil
                }
                .font(ObecnoFont.poppins(14, weight: .medium))
                .foregroundStyle(ObecnoColors.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(
                    Capsule()
                        .stroke(ObecnoColors.border)
                        .background(Capsule().fill(ObecnoColors.white))
                )

                Button("Done") {
                    guard let start = rangeStart else {
                        onSelect(nil, nil)
                        dismiss()
                        return
                    }
                    onSelect(start, rangeEnd ?? start)
                    dismiss()
                }
                .font(ObecnoFont.poppins(14, weight: .semibold))
                .foregroundStyle(ObecnoColors.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(Capsule().fill(ObecnoColors.black))
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 16)
        }
        .background(ObecnoColors.white.ignoresSafeArea())
        .appSheetPresentation(AppSheetDetents.datePicker)
        .onAppear { clampVisible() }
        .sheet(isPresented: $showMonthYearPicker) {
            MonthYearPickerSheet(
                initial: visibleMonth,
                minDate: minDay,
                onSelected: { date in
                    let cal = Calendar.current
                    if let m = cal.date(from: cal.dateComponents([.year, .month], from: date)) {
                        visibleMonth = m
                        clampVisible()
                    }
                    showMonthYearPicker = false
                }
            )
        }
    }

    private var monthHeader: some View {
        HStack {
            Button {
                guard canGoPrev else { return }
                if let prev = Calendar.current.date(byAdding: .month, value: -1, to: visibleMonth) {
                    visibleMonth = prev
                }
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(canGoPrev ? ObecnoColors.black : ObecnoColors.grey50)
                    .frame(width: 40, height: 40)
            }
            .buttonStyle(.plain)
            .disabled(!canGoPrev)

            Spacer()

            Button { showMonthYearPicker = true } label: {
                AppText.h5(monthTitle, weight: .semibold)
            }
            .buttonStyle(.plain)

            Spacer()

            Button {
                guard canGoNext else { return }
                if let next = Calendar.current.date(byAdding: .month, value: 1, to: visibleMonth) {
                    visibleMonth = next
                }
            } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(canGoNext ? ObecnoColors.black : ObecnoColors.grey50)
                    .frame(width: 40, height: 40)
            }
            .buttonStyle(.plain)
            .disabled(!canGoNext)
        }
    }

    private var weekdayRow: some View {
        HStack(spacing: 0) {
            ForEach(Array(weekdays.enumerated()), id: \.offset) { _, label in
                AppText.caption(label, color: ObecnoColors.subText)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private func dayGrid(for month: Date) -> some View {
        let cells = dayCells(for: month)
        return VStack(spacing: 0) {
            ForEach(0..<weekRows, id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { col in
                        let idx = row * 7 + col
                        dayCell(cells[idx])
                            .frame(maxWidth: .infinity)
                            .frame(height: 40)
                            .padding(.vertical, 4)
                    }
                }
            }
        }
    }

    private enum DayCell: Equatable {
        case empty
        case day(Date)
    }

    private func dayCells(for month: Date) -> [DayCell] {
        let cal = Calendar.current
        guard let range = cal.range(of: .day, in: .month, for: month),
              let first = cal.date(from: cal.dateComponents([.year, .month], from: month))
        else { return Array(repeating: .empty, count: weekRows * 7) }

        // Flutter: weekday % 7 with Monday=1…Sunday=7 → Sunday-first blanks.
        let weekday = cal.component(.weekday, from: first) // 1=Sun … 7=Sat
        let leading = weekday - 1
        var cells: [DayCell] = Array(repeating: .empty, count: leading)
        for day in range {
            if let date = cal.date(byAdding: .day, value: day - 1, to: first) {
                cells.append(.day(cal.startOfDay(for: date)))
            }
        }
        while cells.count < weekRows * 7 { cells.append(.empty) }
        return cells
    }

    @ViewBuilder
    private func dayCell(_ cell: DayCell) -> some View {
        switch cell {
        case .empty:
            Color.clear
        case .day(let day):
            let enabled = isEnabled(day)
            let endpoint = isEndpoint(day)
            let inRange = isInRange(day)
            let today = Calendar.current.isDate(day, inSameDayAs: nowDay)
            let isStart = rangeStart.map { Calendar.current.isDate(day, inSameDayAs: $0) } ?? false
            let isEnd = rangeEnd.map { Calendar.current.isDate(day, inSameDayAs: $0) } ?? false
            let showBand = inRange && rangeStart != nil && rangeEnd != nil

            Button {
                guard enabled else { return }
                select(day)
            } label: {
                ZStack {
                    if showBand {
                        HStack(spacing: 0) {
                            Color.clear.frame(width: isStart ? 20 : 0)
                            ObecnoColors.primarySoft
                                .frame(maxWidth: .infinity)
                                .frame(height: 40)
                            Color.clear.frame(width: isEnd ? 20 : 0)
                        }
                    }
                    Text("\(Calendar.current.component(.day, from: day))")
                        .font(ObecnoFont.poppins(14, weight: endpoint ? .semibold : .regular))
                        .foregroundStyle(
                            !enabled ? ObecnoColors.grey50
                                : endpoint ? ObecnoColors.white
                                : ObecnoColors.black
                        )
                        .frame(width: 40, height: 40)
                        .background(
                            Circle()
                                .fill(endpoint ? ObecnoColors.primary : Color.clear)
                                .overlay(
                                    Circle()
                                        .stroke(
                                            (!endpoint && !inRange && today && enabled)
                                                ? ObecnoColors.primary : Color.clear,
                                            lineWidth: 1.5
                                        )
                                )
                        )
                }
                .frame(maxWidth: .infinity)
                .frame(height: 40)
            }
            .buttonStyle(.plain)
            .disabled(!enabled)
        }
    }

    private func isEnabled(_ day: Date) -> Bool {
        day >= minDay && day <= nowDay
    }

    private func isEndpoint(_ day: Date) -> Bool {
        if let rangeStart, Calendar.current.isDate(day, inSameDayAs: rangeStart) { return true }
        if let rangeEnd, Calendar.current.isDate(day, inSameDayAs: rangeEnd) { return true }
        return false
    }

    private func isInRange(_ day: Date) -> Bool {
        guard let rangeStart, let rangeEnd else { return false }
        return day >= rangeStart && day <= rangeEnd
    }

    private func select(_ day: Date) {
        if rangeStart == nil || (rangeStart != nil && rangeEnd != nil) {
            rangeStart = day
            rangeEnd = nil
            return
        }
        guard let start = rangeStart else { return }
        if day < start {
            rangeEnd = start
            rangeStart = day
        } else if Calendar.current.isDate(day, inSameDayAs: start) {
            rangeEnd = nil
        } else {
            rangeEnd = day
        }
    }

    private func clampVisible() {
        if visibleMonth < minMonth { visibleMonth = minMonth }
        if visibleMonth > maxMonth { visibleMonth = maxMonth }
    }
}
