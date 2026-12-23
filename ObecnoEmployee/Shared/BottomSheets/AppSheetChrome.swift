import SwiftUI

/// Apple-standard sheet detents (HIG). Prefer system medium/large over custom heights.
enum AppSheetDetents {
    static let mediumLarge: Set<PresentationDetent> = [.medium, .large]
    static let large: Set<PresentationDetent> = [.large]
    static let medium: Set<PresentationDetent> = [.medium]
    /// Apply Leave / Leave Detail — resizable system sheet.
    static let applyLeave: Set<PresentationDetent> = mediumLarge
    static let leaveDetail: Set<PresentationDetent> = mediumLarge
    static let compactPicker: Set<PresentationDetent> = medium
    static let leaveTypePicker: Set<PresentationDetent> = mediumLarge
    static let datePicker: Set<PresentationDetent> = mediumLarge
    static let statusFilter: Set<PresentationDetent> = medium
}

struct AppSheetHeader: View {
    let title: String
    var onClose: () -> Void

    var body: some View {
        HStack(alignment: .center) {
            AppText.h5(title, weight: .semibold, align: .leading)
            Spacer(minLength: 12)
            Button(action: onClose) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 28))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(ObecnoColors.grey)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }
}

struct AppSheetCardBackground: ViewModifier {
    var radius: CGFloat = 20
    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(ObecnoColors.white)
                    .overlay(
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .stroke(ObecnoColors.border, lineWidth: 1)
                    )
            )
    }
}

extension View {
    func appSheetCard(radius: CGFloat = 20) -> some View {
        modifier(AppSheetCardBackground(radius: radius))
    }

    /// Apple default sheet chrome — system detents, grabber, scroll interaction.
    func appSheetPresentation(_ detents: Set<PresentationDetent> = AppSheetDetents.mediumLarge) -> some View {
        self
            .presentationDetents(detents)
            .presentationDragIndicator(.visible)
            .presentationContentInteraction(.scrolls)
            .interactiveDismissDisabled(false)
    }
}

/// Flutter `TimelineSortMode` + `TimelineSortButton`.
enum TimelineSortMode: String, CaseIterable, Identifiable {
    case newestFirst
    case oldestFirst
    case editedFirst
    case remindersFirst

    var id: String { rawValue }

    var label: String {
        switch self {
        case .newestFirst: return "Newest first"
        case .oldestFirst: return "Oldest first"
        case .editedFirst: return "Edited first"
        case .remindersFirst: return "Reminders first"
        }
    }
}

/// Flutter `TimelineSortButton` — "Sort by" + keyboard-arrow, popup menu.
struct TimelineSortButton: View {
    @Binding var value: TimelineSortMode

    var body: some View {
        Menu {
            ForEach(TimelineSortMode.allCases) { mode in
                Button {
                    value = mode
                } label: {
                    HStack {
                        Text(mode.label)
                        Spacer(minLength: 8)
                        if value == mode {
                            Image(systemName: "checkmark")
                                .foregroundStyle(ObecnoColors.primary)
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 2) {
                AppText(
                    text: "Sort by",
                    size: 14,
                    weight: .medium,
                    color: ObecnoColors.grey,
                    align: .trailing
                )
                Image(systemName: "chevron.down")
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(ObecnoColors.grey)
            }
        }
        .buttonStyle(.plain)
    }
}

/// Flutter `AttendanceDisplayTimes` — first check-in; hide checkout while day open.
enum AttendanceDisplayTimes {
    static func displayCheckIn(firstCheckIn: Date?) -> Date? { firstCheckIn }

    static func displayCheckOut(dayStillOpen: Bool, lastCheckOut: Date?) -> Date? {
        if dayStillOpen { return nil }
        return lastCheckOut
    }
}

enum AttendanceFormatters {
    /// Flutter `AttendanceFormat.fullDate` → `"11 Dec 2026"`.
    static func fullDate(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "d MMM yyyy"
        return f.string(from: date)
    }

    static let weekdayShortDate: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "EEE, d MMM yyyy"
        return f
    }()

    /// Flutter `AttendanceFormat.time` → `"8:05 AM"` (no leading zero on hour).
    static func time(_ date: Date?) -> String {
        guard let date else { return "--" }
        return time12.string(from: date)
    }

    /// Clock face / cards — no leading zero on hour (`8:05 AM`).
    static let time12: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "h:mm a"
        return f
    }()

    /// Flutter attendance list pads hour (`09:00 AM`).
    static let time12Padded: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "hh:mm a"
        return f
    }()

    static func duration(_ interval: TimeInterval) -> String {
        let total = max(0, Int(interval))
        let h = total / 3600
        let m = (total % 3600) / 60
        return String(format: "%dh %02dm", h, m)
    }

    static func parseISODate(_ iso: String) -> Date? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.date(from: iso)
    }

    /// Normalize API `HH:mm[:ss]` or already-12h strings for tiles/sheets.
    static func displayClock(_ raw: String?) -> String? {
        guard let raw, !raw.isEmpty, raw != "--", !raw.contains("--") else { return raw }
        if raw.uppercased().contains("AM") || raw.uppercased().contains("PM") {
            return raw
        }
        let day = Date(timeIntervalSince1970: 0)
        guard let combined = combine(day: day, clock: raw) else { return raw }
        return time12Padded.string(from: combined)
    }

    /// Parse `"09:30 AM"` / `"9:30"` onto a calendar day (Flutter clock parse).
    static func combine(day: Date, clock: String?) -> Date? {
        guard var text = clock?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty,
              text != "--",
              !text.contains("--") else { return nil }
        let upper = text.uppercased()
        let isPM = upper.contains("PM")
        let isAM = upper.contains("AM")
        text = text
            .replacingOccurrences(of: "AM", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: "PM", with: "", options: .caseInsensitive)
            .trimmingCharacters(in: .whitespaces)
        let chunks = text.split(separator: ":")
        guard chunks.count >= 2,
              var hour = Int(chunks[0]),
              let minute = Int(chunks[1].prefix(2)) else { return nil }
        if isPM, hour < 12 { hour += 12 }
        if isAM, hour == 12 { hour = 0 }
        let cal = Calendar.current
        var comps = cal.dateComponents([.year, .month, .day], from: day)
        comps.hour = hour
        comps.minute = minute
        comps.second = 0
        return cal.date(from: comps)
    }
}
