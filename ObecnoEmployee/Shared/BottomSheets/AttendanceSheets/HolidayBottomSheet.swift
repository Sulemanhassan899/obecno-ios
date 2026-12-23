import SwiftUI

/// Flutter `HolidayBottomSheet` — holiday / weekend day with Add Attendance CTA.
struct HolidayBottomSheet: View {
    let day: Date
    let title: String
    var onAddAttendance: (() -> Void)?

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            AppSheetHeader(title: AttendanceFormatters.fullDate(day)) { dismiss() }
            Divider().overlay(ObecnoColors.border)

            VStack(spacing: 16) {
                Image(systemName: "calendar")
                    .font(.system(size: 56))
                    .foregroundStyle(ObecnoColors.grey.opacity(0.55))
                    .padding(.top, 24)

                AppText.h5(title, weight: .semibold)
                AppText.p2(
                    AttendanceFormatters.weekdayShortDate.string(from: day),
                    color: ObecnoColors.subText
                )

                Button {
                    dismiss()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        onAddAttendance?()
                    }
                } label: {
                    Text("Add Attendance")
                        .font(ObecnoFont.poppins(14, weight: .semibold))
                        .foregroundStyle(ObecnoColors.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Capsule().fill(ObecnoColors.black))
                }
                .buttonStyle(.plain)
                .padding(.top, 12)
                .padding(.horizontal, 20)
                .padding(.bottom, 28)
            }
            .frame(maxWidth: .infinity)
        }
        .background(ObecnoColors.white.ignoresSafeArea())
        .appSheetPresentation(AppSheetDetents.medium)
    }
}
