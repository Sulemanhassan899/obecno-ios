import Foundation

@MainActor
@Observable
final class SyncService {
    private let client: APIClient
    private let queue: AttendanceQueueStore
    private let maxRetries = 5

    private(set) var isSyncing = false
    private(set) var lastSyncSucceeded: Bool?
    var userIdProvider: () -> String? = { nil }
    var onSyncing: (() -> Void)?
    var onSynced: ((Bool) -> Void)?

    init(client: APIClient = .shared, queue: AttendanceQueueStore = .shared) {
        self.client = client
        self.queue = queue
    }

    func syncPendingData() async {
        guard !isSyncing else { return }
        guard NetworkMonitor.shared.isEffectivelyOnline else { return }
        let userId = userIdProvider()
        let pending = queue.pending(userId: userId)
        guard !pending.isEmpty else { return }

        isSyncing = true
        onSyncing?()
        defer { isSyncing = false }

        var allOk = true
        for item in pending {
            do {
                _ = try await client.post(
                    APIConstants.Endpoints.attendance,
                    body: item.payload.toAPIJSON()
                )
                queue.markSynced(id: item.id)
            } catch {
                allOk = false
                let retries = queue.recordFailure(id: item.id)
                if retries >= maxRetries {
                    queue.markDeadLetter(id: item.id)
                }
            }
        }
        lastSyncSucceeded = allOk
        onSynced?(allOk)
    }
}
