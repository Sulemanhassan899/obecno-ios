import SwiftUI

/// Flutter `ClockAttendanceDetailsSheet` — 1:1 layout + timeline reminders.
struct ClockAttendanceDetailsSheet: View {
    let day: Date
    let events: [ClockEvent]
    let liveClock: Date
    let workingElapsed: TimeInterval
    var officeName: String?
    var onEditAttendance: (() -> Void)?

    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    /// Flutter `TimelineSortMode` — default `oldestFirst`.
    @State private var sortMode: TimelineSortMode = .oldestFirst
    @State private var reminderLogs: [ReminderLog] = []

    private var sortedEvents: [ClockEvent] {
        switch sortMode {
        case .newestFirst, .remindersFirst, .editedFirst:
            return events.sorted { $0.at > $1.at }
        case .oldestFirst:
            return events.sorted { $0.at < $1.at }
        }
    }

    private var timelineItems: [TimelineEntry] {
        buildTimeline(events: sortedEvents, logs: reminderLogs, mode: sortMode)
    }

    private var checkIn: ClockEvent? {
        events.filter { $0.action == AttendanceAction.checkIn }.sorted { $0.at < $1.at }.first
    }

    private var checkOut: ClockEvent? {
        let sorted = events.sorted { $0.at < $1.at }
        guard let last = sorted.last else { return nil }
        if last.action == AttendanceAction.checkOut { return last }
        if last.action == AttendanceAction.checkIn
            || last.action == AttendanceAction.breakStart
            || last.action == AttendanceAction.breakEnd {
            return nil
        }
        return sorted.last(where: { $0.action == AttendanceAction.checkOut })
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    summaryCard
                    Spacer().frame(height: 32)
                    timelineHeader
                    Spacer().frame(height: 14)
                    if timelineItems.isEmpty {
                        AppText.p2("No events recorded yet", color: ObecnoColors.grey)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 24)
                    } else {
                        ForEach(timelineItems) { item in
                            switch item {
                            case .punch(let event, let attached):
                                timelineTile(event, attachedReminders: attached)
                            case .reminders(let logs):
                                TimelineReminderRows(logs: logs)
                                    .padding(.bottom, 14)
                            }
                        }
                    }
                    // Flutter ListView ends with SizedBox(height: 80) so last tiles clear the footer.
                    Spacer().frame(height: 72)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 20)
            }
            .background(ObecnoColors.background2)
            editFooter
        }
        .background(ObecnoColors.white)
        .appSheetPresentation(AppSheetDetents.mediumLarge)
        .onAppear {
            reminderLogs = env.reminders.syncForDay(
                day: day,
                events: events,
                locationName: officeName
            )
            Task { _ = await env.reminders.requestPermission() }
        }
    }

    private var header: some View {
        HStack {
            AppText.h5(AttendanceFormatters.fullDate(day), weight: .semibold, align: .leading)
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(ObecnoColors.black)
                    .padding(6)
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, 20)
        .padding(.trailing, 16)
        .padding(.top, 18)
        .padding(.bottom, 12)
        .background(ObecnoColors.white)
    }

    private var summaryCard: some View {
        VStack(spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    AppText.p2("Check-In", color: ObecnoColors.primary, align: .leading)
                    AppText(
                        text: AttendanceFormatters.time(checkIn?.at),
                        size: 24,
                        weight: .bold,
                        color: ObecnoColors.primary,
                        align: .leading
                    )
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 0) {
                    Circle().fill(ObecnoColors.grey.opacity(0.3)).frame(width: 7, height: 7)
                    Rectangle().fill(ObecnoColors.grey.opacity(0.3)).frame(width: 13, height: 2)
                    AppText(
                        text: AttendanceFormatters.duration(workingElapsed),
                        size: 14,
                        weight: .semibold
                    )
                    .padding(.horizontal, 6)
                    .id(liveClock.timeIntervalSince1970)
                    Rectangle().fill(ObecnoColors.grey.opacity(0.3)).frame(width: 13, height: 2)
                    Circle().fill(ObecnoColors.grey.opacity(0.3)).frame(width: 7, height: 7)
                }
                .padding(.top, 28)

                VStack(alignment: .trailing, spacing: 6) {
                    AppText.p2("Check-Out", color: ObecnoColors.redBrand, align: .trailing)
                    AppText(
                        text: AttendanceFormatters.time(checkOut?.at),
                        size: 24,
                        weight: .bold,
                        color: ObecnoColors.redBrand,
                        align: .trailing
                    )
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }

            HStack {
                AttendanceLocationLabel(
                    text: resolvedLocation(for: checkIn),
                    isRight: false,
                    fontSize: 12
                )
                AttendanceLocationLabel(
                    text: resolvedLocation(for: checkOut),
                    isRight: true,
                    fontSize: 12
                )
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 18)
        .appSheetCard(radius: 20)
    }

    /// Flutter `ResolvedLocationText(onlyKnownLocations: true)` on the summary row.
    private func resolvedLocation(for event: ClockEvent?) -> String {
        guard event != nil else { return "--" }
        let known = ResolvedLocationDisplay.knownLocations(from: env.auth.user?.locations ?? [])
        return ResolvedLocationDisplay.onlyKnown(
            rawLocation: event?.location,
            knownLocations: known,
            selectedOfficeName: officeName ?? env.auth.selectedLocation?.name
        )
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
                        selectedOfficeName: officeName ?? env.auth.selectedLocation?.name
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

            Spacer().frame(height: 14)
        }
    }

    private var editFooter: some View {
        // Tight footer: button only — no tall white band / extra safe-area pad.
        HStack {
            Spacer()
            Button {
                dismiss()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                    onEditAttendance?()
                }
            } label: {
                HStack(spacing: 8) {
                    ObecnoImage(name: ObecnoAsset.pen, height: 16, width: 16)
                    Text("Edit Attendance")
                        .font(ObecnoFont.poppins(14))
                }
                .foregroundStyle(ObecnoColors.black)
                .frame(width: 200, height: 44)
                .background(
                    Capsule()
                        .fill(ObecnoColors.white)
                        .overlay(Capsule().stroke(ObecnoColors.border, lineWidth: 1))
                )
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 6)
        .background(ObecnoColors.white.ignoresSafeArea(edges: .bottom))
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

// MARK: - Flutter TimelineReminderRows

struct TimelineReminderRows: View {
    let logs: [ReminderLog]

    var body: some View {
        if logs.isEmpty {
            EmptyView()
        } else {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(logs) { log in
                    HStack(spacing: 8) {
                        ObecnoImage(name: ObecnoAsset.reminderClock, height: 16, width: 16)
                            .frame(width: 18, height: 18)
                        AppText(
                            text: "\(log.paddedTime) - \(log.timelineLabel)",
                            size: 14,
                            weight: .regular,
                            color: ObecnoColors.grey,
                            align: .leading
                        )
                        .lineLimit(2)
                    }
                }
            }
            .padding(.leading, 4)
            .padding(.vertical, 2)
        }
    }
}

// MARK: - Timeline mix (Flutter ReminderEngine.mixTimeline + TimelineSort.mixed)

enum TimelineEntry: Identifiable {
    case punch(ClockEvent, attached: [ReminderLog])
    case reminders([ReminderLog])

    var id: String {
        switch self {
        case .punch(let e, _): return "punch-\(e.id)"
        case .reminders(let logs): return "rem-\(logs.map(\.id).joined(separator: ","))"
        }
    }
}

func buildTimeline(
    events: [ClockEvent],
    logs: [ReminderLog],
    mode: TimelineSortMode
) -> [TimelineEntry] {
    guard !events.isEmpty || !logs.isEmpty else { return [] }

    var used = Set<String>()
    var items: [TimelineEntry] = []

    for event in events {
        let attached = logs.filter { log in
            guard !used.contains(log.id) else { return false }
            return isAttached(log: log, to: event, among: events)
        }
        for log in attached { used.insert(log.id) }
        items.append(.punch(event, attached: attached))
    }

    let standalone = logs.filter { !used.contains($0.id) }
    if !standalone.isEmpty {
        items.append(.reminders(standalone))
    }

    switch mode {
    case .oldestFirst:
        return items.sorted { a, b in entryTime(a) < entryTime(b) }
    case .newestFirst, .editedFirst:
        return items.sorted { a, b in entryTime(a) > entryTime(b) }
    case .remindersFirst:
        let reminders = items.filter {
            if case .reminders = $0 { return true }
            return false
        }
        let punches = items.filter {
            if case .punch = $0 { return true }
            return false
        }
        .sorted { entryTime($0) > entryTime($1) }
        return reminders + punches
    }
}

func entryTime(_ entry: TimelineEntry) -> Date {
    switch entry {
    case .punch(let e, _): return e.at
    case .reminders(let logs): return logs.map(\.firedAt).max() ?? .distantPast
    }
}

func isAttached(log: ReminderLog, to event: ClockEvent, among events: [ClockEvent]) -> Bool {
    let kind = reminderKind(for: event.action)
    let logKind = reminderKind(forLogType: log.type)
    guard kind == logKind else { return false }

    // Flutter: attach under primary punch of that kind (first check-in / last check-out).
    let same = events.filter { reminderKind(for: $0.action) == kind }.sorted { $0.at < $1.at }
    guard let primary = (kind == "checkOut" ? same.last : same.first) else { return false }
    return primary.id == event.id
}

func reminderKind(for action: String) -> String? {
    switch action {
    case AttendanceAction.checkIn: return "checkIn"
    case AttendanceAction.checkOut: return "checkOut"
    case AttendanceAction.breakStart: return "breakStart"
    case AttendanceAction.breakEnd: return "breakEnd"
    default: return nil
    }
}

func reminderKind(forLogType type: String) -> String? {
    switch type {
    case "enterLocation", "smartAttendance", "checkIn", "checkInMissed":
        return "checkIn"
    case "leaveLocation", "checkOut", "checkOutMissed", "veryLongAttendance":
        return "checkOut"
    case "breakTime":
        return "breakStart"
    case "breakTimeEnded", "longerBreak":
        return "breakEnd"
    default:
        return nil
    }
}

/// Build punch rows from calendar day strings when live clock events are unavailable.
enum AttendanceTimelineAssembler {
    static func events(from day: AttendanceDay, dayDate: Date) -> [ClockEvent] {
        var result: [ClockEvent] = []
        if let at = AttendanceFormatters.combine(day: dayDate, clock: day.checkIn) {
            result.append(
                ClockEvent(
                    id: "hist-in-\(day.date)",
                    action: AttendanceAction.checkIn,
                    at: at,
                    location: day.checkInLocation
                )
            )
        }
        if let at = AttendanceFormatters.combine(day: dayDate, clock: day.checkOut) {
            result.append(
                ClockEvent(
                    id: "hist-out-\(day.date)",
                    action: AttendanceAction.checkOut,
                    at: at,
                    location: day.checkOutLocation
                )
            )
        }
        return result.sorted { $0.at < $1.at }
    }
}
