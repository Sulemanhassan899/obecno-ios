import SwiftUI

/// Flutter `LocationBottomSheet` — Select location (1:1).
struct LocationBottomSheet: View {
    let locations: [AuthLocation]
    let selectedId: String?
    var nearIds: Set<String> = []
    let onSelect: (AuthLocation) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var selectedName: String?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                AppText.h5("Select location", align: .leading)
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(ObecnoColors.black)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 16)

            Spacer().frame(height: 10)

            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(locations) { loc in
                        locationCard(loc)
                            .padding(.bottom, 14)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
        }
        .padding(.vertical, 10)
        .background(ObecnoColors.white.ignoresSafeArea())
        .appSheetPresentation(AppSheetDetents.mediumLarge)
        .onAppear {
            selectedName = locations.first(where: { $0.id == selectedId })?.name
        }
    }

    private func locationCard(_ loc: AuthLocation) -> some View {
        let selected = (selectedName ?? "") == loc.name || loc.id == selectedId
        let near = nearIds.contains(loc.id)
        let address: String = {
            let name = loc.name.trimmingCharacters(in: .whitespaces)
            return name.isEmpty ? "Not in office range" : "Not in [\(name)] range"
        }()

        return Button {
            selectedName = loc.name
            onSelect(loc)
            dismiss()
        } label: {
            VStack(spacing: 0) {
                HStack(alignment: .center, spacing: 12) {
                    ObecnoImage(name: ObecnoAsset.dummyMaps, height: 60, width: 60)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                    VStack(alignment: .leading, spacing: 4) {
                        AppText(text: loc.name, size: 16, weight: .semibold, align: .leading)
                        HStack(alignment: .top, spacing: 5) {
                            ObecnoImage(name: ObecnoAsset.locationDot, height: 12, width: 12)
                                .padding(.top, 2)
                            AppText.caption(address, color: ObecnoColors.grey, align: .leading)
                                .lineLimit(2)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    ZStack {
                        Circle()
                            .stroke(selected ? ObecnoColors.primary : ObecnoColors.grey, lineWidth: selected ? 4 : 1)
                            .frame(width: 16, height: 16)
                        if selected {
                            Circle()
                                .fill(ObecnoColors.primary)
                                .frame(width: 16, height: 16)
                            Circle()
                                .fill(ObecnoColors.white)
                                .frame(width: 10, height: 10)
                        }
                    }
                }
                .padding(12)

                if near {
                    HStack(spacing: 8) {
                        ObecnoImage(name: ObecnoAsset.gpsPin, height: 14, width: 14)
                        AppText(text: "Near this location", size: 12, weight: .medium, color: ObecnoColors.grey, align: .leading)
                        Spacer()
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Color(red: 234 / 255, green: 244 / 255, blue: 255 / 255))
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(selected ? ObecnoColors.primary : ObecnoColors.border, lineWidth: selected ? 1.5 : 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}
