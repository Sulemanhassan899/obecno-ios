import SwiftUI

/// Flutter `LeaveDetailSheet` — Leaves recent cards, Leave History, Alerts leave card.
struct LeaveDetailSheet: View {
    let request: LeaveRequest
    var headerDate: Date?
    var fallbackNote: String?
    var onEdit: (() -> Void)?
    var onDeleted: (() -> Void)?

    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var deleteError: String?
    @State private var showDeleteConfirm = false

    private var liveRequest: LeaveRequest {
        env.leaves.requestById(request.id) ?? request
    }

    private var titleDate: Date {
        headerDate
            ?? AttendanceFormatters.parseISODate(liveRequest.startDate)
            ?? Date()
    }

    var body: some View {
        VStack(spacing: 0) {
            AppSheetHeader(title: LeaveFormat.headerFull(titleDate)) { dismiss() }
            Divider().overlay(ObecnoColors.border)

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    summaryCard
                    detailsCard
                    AppText.h5("Timeline", weight: .semibold, align: .leading)
                        .padding(.top, 8)
                    timelineSection
                    if let deleteError {
                        AppText.caption(deleteError, color: ObecnoColors.danger, align: .leading)
                    }
                }
                .padding(20)
            }
            .background(ObecnoColors.background)

            if liveRequest.isPending {
                Divider().overlay(ObecnoColors.border)
                HStack(spacing: 12) {
                    Button {
                        showDeleteConfirm = true
                    } label: {
                        Text("Delete")
                            .font(ObecnoFont.poppins(14, weight: .semibold))
                            .foregroundStyle(ObecnoColors.white)
                            .frame(width: 130)
                            .padding(.vertical, 12)
                            .background(Capsule().fill(ObecnoColors.danger))
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    Button {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                            onEdit?()
                        }
                    } label: {
                        HStack(spacing: 6) {
                            ObecnoImage(name: ObecnoAsset.pen, height: 14, width: 14)
                            Text("Edit")
                                .font(ObecnoFont.poppins(14, weight: .semibold))
                        }
                        .foregroundStyle(ObecnoColors.black)
                        .frame(width: 130)
                        .padding(.vertical, 12)
                        .background(
                            Capsule()
                                .stroke(ObecnoColors.border)
                                .background(Capsule().fill(ObecnoColors.white))
                        )
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
                .background(ObecnoColors.white)
            } else {
                Color.clear.frame(height: 12)
            }
        }
        .background(ObecnoColors.white.ignoresSafeArea())
        .appSheetPresentation(AppSheetDetents.leaveDetail)
        .task {
            if let userId = env.auth.user?.id {
                if !liveRequest.isLocal {
                    await env.leaves.load(userId: userId)
                } else {
                    await env.leaves.ensureLoaded(userId: userId)
                }
                env.leaves.watchPendingStatuses(userId: userId)
            }
        }
        .onDisappear { env.leaves.unwatchPendingStatuses() }
        .confirmationDialog(
            "Delete this leave request?",
            isPresented: $showDeleteConfirm,
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                Task { await deleteLeave() }
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    AppText.p2("Leave", color: ObecnoColors.grey, align: .leading)
                    AppText(text: liveRequest.typeName, size: 22, weight: .bold, color: ObecnoColors.purple, align: .leading)
                }
                Spacer()
                LeaveStatusChip(status: liveRequest.status)
            }
            AppText.p2(
                LeaveFormat.rangeWithDays(
                    start: liveRequest.startDate,
                    end: liveRequest.endDate,
                    days: liveRequest.dayCount
                ),
                color: ObecnoColors.grey,
                align: .leading
            )
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .appSheetCard(radius: 18)
    }

    private var detailsCard: some View {
        let noteText: String = {
            if let r = liveRequest.reason?.trimmingCharacters(in: .whitespacesAndNewlines), !r.isEmpty {
                return r
            }
            if let f = fallbackNote?.trimmingCharacters(in: .whitespacesAndNewlines), !f.isEmpty {
                return f
            }
            return "--"
        }()

        return VStack(spacing: 0) {
            detailRow(label: "Days", value: LeaveFormat.daysLabel(liveRequest.dayCount))
            Divider().overlay(ObecnoColors.border)
            detailRow(
                label: "Dates",
                value: {
                    if let s = AttendanceFormatters.parseISODate(liveRequest.startDate),
                       let e = AttendanceFormatters.parseISODate(liveRequest.endDate) {
                        return LeaveFormat.range(start: s, end: e)
                    }
                    return "\(liveRequest.startDate) → \(liveRequest.endDate)"
                }()
            )
            Divider().overlay(ObecnoColors.border)
            detailRow(label: "Type", value: liveRequest.typeName)
            if let doc = liveRequest.documentName?.trimmingCharacters(in: .whitespacesAndNewlines), !doc.isEmpty {
                Divider().overlay(ObecnoColors.border)
                HStack(alignment: .top) {
                    AppText.p2("Document", color: ObecnoColors.grey, align: .leading)
                        .frame(width: 88, alignment: .leading)
                    Rectangle().fill(ObecnoColors.border).frame(width: 1, height: 18)
                        .padding(.trailing, 12)
                    AppText.p2(doc, color: ObecnoColors.grey, align: .leading)
                    Spacer()
                    Text("View")
                        .font(ObecnoFont.poppins(14))
                        .foregroundStyle(ObecnoColors.black)
                }
                .padding(.vertical, 12)
            }
            Divider().overlay(ObecnoColors.border)
            VStack(alignment: .leading, spacing: 6) {
                AppText.p2("Note", color: ObecnoColors.grey, align: .leading)
                AppText.p2(noteText, color: ObecnoColors.grey, align: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 12)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .appSheetCard(radius: 18)
    }

    private func detailRow(label: String, value: String) -> some View {
        HStack(alignment: .top) {
            AppText.p2(label, color: ObecnoColors.grey, align: .leading)
                .frame(width: 88, alignment: .leading)
            Rectangle().fill(ObecnoColors.border).frame(width: 1, height: 18)
                .padding(.trailing, 12)
            AppText.p2(value, color: ObecnoColors.grey, align: .leading)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 12)
    }

    private var timelineSection: some View {
        let events = liveRequest.timeline.isEmpty
            ? LeavesViewModel.parseTimeline(
                nil,
                fallbackStatus: liveRequest.status,
                start: liveRequest.startDate,
                createdAt: liveRequest.createdAt,
                reason: liveRequest.reason
            )
            : liveRequest.timeline

        // Flutter shows newest decision first, then requested.
        let ordered = events.sorted { lhs, rhs in
            let rank: (LeaveTimelineKind) -> Int = {
                switch $0 {
                case .approved, .rejected: return 0
                case .requested: return 1
                }
            }
            return rank(lhs.kind) < rank(rhs.kind)
        }

        return VStack(alignment: .leading, spacing: 10) {
            ForEach(ordered) { event in
                timelineCard(event)
            }
        }
    }

    private func timelineCard(_ event: LeaveTimelineEvent) -> some View {
        let color: Color = {
            switch event.kind {
            case .approved: return ObecnoColors.primary
            case .rejected: return ObecnoColors.danger
            case .requested: return ObecnoColors.purple
            }
        }()
        let title: String = {
            switch event.kind {
            case .requested: return "Leave Requested"
            case .approved: return "Approved"
            case .rejected: return "Rejected"
            }
        }()
        let stamp = LeaveFormat.timelineStamp(event.at)
        let actorLine: String? = {
            let resolved = resolvedActorName(for: event)
            let label = resolved ?? "Manager"
            switch event.kind {
            case .approved: return "Approved by - \(label)"
            case .rejected: return "Rejected by - \(label)"
            case .requested: return nil
            }
        }()

        return VStack(alignment: .leading, spacing: 8) {
            AppText(text: title, size: 16, weight: .medium, color: color, align: .leading)
            HStack(alignment: .top, spacing: 8) {
                Group {
                    switch event.kind {
                    case .approved:
                        ObecnoImage(name: ObecnoAsset.check, height: 10, width: 10)
                    case .rejected:
                        ObecnoImage(name: ObecnoAsset.xmark, height: 10, width: 10)
                    case .requested:
                        Image(systemName: "clock")
                            .font(.system(size: 14))
                            .foregroundStyle(ObecnoColors.grey)
                    }
                }
                .frame(width: 16, height: 16)

                VStack(alignment: .leading, spacing: 4) {
                    if let actorLine {
                        AppText.p2(actorLine, color: ObecnoColors.grey, align: .leading)
                    }
                    AppText.p2("at \(stamp)", color: ObecnoColors.grey, align: .leading)
                    if event.kind == .rejected,
                       let reason = event.reason?.trimmingCharacters(in: .whitespacesAndNewlines),
                       !reason.isEmpty {
                        AppText.p2("Reason:", color: ObecnoColors.grey, align: .leading)
                            .padding(.top, 6)
                        AppText.p2(reason, color: ObecnoColors.subText, align: .leading)
                    }
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .appSheetCard(radius: 16)
    }

    private func resolvedActorName(for event: LeaveTimelineEvent) -> String? {
        if let actor = LeavesViewModel.personName(event.actorName) {
            return actor
        }
        return LeavesViewModel.personName(env.leaves.reportsToName)
    }

    private func deleteLeave() async {
        deleteError = nil
        guard let userId = env.auth.user?.id else { return }
        let ok = await env.leaves.deleteLeave(id: liveRequest.id, userId: userId)
        if ok {
            onDeleted?()
            dismiss()
        } else {
            deleteError = env.leaves.message ?? "Unable to cancel this leave"
        }
    }
}
