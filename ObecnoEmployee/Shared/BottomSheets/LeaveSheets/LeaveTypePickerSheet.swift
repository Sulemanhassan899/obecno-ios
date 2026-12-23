import SwiftUI

/// Flutter `LeaveTypePickerSheet` — radio list + Select confirm.
struct LeaveTypePickerSheet: View {
    var types: [LeaveType] = []
    let selectedId: String
    let requestedDays: Int
    let onSelect: (LeaveType) -> Void

    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var draftId: String = ""

    private var liveTypes: [LeaveType] {
        let fromEnv = env.leaves.pickerTypes
        return fromEnv.isEmpty ? types : fromEnv
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                AppText.h5("Leave type", weight: .semibold, align: .leading)
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(ObecnoColors.black)
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 16)

            Divider().overlay(ObecnoColors.border)

            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(liveTypes) { type in
                        let selected = type.id == draftId
                        let low = type.available <= 1
                        Button {
                            draftId = type.id
                        } label: {
                            HStack(spacing: 12) {
                                AppText(text: label(for: type), size: 16, weight: .regular, align: .leading)
                                Spacer(minLength: 8)
                                AppText.p2(
                                    LeaveFormat.availableLabel(type.available),
                                    color: low ? ObecnoColors.danger : ObecnoColors.blue
                                )
                                ZStack {
                                    Circle()
                                        .stroke(selected ? ObecnoColors.primary : ObecnoColors.border, lineWidth: 2)
                                        .frame(width: 22, height: 22)
                                    if selected {
                                        Circle()
                                            .fill(ObecnoColors.primary)
                                            .frame(width: 22, height: 22)
                                        Circle()
                                            .fill(ObecnoColors.white)
                                            .frame(width: 8, height: 8)
                                    }
                                }
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                            .background(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .fill(ObecnoColors.white)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                                            .stroke(
                                                selected ? ObecnoColors.primary : ObecnoColors.border,
                                                lineWidth: selected ? 1.5 : 1
                                            )
                                    )
                            )
                        }
                        .buttonStyle(.plain)
                    }
                    if liveTypes.isEmpty {
                        AppText.p2(
                            env.leaves.isLoading ? "Loading leave types..." : "No leave types available",
                            color: ObecnoColors.subText
                        )
                            .padding(.vertical, 40)
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(20)
            }
            .background(ObecnoColors.background)

            Divider().overlay(ObecnoColors.border)

            Button("Select") {
                guard let type = liveTypes.first(where: { $0.id == draftId }) else { return }
                onSelect(type)
                dismiss()
            }
            .font(ObecnoFont.poppins(16, weight: .semibold))
            .foregroundStyle(ObecnoColors.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(Capsule().fill(ObecnoColors.black))
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .background(ObecnoColors.white)
            .disabled(liveTypes.first(where: { $0.id == draftId }) == nil)
            .opacity(liveTypes.first(where: { $0.id == draftId }) == nil ? 0.5 : 1)
        }
        .background(ObecnoColors.white.ignoresSafeArea())
        .appSheetPresentation(AppSheetDetents.leaveTypePicker)
        .task {
            if liveTypes.isEmpty, let userId = env.auth.user?.id {
                await env.leaves.load(userId: userId)
            }
            if draftId.isEmpty {
                draftId = selectedId.isEmpty ? (liveTypes.first?.id ?? "") : selectedId
            }
        }
        .onAppear {
            draftId = selectedId.isEmpty ? (liveTypes.first?.id ?? "") : selectedId
        }
        .onChange(of: liveTypes.map(\.id)) { _, ids in
            if draftId.isEmpty || !ids.contains(draftId) {
                draftId = selectedId.isEmpty ? (ids.first ?? "") : selectedId
            }
        }
    }

    private func label(for type: LeaveType) -> String {
        switch type.id.lowercased() {
        case "casual": return "Casual leave"
        case "sick": return "Sick leave"
        case "misc": return "Miscellaneous leave"
        case "paternity": return "Paternity leave"
        case "bereavement": return "Bereavement leave"
        default: return type.name
        }
    }
}
