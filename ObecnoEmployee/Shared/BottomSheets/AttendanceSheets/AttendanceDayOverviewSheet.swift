import SwiftUI

/// Flutter `AttendanceDayOverviewSheet` — absent / leave day with CTAs.
struct AttendanceDayOverviewSheet: View {
    let day: Date
    var leaveType: String?
    var leaveNote: String?
    var onAddAttendance: (() -> Void)?
    var onApplyLeave: (() -> Void)?
    var onOpenLeaveDetail: (() -> Void)?

    @Environment(\.dismiss) private var dismiss

    private var hasLeave: Bool { leaveType?.isEmpty == false }

    var body: some View {
        VStack(spacing: 0) {
            AppSheetHeader(title: AttendanceFormatters.fullDate(day)) { dismiss() }
            Divider().overlay(ObecnoColors.border)

            ScrollView {
                VStack(spacing: 16) {
                    if hasLeave {
                        leaveSummary
                    } else {
                        emptyState
                    }
                }
                .padding(20)
            }
            .background(ObecnoColors.background2)

            actionBar
        }
        .background(ObecnoColors.white.ignoresSafeArea())
        .appSheetPresentation()
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "calendar.badge.plus")
                .font(.system(size: 52))
                .foregroundStyle(ObecnoColors.grey.opacity(0.55))
                .padding(.top, 12)
            AppText.h5("No attendance", weight: .semibold)
            AppText.p2("Add attendance or apply leave for this day.", color: ObecnoColors.subText)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
    }

    private var leaveSummary: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                AppText(text: leaveType ?? "Leave", size: 16, weight: .semibold, align: .leading)
                Spacer()
                Text("On Leave")
                    .font(ObecnoFont.poppins(11, weight: .medium))
                    .foregroundStyle(ObecnoColors.purple)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(ObecnoColors.purple.opacity(0.12)))
            }
            if let leaveNote, !leaveNote.isEmpty {
                AppText.p2(leaveNote, color: ObecnoColors.subText, align: .leading)
            }
            Button {
                dismiss()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                    onOpenLeaveDetail?()
                }
            } label: {
                Text("View leave details")
                    .font(ObecnoFont.poppins(13, weight: .medium))
                    .foregroundStyle(ObecnoColors.primary)
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .appSheetCard()
    }

    private var actionBar: some View {
        HStack(spacing: 12) {
            Button {
                dismiss()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                    onAddAttendance?()
                }
            } label: {
                Text("Add Attendance")
                    .font(ObecnoFont.poppins(14, weight: .medium))
                    .foregroundStyle(ObecnoColors.black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Capsule().stroke(ObecnoColors.border).background(Capsule().fill(ObecnoColors.white)))
            }
            .buttonStyle(.plain)

            Button {
                dismiss()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                    onApplyLeave?()
                }
            } label: {
                Text("Apply Leave")
                    .font(ObecnoFont.poppins(14, weight: .semibold))
                    .foregroundStyle(ObecnoColors.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Capsule().fill(ObecnoColors.black))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .background(ObecnoColors.white)
    }
}
