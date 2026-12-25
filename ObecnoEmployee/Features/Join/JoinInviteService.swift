import Foundation
import SwiftUI

struct JoinInviteRecord: Codable, Equatable, Identifiable {
    var id: String
    var companyName: String
    var token: String
    var createdAt: Date
    var contact: String?
    var password: String?
    var channel: String? = nil
    var source: String? = nil
    var status: String? = nil
    var locationId: String? = nil
    var locationName: String? = nil
    var joinedAt: Date? = nil
    var reviewedAt: Date? = nil

    init(
        id: String,
        companyName: String,
        token: String,
        createdAt: Date,
        contact: String? = nil,
        password: String? = nil
    ) {
        self.id = id
        self.companyName = companyName
        self.token = token
        self.createdAt = createdAt
        self.contact = contact
        self.password = password
    }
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

    func hasLocalAccount(_ contact: String) -> Bool {
        let c = contact.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return records.contains {
            ($0.contact ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == c
        }
    }

    var hasOpenLinkInvite: Bool { !records.isEmpty }

    func handleIncomingURL(_ url: URL) {
        guard JoinDeepLink.isJoinURL(url) else { return }
        if JoinDeepLink.isDownloadURL(url) { return }
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return }
        let token =
            components.queryItems?.first(where: { $0.name == "token" || $0.name == "invite" })?.value
            ?? components.path.split(separator: "/").last.map(String.init)
        guard let token, !token.isEmpty else { return }
        pendingDeepLinkToken = token
        let company = components.queryItems?.first(where: { $0.name == "company" })?.value ?? "Your company"
        var record = JoinInviteRecord(id: UUID().uuidString, companyName: company, token: token, createdAt: Date())
        record.channel = "email"
        record.source = "link"
        record.status = "invited"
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
        if let data = try? JoinInvitePersist.encodeForDisk(records) {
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
