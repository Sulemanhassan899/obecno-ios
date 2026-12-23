import SwiftUI

/// Flutter `LeaveStatusFilterSheet` — Show filter with Select confirm.
struct LeaveStatusFilterSheet: View {
    var selected: LeaveStatus?
    let onSelect: (LeaveStatus?) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var draft: LeaveStatus?

    private let options: [(LeaveStatus?, String, Color?)] = [
        (nil, "All types", nil),
        (.pending, "Pending", ObecnoColors.yellow),
        (.approved, "Approved", ObecnoColors.primary),
        (.rejected, "Rejected", ObecnoColors.danger),
    ]

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                AppText.h5("Show", weight: .semibold, align: .leading)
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
                VStack(spacing: 10) {
                    ForEach(Array(options.enumerated()), id: \.offset) { _, option in
                        let isOn = option.0 == draft
                        let accent = option.2 ?? ObecnoColors.primary
                        Button {
                            draft = option.0
                        } label: {
                            HStack {
                                Text(option.1)
                                    .font(ObecnoFont.poppins(16, weight: .medium))
                                    .foregroundStyle(option.2 ?? ObecnoColors.black)
                                Spacer()
                                ZStack {
                                    Circle()
                                        .stroke(isOn ? accent : ObecnoColors.border, lineWidth: 2)
                                        .frame(width: 22, height: 22)
                                    if isOn {
                                        Circle()
                                            .fill(accent)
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
                                            .stroke(isOn ? accent : ObecnoColors.border, lineWidth: isOn ? 1.5 : 1)
                                    )
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(20)
            }
            .background(ObecnoColors.background)

            Divider().overlay(ObecnoColors.border)

            Button("Select") {
                onSelect(draft)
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
        }
        .background(ObecnoColors.white.ignoresSafeArea())
        .appSheetPresentation(AppSheetDetents.statusFilter)
        .onAppear { draft = selected }
    }
}
