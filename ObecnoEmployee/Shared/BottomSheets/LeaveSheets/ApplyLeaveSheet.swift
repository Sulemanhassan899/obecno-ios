import SwiftUI
import UniformTypeIdentifiers

/// Flutter `ApplyLeaveSheet` — FAB on Leaves + nested from day overview / leave detail.
struct ApplyLeaveSheet: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss

    var existing: LeaveRequest?
    var initialDate: Date?

    @State private var startDate = Date()
    @State private var endDate = Date()
    @State private var selectedTypeId = ""
    @State private var note = ""
    @State private var documentName: String?
    @State private var documentData: Data?
    @State private var editingField: String? // "start" | "end"
    @State private var showTypePicker = false
    @State private var showDocImporter = false
    @State private var submitting = false
    @State private var errorMessage: String?

    private var types: [LeaveType] { env.leaves.pickerTypes }
    private var selectedType: LeaveType? {
        types.first { $0.id == selectedTypeId } ?? env.leaves.typeById(selectedTypeId)
    }

    private var dayCount: Int {
        let cal = Calendar.current
        let s = cal.startOfDay(for: startDate)
        let e = cal.startOfDay(for: endDate)
        guard e >= s else { return 0 }
        return (cal.dateComponents([.day], from: s, to: e).day ?? 0) + 1
    }

    private var isEdit: Bool { existing != nil }

    private var insufficientBalance: Bool {
        guard let type = selectedType else { return false }
        return type.available < Double(dayCount)
    }

    private var canSubmit: Bool {
        !selectedTypeId.isEmpty
            && dayCount > 0
            && endDate >= startDate
            && !insufficientBalance
            && !(selectedType?.requiresDocument == true && (documentName?.isEmpty ?? true))
            && !submitting
    }

    var body: some View {
        VStack(spacing: 0) {
            AppSheetHeader(title: isEdit ? "Edit" : "Apply for Leave") { dismiss() }
            Divider().overlay(ObecnoColors.border)

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    dateCard
                    durationBanner
                    if insufficientBalance { warningBanner }
                    typeCard
                    // Flutter `_documentSection` — always on Apply Leave (required only when type needs it).
                    documentSection
                    noteCard
                    if let errorMessage {
                        AppText.caption(errorMessage, color: ObecnoColors.danger, align: .leading)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }
            .background(ObecnoColors.background)

            Divider().overlay(ObecnoColors.border)
            footerBar
        }
        .background(ObecnoColors.white.ignoresSafeArea())
        .appSheetPresentation(AppSheetDetents.applyLeave)
        .task {
            if let userId = env.auth.user?.id {
                await env.leaves.ensureLoaded(userId: userId)
            }
            seed()
        }
        .sheet(isPresented: $showTypePicker) {
            LeaveTypePickerSheet(
                types: types,
                selectedId: selectedTypeId,
                requestedDays: max(1, dayCount)
            ) { type in
                selectedTypeId = type.id
            }
        }
        .fileImporter(
            isPresented: $showDocImporter,
            allowedContentTypes: [
                .pdf, .image, .jpeg, .png, .heic, .webP,
                UTType(filenameExtension: "doc") ?? .data,
                UTType(filenameExtension: "docx") ?? .data,
            ],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                let accessed = url.startAccessingSecurityScopedResource()
                defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                if let raw = try? Data(contentsOf: url) {
                    let compressed = LeaveDocumentCompressor.compress(raw, fileName: url.lastPathComponent)
                    documentName = compressed.fileName
                    documentData = compressed.bytes
                }
            }
        }
    }

    private var dateCard: some View {
        VStack(spacing: 0) {
            dateTimelineRow(title: "Start Date", date: startDate, field: "start", isLast: false)
            dateTimelineRow(title: "End Date", date: endDate, field: "end", isLast: true)
        }
        .padding(16)
        .appSheetCard(radius: 16)
    }

    private func dateTimelineRow(title: String, date: Date, field: String, isLast: Bool) -> some View {
        let active = editingField == field
        // Flutter `_dateTimelineItem` — 12pt dots, 2pt connector, date chip #E3EEFF, pen gap 8.
        let railWidth: CGFloat = 12
        return VStack(spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.25)) {
                    editingField = active ? nil : field
                }
            } label: {
                HStack(spacing: 12) {
                    Circle()
                        .fill(ObecnoColors.divider)
                        .frame(width: 12, height: 12)
                        .frame(width: railWidth, height: 12)
                    AppText.p2(title, color: ObecnoColors.subText, align: .leading)
                    Spacer(minLength: 8)
                    Text(LeaveFormat.dayMonthYear(date))
                        .font(ObecnoFont.poppins(16, weight: .medium))
                        .foregroundStyle(ObecnoColors.black)
                        .padding(.horizontal, active ? 12 : 0)
                        .padding(.vertical, active ? 8 : 0)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(active ? ObecnoColors.infoBanner : Color.clear)
                        )
                    ObecnoImage(name: ObecnoAsset.pen, height: 16, width: 16)
                }
                .padding(.vertical, 6)
            }
            .buttonStyle(.plain)

            HStack(alignment: .top, spacing: 12) {
                Group {
                    if !isLast {
                        Rectangle()
                            .fill(ObecnoColors.divider)
                            .frame(width: 2, height: active ? 220 : 28)
                    } else {
                        Color.clear.frame(width: 2, height: 0)
                    }
                }
                .frame(width: railWidth, alignment: .center)

                if active {
                    DatePicker(
                        "",
                        selection: field == "start" ? $startDate : $endDate,
                        displayedComponents: .date
                    )
                    .datePickerStyle(.wheel)
                    .labelsHidden()
                    .frame(maxWidth: .infinity)
                    .frame(height: 200)
                    .clipped()
                    .onChange(of: startDate) { _, newValue in
                        if endDate < newValue { endDate = newValue }
                    }
                    .onChange(of: endDate) { _, newValue in
                        if newValue < startDate { endDate = startDate }
                    }
                }
            }
        }
    }

    private var durationBanner: some View {
        HStack {
            AppText.p2("Leaves", color: ObecnoColors.subText, align: .leading)
            Spacer()
            AppText.p2(LeaveFormat.daysLabel(dayCount), color: ObecnoColors.subText)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(hex: 0xE3EEFF))
        )
    }

    private var warningBanner: some View {
        HStack(alignment: .center, spacing: 8) {
            ObecnoImage(name: ObecnoAsset.yellowTriangle, height: 20, width: 20)
            AppText.caption(
                "You don't have enough leave balance for this leave type.",
                color: ObecnoColors.grey,
                align: .leading
            )
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(ObecnoColors.yellow.opacity(0.18))
        )
    }

    private var typeCard: some View {
        Button {
            Task {
                if types.isEmpty, let userId = env.auth.user?.id {
                    await env.leaves.load(userId: userId)
                }
                showTypePicker = true
            }
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                AppText.p2("Leave type", color: ObecnoColors.grey, align: .leading)
                HStack {
                    AppText(text: selectedType?.name ?? "Select type", size: 16, weight: .medium, align: .leading)
                    if let type = selectedType {
                        AppText.p2(
                            LeaveFormat.availableLabel(type.available),
                            color: type.available <= 1 ? ObecnoColors.danger : ObecnoColors.blue
                        )
                    }
                    Spacer()
                    Image(systemName: "chevron.down")
                        .foregroundStyle(ObecnoColors.grey)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .appSheetCard(radius: 16)
        }
        .buttonStyle(.plain)
    }

    private var documentSection: some View {
        // Flutter Apply Leave — Document Required card + Select Document CTA.
        VStack(alignment: .leading, spacing: 16) {
            Text("Document Required")
                .font(ObecnoFont.poppins(14, weight: .semibold))
                .foregroundStyle(ObecnoColors.black)
                .frame(maxWidth: .infinity, alignment: .leading)

            HStack {
                Spacer(minLength: 0)
                Button { showDocImporter = true } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "doc.text")
                            .font(.system(size: 16, weight: .regular))
                            .foregroundStyle(ObecnoColors.grey)
                        Text(documentName ?? "Select Document")
                            .font(ObecnoFont.poppins(14, weight: .medium))
                            .foregroundStyle(ObecnoColors.black)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .background(
                        Capsule(style: .continuous)
                            .fill(ObecnoColors.white)
                            .overlay(
                                Capsule(style: .continuous)
                                    .stroke(ObecnoColors.border, lineWidth: 1)
                            )
                    )
                }
                .buttonStyle(.plain)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 8)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(ObecnoColors.white)
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(ObecnoColors.border, lineWidth: 1)
                )
        )
    }

    private var noteCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            AppText.p2("Note", color: ObecnoColors.grey, align: .leading)
            TextField("Add a note (optional)", text: $note, axis: .vertical)
                .font(ObecnoFont.poppins(14))
                .lineLimit(3...6)
                .foregroundStyle(ObecnoColors.black)
        }
        .padding(14)
        .appSheetCard(radius: 16)
    }

    private var footerBar: some View {
        HStack(spacing: 12) {
            Button(isEdit ? "Cancel" : "Clear") {
                if isEdit { dismiss(); return }
                clearForm()
            }
            .font(ObecnoFont.poppins(14, weight: .medium))
            .foregroundStyle(ObecnoColors.black)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(
                Capsule()
                    .stroke(ObecnoColors.border)
                    .background(Capsule().fill(ObecnoColors.white))
            )

            Button(submitting ? "Saving..." : (isEdit ? "Save Change" : "Submit")) {
                Task { await submit() }
            }
            .font(ObecnoFont.poppins(14, weight: .semibold))
            .foregroundStyle(ObecnoColors.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(Capsule().fill(canSubmit ? ObecnoColors.black : ObecnoColors.grey50))
            .disabled(!canSubmit)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .background(ObecnoColors.white)
    }

    private func clearForm() {
        let seed = initialDate ?? Date()
        startDate = Calendar.current.startOfDay(for: seed)
        endDate = Calendar.current.date(byAdding: .day, value: 2, to: startDate) ?? startDate
        note = ""
        documentName = nil
        documentData = nil
        errorMessage = nil
        editingField = nil
        if let casual = env.leaves.typeByNameHint("casual") {
            selectedTypeId = casual.id
        } else {
            selectedTypeId = types.first?.id ?? ""
        }
    }

    private func seed() {
        if let existing {
            if let s = AttendanceFormatters.parseISODate(existing.startDate) { startDate = s }
            if let e = AttendanceFormatters.parseISODate(existing.endDate) { endDate = e }
            note = existing.reason ?? ""
            documentName = existing.documentName
            if let match = env.leaves.typeById(existing.typeId)
                ?? env.leaves.typeByNameHint(existing.typeName) {
                selectedTypeId = match.id
            }
        } else {
            clearForm()
        }
    }

    private func submit() async {
        guard let userId = env.auth.user?.id else { return }
        submitting = true
        errorMessage = nil
        defer { submitting = false }
        env.leaves.selectedTypeId = selectedTypeId
        env.leaves.startDate = startDate
        env.leaves.endDate = endDate
        env.leaves.reason = note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "Leave request"
            : note
        env.leaves.documentName = documentName
        env.leaves.documentData = documentData
        env.leaves.editingLeaveId = existing?.id
        await env.leaves.apply(userId: userId)
        if let msg = env.leaves.message,
           msg.lowercased().contains("unable") || msg.lowercased().contains("fail") {
            errorMessage = msg
            return
        }
        dismiss()
    }
}
