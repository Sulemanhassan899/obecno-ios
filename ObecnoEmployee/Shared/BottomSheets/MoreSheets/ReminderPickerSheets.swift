import SwiftUI

/// Flutter `ReminderTimePickerSheet`.
struct ReminderTimePickerSheet: View {
    let title: String
    let initial: Date
    let resetTo: Date
    let onDone: (Date) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var value: Date

    init(title: String = "Remind me at", initial: Date, resetTo: Date, onDone: @escaping (Date) -> Void) {
        self.title = title
        self.initial = initial
        self.resetTo = resetTo
        self.onDone = onDone
        _value = State(initialValue: initial)
    }

    var body: some View {
        VStack(spacing: 0) {
            AppSheetHeader(title: title) { dismiss() }
            Divider().overlay(ObecnoColors.border)

            DatePicker("", selection: $value, displayedComponents: .hourAndMinute)
                .labelsHidden()
                .datePickerStyle(.wheel)
                .padding(.vertical, 12)

            HStack(spacing: 12) {
                Button("Reset") { value = resetTo }
                    .font(ObecnoFont.poppins(14, weight: .medium))
                    .foregroundStyle(ObecnoColors.grey)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Capsule().stroke(ObecnoColors.border))

                Button("Done") {
                    onDone(value)
                    dismiss()
                }
                .font(ObecnoFont.poppins(14, weight: .semibold))
                .foregroundStyle(ObecnoColors.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(Capsule().fill(ObecnoColors.black))
            }
            .padding(20)
        }
        .background(ObecnoColors.white.ignoresSafeArea())
        .appSheetPresentation(AppSheetDetents.medium)
    }
}

/// Flutter `ReminderDurationPickerSheet` — uses `ReminderCopy.durationOptionsInMinutes`.
struct ReminderDurationPickerSheet: View {
    let title: String
    let initialMinutes: Int
    let resetMinutes: Int
    let onDone: (Int) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var minutes: Int

    private let options = ReminderCopy.durationOptionsInMinutes

    init(
        title: String = "Notify me after",
        initialMinutes: Int,
        resetMinutes: Int,
        onDone: @escaping (Int) -> Void
    ) {
        self.title = title
        self.initialMinutes = initialMinutes
        self.resetMinutes = resetMinutes
        self.onDone = onDone
        _minutes = State(initialValue: ReminderCopy.snapDuration(initialMinutes))
    }

    var body: some View {
        VStack(spacing: 0) {
            AppSheetHeader(title: title) { dismiss() }
            Divider().overlay(ObecnoColors.border)

            Picker("Duration", selection: $minutes) {
                ForEach(options, id: \.self) { m in
                    Text(ReminderCopy.durationPhrase(m)).tag(m)
                }
            }
            .pickerStyle(.wheel)
            .padding(.vertical, 8)

            HStack(spacing: 12) {
                Button("Reset") { minutes = ReminderCopy.snapDuration(resetMinutes) }
                    .font(ObecnoFont.poppins(14, weight: .medium))
                    .foregroundStyle(ObecnoColors.grey)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Capsule().stroke(ObecnoColors.border))

                Button("Done") {
                    onDone(minutes)
                    dismiss()
                }
                .font(ObecnoFont.poppins(14, weight: .semibold))
                .foregroundStyle(ObecnoColors.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(Capsule().fill(ObecnoColors.black))
            }
            .padding(20)
        }
        .background(ObecnoColors.white.ignoresSafeArea())
        .appSheetPresentation(AppSheetDetents.medium)
    }
}
