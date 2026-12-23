import SwiftUI

/// Flutter `AddAttendanceBottomSheet` via `CommonBottomSheet` — employee edit UI.
/// Pen tap expands an **inline** wheel picker (no nested "Select time" sheet).
struct AddAttendanceSheet: View {
    let day: Date
    var initialCheckIn: Date?
    var initialCheckOut: Date?
    var initialBreakStart: Date?
    var initialBreakEnd: Date?
    var isCreating: Bool = false
    let onSave: (AddAttendanceDraft) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var workPairs: [TimePair] = []
    @State private var breakPairs: [TimePair] = []
    @State private var editing: EditTarget?

    private var title: String { isCreating ? "Request Attendance" : "Edit Attendance" }

    /// Flutter `kbackground` highlight on the active time chip.
    private let activeChip = Color(red: 227 / 255, green: 238 / 255, blue: 255 / 255)

    private var totalHoursLabel: String {
        var work: TimeInterval = 0
        for p in workPairs {
            work += max(0, p.end.timeIntervalSince(p.start))
        }
        var breaks: TimeInterval = 0
        for p in breakPairs {
            breaks += max(0, p.end.timeIntervalSince(p.start))
        }
        return AttendanceFormatters.duration(max(0, work - breaks))
    }

    var body: some View {
        // Flutter CommonBottomSheet: shrink-wrapped content + Save under Total hours
        // (no flexible ScrollView gap). Pen expands inline wheels in-place.
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        AppText.h5(title, weight: .semibold, align: .leading)
                        Spacer()
                        Button { dismiss() } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 18, weight: .medium))
                                .foregroundStyle(ObecnoColors.black)
                        }
                        .buttonStyle(.plain)
                    }

                    Spacer().frame(height: 20)

                    dateCard

                    Spacer().frame(height: 20)

                    sectionHeader(
                        icon: ObecnoAsset.navClockActive,
                        iconSize: 20,
                        title: "Check In",
                        folder: "Navigation"
                    )
                    Spacer().frame(height: 10)
                    workSection

                    Spacer().frame(height: 30)

                    sectionHeader(
                        icon: ObecnoAsset.mugHotYellow,
                        iconSize: 24,
                        title: "Break"
                    )
                    Spacer().frame(height: 10)
                    breakSection

                    if !workPairs.isEmpty {
                        Spacer().frame(height: 30)
                        HStack {
                            AppText.p2("Total hours", align: .leading)
                            Spacer()
                            AppText(
                                text: totalHoursLabel,
                                size: 14,
                                weight: .semibold,
                                align: .trailing
                            )
                        }
                    }

                    Spacer().frame(height: 20)

                    Button {
                        let first = workPairs.first
                        let br = breakPairs.first
                        onSave(
                            AddAttendanceDraft(
                                checkIn: first?.start ?? day,
                                checkOut: first?.end ?? day,
                                breakStart: br?.start,
                                breakEnd: br?.end
                            )
                        )
                        dismiss()
                    } label: {
                        Text("Save")
                            .font(ObecnoFont.poppins(16))
                            .foregroundStyle(ObecnoColors.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(Capsule().fill(ObecnoColors.black))
                    }
                    .buttonStyle(.plain)

                    Spacer().frame(height: 20)
                }
                .padding(.horizontal, 16)
                .padding(.top, 24)
            }
            .onChange(of: editing) { _, target in
                guard let target else { return }
                withAnimation(.easeInOut(duration: 0.35)) {
                    proxy.scrollTo(target.id, anchor: .center)
                }
            }
        }
        .background(ObecnoColors.white.ignoresSafeArea())
        .appSheetPresentation(AppSheetDetents.mediumLarge)
        .onAppear(perform: seed)
        .animation(.easeInOut(duration: 0.25), value: editing)
    }

    private var dateCard: some View {
        HStack {
            AppText.h5(AttendanceFormatters.fullDate(day), weight: .semibold, align: .leading)
            Spacer()
            ObecnoImage(name: ObecnoAsset.calendarDay, height: 16, width: 16)
        }
        .padding(16)
        .appSheetCard(radius: 16)
    }

    private func sectionHeader(
        icon: String,
        iconSize: CGFloat,
        title: String,
        folder: String = "Images"
    ) -> some View {
        HStack(spacing: 5) {
            ObecnoImage(name: icon, folder: folder, height: iconSize, width: iconSize)
                .padding(.leading, 4)
            AppText.h5(title, align: .leading)
        }
    }

    @ViewBuilder
    private var workSection: some View {
        if workPairs.isEmpty {
            emptyBoard("Add Check and out Time", showIcon: false) {
                workPairs.append(TimePair(start: defaultWorkStart, end: defaultWorkEnd))
            }
        } else {
            ForEach(Array(workPairs.enumerated()), id: \.element.id) { index, pair in
                pairCard(
                    startTitle: "Check-in",
                    endTitle: "Check-out",
                    startColor: Color.green,
                    endColor: Color.red,
                    pair: pair,
                    section: .work,
                    index: index
                )
                .padding(.bottom, index == workPairs.count - 1 ? 0 : 10)
            }
            Spacer().frame(height: 12)
            HStack {
                pill("Add more", icon: ObecnoAsset.clockGrey) {
                    let prev = workPairs.last?.end ?? defaultWorkStart
                    let end = Calendar.current.date(byAdding: .hour, value: 1, to: prev) ?? prev
                    workPairs.append(TimePair(start: prev, end: end))
                }
                if workPairs.count > 1 {
                    Button {
                        workPairs.removeLast()
                        editing = nil
                    } label: {
                        ObecnoImage(name: ObecnoAsset.trashBin, height: 28, width: 28)
                            .padding(4)
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }
        }
    }

    @ViewBuilder
    private var breakSection: some View {
        if breakPairs.isEmpty {
            emptyBoard("Add break Time", icon: ObecnoAsset.mugHot, showIcon: true) {
                breakPairs.append(TimePair(start: defaultBreakStart, end: defaultBreakEnd))
            }
        } else {
            ForEach(Array(breakPairs.enumerated()), id: \.element.id) { index, pair in
                pairCard(
                    startTitle: "Break start",
                    endTitle: "Break end",
                    startColor: ObecnoColors.yellow,
                    endColor: ObecnoColors.yellow,
                    pair: pair,
                    section: .breakTime,
                    index: index
                )
                .padding(.bottom, 8)
                HStack {
                    if index == breakPairs.count - 1 {
                        pill("Add break", icon: ObecnoAsset.mugHot) {
                            let prev = breakPairs.last?.end ?? defaultBreakStart
                            let start = Calendar.current.date(byAdding: .minute, value: 30, to: prev) ?? prev
                            let end = Calendar.current.date(byAdding: .minute, value: 25, to: start) ?? start
                            breakPairs.append(TimePair(start: start, end: end))
                        }
                    }
                    Spacer()
                    Button {
                        breakPairs.remove(at: index)
                        editing = nil
                    } label: {
                        ObecnoImage(name: ObecnoAsset.trashBin, height: 28, width: 28)
                            .padding(4)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func pairCard(
        startTitle: String,
        endTitle: String,
        startColor: Color,
        endColor: Color,
        pair: TimePair,
        section: PairSection,
        index: Int
    ) -> some View {
        let startTarget = EditTarget(section: section, index: index, isEnd: false)
        let endTarget = EditTarget(section: section, index: index, isEnd: true)
        return VStack(spacing: 0) {
            timelineItem(
                title: startTitle,
                value: pair.start,
                color: startColor,
                target: startTarget,
                isLast: false
            )
            timelineItem(
                title: endTitle,
                value: pair.end,
                color: endColor,
                target: endTarget,
                isLast: true
            )
        }
        .padding(16)
        .appSheetCard(radius: 16)
    }

    private func timelineItem(
        title: String,
        value: Date,
        color: Color,
        target: EditTarget,
        isLast: Bool
    ) -> some View {
        let isActive = editing == target
        let connector: CGFloat = isActive ? 200 : 40

        return VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.3)) {
                    editing = isActive ? nil : target
                }
            } label: {
                HStack(alignment: .center, spacing: 12) {
                    Circle()
                        .fill(ObecnoColors.divider)
                        .frame(width: 12, height: 12)

                    AppText.p2(title, color: ObecnoColors.subText, align: .leading)
                    Spacer()
                    Text(AttendanceFormatters.time(value))
                        .font(ObecnoFont.poppins(16, weight: .medium))
                        .foregroundStyle(color)
                        .padding(isActive ? 12 : 0)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(isActive ? activeChip : Color.clear)
                        )
                    ObecnoImage(name: ObecnoAsset.pen, height: 16, width: 16)
                }
                .padding(.vertical, 6)
            }
            .buttonStyle(.plain)
            .id(target.id)

            HStack(alignment: .top, spacing: 12) {
                Group {
                    if !isLast {
                        Rectangle()
                            .fill(ObecnoColors.divider)
                            .frame(width: 2, height: connector)
                            .frame(width: 12)
                    } else {
                        Color.clear.frame(width: 12, height: isActive ? connector : 0)
                    }
                }

                if isActive {
                    inlineTimePicker(for: target)
                        .frame(height: 200)
                        .frame(maxWidth: .infinity)
                } else if !isLast {
                    Spacer().frame(height: 0)
                }
            }
            .animation(.easeInOut(duration: 0.3), value: isActive)
        }
    }

    /// Flutter `inlinePicker` — hour / minute / AM·PM wheels under the row.
    private func inlineTimePicker(for target: EditTarget) -> some View {
        let binding = dateBinding(for: target)
        return DatePicker(
            "",
            selection: binding,
            displayedComponents: .hourAndMinute
        )
        .labelsHidden()
        .datePickerStyle(.wheel)
        .frame(maxWidth: .infinity)
        .clipped()
    }

    private func dateBinding(for target: EditTarget) -> Binding<Date> {
        Binding(
            get: {
                switch target.section {
                case .work:
                    guard workPairs.indices.contains(target.index) else { return day }
                    return target.isEnd ? workPairs[target.index].end : workPairs[target.index].start
                case .breakTime:
                    guard breakPairs.indices.contains(target.index) else { return day }
                    return target.isEnd ? breakPairs[target.index].end : breakPairs[target.index].start
                }
            },
            set: { newValue in
                switch target.section {
                case .work:
                    guard workPairs.indices.contains(target.index) else { return }
                    if target.isEnd { workPairs[target.index].end = newValue }
                    else { workPairs[target.index].start = newValue }
                case .breakTime:
                    guard breakPairs.indices.contains(target.index) else { return }
                    if target.isEnd { breakPairs[target.index].end = newValue }
                    else { breakPairs[target.index].start = newValue }
                }
            }
        )
    }

    private func emptyBoard(
        _ label: String,
        icon: String? = nil,
        showIcon: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        VStack {
            pill(label, icon: showIcon ? icon : nil, action: action)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .padding(.horizontal, 16)
        .appSheetCard(radius: 16)
    }

    private func pill(_ label: String, icon: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon {
                    ObecnoImage(name: icon, height: 16, width: 16)
                }
                AppText(text: label, size: 14, weight: .medium, color: ObecnoColors.subText)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(
                Capsule()
                    .fill(ObecnoColors.white)
                    .overlay(Capsule().stroke(ObecnoColors.border, lineWidth: 1))
            )
        }
        .buttonStyle(.plain)
    }

    private var defaultWorkStart: Date {
        Calendar.current.date(bySettingHour: 8, minute: 0, second: 0, of: day) ?? day
    }

    private var defaultWorkEnd: Date {
        Calendar.current.date(bySettingHour: 17, minute: 0, second: 0, of: day) ?? day
    }

    private var defaultBreakStart: Date {
        Calendar.current.date(bySettingHour: 10, minute: 0, second: 0, of: day) ?? day
    }

    private var defaultBreakEnd: Date {
        Calendar.current.date(bySettingHour: 10, minute: 30, second: 0, of: day) ?? day
    }

    private func seed() {
        let start = initialCheckIn ?? defaultWorkStart
        let end = initialCheckOut ?? defaultWorkEnd
        workPairs = [TimePair(start: start, end: end)]
        if let bs = initialBreakStart, let be = initialBreakEnd {
            breakPairs = [TimePair(start: bs, end: be)]
        } else {
            breakPairs = []
        }
    }
}

struct AddAttendanceDraft: Equatable {
    var checkIn: Date
    var checkOut: Date
    var breakStart: Date?
    var breakEnd: Date?
}

private struct TimePair: Identifiable, Equatable {
    let id = UUID()
    var start: Date
    var end: Date
}

private enum PairSection: Hashable {
    case work
    case breakTime
}

private struct EditTarget: Identifiable, Hashable {
    var id: String { "\(section)-\(index)-\(isEnd)" }
    var section: PairSection
    var index: Int
    var isEnd: Bool
}
