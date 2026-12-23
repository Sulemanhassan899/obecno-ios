import Foundation
import SwiftUI

struct JoinInviteRecord: Codable, Equatable, Identifiable {
    var id: String
    var companyName: String
    var token: String
    var createdAt: Date
}

@MainActor
@Observable
final class JoinInviteViewModel {
    private let defaults = UserDefaults.standard
    private(set) var records: [JoinInviteRecord] = []
    private(set) var activeCompanyName: String?
    private(set) var showUnverifiedBanner = false
    private(set) var pendingDeepLinkToken: String?

    init() {
        load()
    }

    func load() {
        if let data = defaults.data(forKey: AppPreferenceKey.joinInviteRecords),
           let decoded = try? JSONDecoder().decode([JoinInviteRecord].self, from: data) {
            records = decoded
        }
        activeCompanyName = defaults.string(forKey: AppPreferenceKey.joinInviteActiveSession)
        showUnverifiedBanner = activeCompanyName != nil
    }

    func handleIncomingURL(_ url: URL) {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return }
        let token =
            components.queryItems?.first(where: { $0.name == "token" || $0.name == "invite" })?.value
            ?? components.path.split(separator: "/").last.map(String.init)
        guard let token, !token.isEmpty else { return }
        pendingDeepLinkToken = token
        let company = components.queryItems?.first(where: { $0.name == "company" })?.value ?? "Your company"
        let record = JoinInviteRecord(id: UUID().uuidString, companyName: company, token: token, createdAt: Date())
        records.insert(record, at: 0)
        persist()
        activeCompanyName = company
        showUnverifiedBanner = true
        defaults.set(company, forKey: AppPreferenceKey.joinInviteActiveSession)
    }

    func markJoined(companyName: String) {
        activeCompanyName = companyName
        showUnverifiedBanner = true
        defaults.set(companyName, forKey: AppPreferenceKey.joinInviteActiveSession)
    }

    func clearUnverifiedBanner() {
        showUnverifiedBanner = false
        defaults.removeObject(forKey: AppPreferenceKey.joinInviteActiveSession)
        activeCompanyName = nil
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(records) {
            defaults.set(data, forKey: AppPreferenceKey.joinInviteRecords)
        }
    }
}

struct YouveJoinedScreen: View {
    let companyName: String
    var onContinue: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 56))
                .foregroundStyle(ObecnoColors.primary)
            Text("You've joined").font(.largeTitle.bold())
            Text(companyName)
                .font(.title3)
                .foregroundStyle(ObecnoColors.subText)
            MyButton(title: "Continue", backgroundColor: ObecnoColors.black) { onContinue() }
        }
        .padding(24)
    }
}

struct UnverifiedAccountBanner: View {
    let companyName: String
    var body: some View {
        HStack {
            Image(systemName: "exclamationmark.triangle.fill")
            Text("Verify your account for \(companyName)")
                .font(.footnote.weight(.medium))
            Spacer()
        }
        .padding(12)
        .background(ObecnoColors.warning.opacity(0.25))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}
