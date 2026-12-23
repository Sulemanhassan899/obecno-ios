import SwiftUI

/// Flutter `AttendanceDetailsSheet` — summary + timeline reminders; edit via footer CTA.
struct AttendanceDetailsSheet: View {
    let day: AttendanceDay
    var onEditAttendance: (() -> Void)?
    var onOpenLeave: (() -> Void)?

    @Environment(\.dismiss) private var dismiss
    @Environment(AppEnvironment.self) private var env
    @State private var sortMode: TimelineSortMode = .oldestFirst
    @State private var reminderLogs: [ReminderLog] = []
    @State private var timelineEvents: [ClockEvent] = []

    private var parsedDay: Date {
        AttendanceFormatters.parseISODate(day.date) ?? Date()
    }

    private var isToday: Bool {
        Calendar.current.isDateInToday(parsedDay)
    }

    private var sortedEvents: [ClockEvent] {
        switch sortMode {
        case .newestFirst, .remindersFirst, .editedFirst:
            return timelineEvents.sorted { $0.at > $1.at }
        case .oldestFirst:
            return timelineEvents.sorted { $0.at < $1.at }
        }
    }

    private var timelineItems: [TimelineEntry] {
        buildTimeline(events: sortedEvents, logs: reminderLogs, mode: sortMode)
    }

    var body: some View {
        VStack(spacing: 0) {
            AppSheetHeader(title: AttendanceFormatters.fullDate(parsedDay)) { dismiss() }

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    summaryCard
                    if let leave = day.leaveType, !leave.isEmpty {
                        leaveCard(leave)
                    }

                    timelineHeader
                    if timelineItems.isEmpty {
                        AppText.p2("No events recorded yet", color: ObecnoColors.grey)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                    } else {
                        ForEach(timelineItems) { item in
                            switch item {
                            case .punch(let event, let attached):
                                timelineTile(event, attachedReminders: attached)
                            case .reminders(let logs):
                                TimelineReminderRows(logs: logs)
                                    .padding(.bottom, 8)
                            }
                        }
                    }
                }
                .padding(20)
                .padding(.bottom, 88)
            }
            .background(ObecnoColors.background2)

            HStack {
                Spacer()
                Button {
                    dismiss()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        onEditAttendance?()
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "pencil")
                        Text("Edit Attendance")
                            .font(ObecnoFont.poppins(14, weight: .medium))
                    }
                    .foregroundStyle(ObecnoColors.black)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .background(Capsule().stroke(ObecnoColors.border).background(Capsule().fill(ObecnoColors.white)))
                }
                .buttonStyle(.plain)
            }
            .padding(16)
            .background(ObecnoColors.white)
        }
        .background(ObecnoColors.white.ignoresSafeArea())
        .appSheetPresentation()
        .onAppear { reloadTimeline() }
        .onChange(of: env.clock.todayEvents.count) { _, _ in
            if isToday { reloadTimeline() }
        }
    }

    private func reloadTimeline() {
        if isToday, !env.clock.todayEvents.isEmpty {
            timelineEvents = env.clock.todayEvents
        } else {
            timelineEvents = AttendanceTimelineAssembler.events(from: day, dayDate: parsedDay)
        }
        reminderLogs = env.reminders.syncForDay(
            day: parsedDay,
            events: timelineEvents,
            locationName: env.auth.selectedLocation?.name
        )
    }

    private var summaryCard: some View {
        let known = ResolvedLocationDisplay.knownLocations(from: env.auth.user?.locations ?? [])
        let selected = env.auth.selectedLocation?.name
        let inLoc = day.checkIn == nil
            ? "--"
            : ResolvedLocationDisplay.onlyKnown(
                rawLocation: day.checkInLocation,
                knownLocations: known,
                selectedOfficeName: selected
            )
        let outLoc = day.checkOut == nil
            ? "--"
            : ResolvedLocationDisplay.onlyKnown(
                rawLocation: day.checkOutLocation,
                knownLocations: known,
                selectedOfficeName: selected
            )

        return VStack(spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 6) {
                    AppText.p2("Check-In", color: ObecnoColors.primary, align: .leading)
                    AppText(
                        text: AttendanceFormatters.displayClock(day.checkIn) ?? "--",
                        size: 22,
                        weight: .bold,
                        color: ObecnoColors.primary,
                        align: .leading
                    )
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if let minutes = day.workedMinutes {
                    AppText(text: String(format: "%dh %02dm", minutes / 60, minutes % 60), size: 14, weight: .semibold)
                }

                VStack(alignment: .trailing, spacing: 6) {
                    AppText.p2("Check-Out", color: ObecnoColors.red, align: .trailing)
                    AppText(
                        text: AttendanceFormatters.displayClock(day.checkOut) ?? "--",
                        size: 22,
                        weight: .bold,
                        color: ObecnoColors.red,
                        align: .trailing
                    )
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }

            // Flutter `AttendanceDetailsSheet` location row — pin stays leading on both sides.
            HStack(spacing: 8) {
                AttendanceLocationLabel(
                    text: inLoc,
                    isRight: false,
                    fontSize: 12,
                    pinFollowsSide: false
                )
                AttendanceLocationLabel(
                    text: outLoc,
                    isRight: true,
                    fontSize: 12,
                    pinFollowsSide: false
                )
            }
        }
        .padding(16)
        .appSheetCard()
    }

    private var timelineHeader: some View {
        HStack(spacing: 8) {
            ObecnoImage(name: ObecnoAsset.clipboardClock, height: 24, width: 24)
            AppText.h5("Timeline", weight: .semibold, align: .leading)
            Spacer()
            TimelineSortButton(value: $sortMode)
        }
    }

    private func timelineTile(_ event: ClockEvent, attachedReminders: [ReminderLog]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                AppText(text: AttendanceFormatters.time(event.at), size: 16, weight: .bold, align: .leading)
                Spacer().frame(height: 6)
                AppText(
                    text: label(for: event.action),
                    size: 18,
                    weight: .bold,
                    color: color(for: event.action),
                    align: .leading
                )
                Spacer().frame(height: 8)
                AttendanceLocationLabel(
                    text: ResolvedLocationDisplay.onlyKnown(
                        rawLocation: event.location,
                        knownLocations: ResolvedLocationDisplay.knownLocations(
                            from: env.auth.user?.locations ?? []
                        ),
                        selectedOfficeName: env.auth.selectedLocation?.name
                    ),
                    isRight: false
                )
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .appSheetCard(radius: 18)

            if !attachedReminders.isEmpty {
                Spacer().frame(height: 10)
                TimelineReminderRows(logs: attachedReminders)
            }

            Spacer().frame(height: 8)
        }
    }

    private func leaveCard(_ leave: String) -> some View {
        Button {
            dismiss()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                onOpenLeave?()
            }
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    AppText(text: leave, size: 16, weight: .semibold, align: .leading)
                    AppText.caption("Tap to view leave", color: ObecnoColors.subText, align: .leading)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundStyle(ObecnoColors.grey)
            }
            .padding(16)
            .appSheetCard(radius: 16)
        }
        .buttonStyle(.plain)
    }

    private func label(for action: String) -> String {
        switch action {
        case AttendanceAction.checkIn: return "Check-In"
        case AttendanceAction.checkOut: return "Check-Out"
        case AttendanceAction.breakStart: return "Break Start"
        case AttendanceAction.breakEnd: return "Break End"
        default: return action
        }
    }

    private func color(for action: String) -> Color {
        switch action {
        case AttendanceAction.checkIn: return ObecnoColors.primary
        case AttendanceAction.checkOut: return ObecnoColors.redBrand
        case AttendanceAction.breakStart, AttendanceAction.breakEnd: return ObecnoColors.yellow
        default: return ObecnoColors.grey
        }
    }
}
