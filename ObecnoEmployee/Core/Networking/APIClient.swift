import Foundation
import Network

/// Flutter `ConnectivityService` + AppGuard offline signal.
@MainActor
@Observable
final class NetworkMonitor {
    static let shared = NetworkMonitor()
    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "obecno.network")
    private(set) var isOnline = true
    /// Fired when effective connectivity flips (online ↔ offline).
    var onConnectivityChanged: ((Bool) -> Void)?

    #if DEBUG
    /// Launch arg `-force_offline` or QA toggle — forces AppGuard offline path.
    var forceOffline = false
    #endif

    /// Flutter AppGuard effective connectivity (respects DEBUG force).
    var isEffectivelyOnline: Bool {
        #if DEBUG
        if forceOffline { return false }
        #endif
        return isOnline
    }

    private init() {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-force_offline") {
            forceOffline = true
        }
        #endif
        monitor.pathUpdateHandler = { [weak self] path in
            Task { @MainActor in
                guard let self else { return }
                let next = path.status == .satisfied
                let previousEffective = self.isEffectivelyOnline
                self.isOnline = next
                let nextEffective = self.isEffectivelyOnline
                if previousEffective != nextEffective {
                    self.onConnectivityChanged?(nextEffective)
                }
            }
        }
        monitor.start(queue: queue)
    }

    #if DEBUG
    func setForceOffline(_ offline: Bool) {
        let previous = isEffectivelyOnline
        forceOffline = offline
        let next = isEffectivelyOnline
        if previous != next {
            onConnectivityChanged?(next)
        }
    }
    #endif
}

final class APIClient: @unchecked Sendable {
    static let shared = APIClient()

    private let session: URLSession
    private let tokenService: TokenService
    var onUnauthorized: (() async -> Void)?
    var onRefresh: (() async -> Bool)?

    init(tokenService: TokenService = .shared) {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = APIConstants.connectTimeout
        config.timeoutIntervalForResource = APIConstants.resourceTimeout
        self.session = URLSession(configuration: config)
        self.tokenService = tokenService
    }

    func get(
        _ path: String,
        query: [String: String] = [:],
        skipAuthInterceptor: Bool = false
    ) async throws -> [String: Any] {
        try await request(method: "GET", path: path, query: query, body: nil, skipAuthInterceptor: skipAuthInterceptor)
    }

    func post(
        _ path: String,
        body: [String: Any]? = nil,
        skipAuthInterceptor: Bool = false
    ) async throws -> [String: Any] {
        try await request(method: "POST", path: path, query: [:], body: body, skipAuthInterceptor: skipAuthInterceptor)
    }

    func put(
        _ path: String,
        body: [String: Any]? = nil,
        skipAuthInterceptor: Bool = false
    ) async throws -> [String: Any] {
        try await request(method: "PUT", path: path, query: [:], body: body, skipAuthInterceptor: skipAuthInterceptor)
    }

    func delete(
        _ path: String,
        body: [String: Any]? = nil,
        skipAuthInterceptor: Bool = false
    ) async throws -> [String: Any] {
        try await request(method: "DELETE", path: path, query: [:], body: body, skipAuthInterceptor: skipAuthInterceptor)
    }

    /// Flutter `ApiClient.postMultipart` — form fields + optional file part.
    func postMultipart(
        _ path: String,
        fields: [String: String] = [:],
        fileFieldName: String? = nil,
        fileData: Data? = nil,
        fileName: String = "file.bin",
        mimeType: String = "application/octet-stream",
        skipAuthInterceptor: Bool = false
    ) async throws -> [String: Any] {
        if !(await MainActor.run { NetworkMonitor.shared.isEffectivelyOnline }) {
            throw APIError.offline
        }

        let boundary = "Boundary-\(UUID().uuidString)"
        var components = URLComponents(
            url: APIConstants.baseURL.appendingPathComponent(
                trimmed("\(APIConstants.apiVersion)\(path.hasPrefix("/") ? path : "/\(path)")")
            ),
            resolvingAgainstBaseURL: false
        )
        guard let url = components?.url else {
            throw APIError.unknown("Invalid URL")
        }

        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        urlRequest.setValue("application/json", forHTTPHeaderField: "Accept")
        if let auth = await tokenService.authorizationHeader() {
            urlRequest.setValue(auth, forHTTPHeaderField: "Authorization")
        }

        var body = Data()
        for (key, value) in fields {
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"\(key)\"\r\n\r\n".data(using: .utf8)!)
            body.append("\(value)\r\n".data(using: .utf8)!)
        }
        if let fileFieldName, let fileData {
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append(
                "Content-Disposition: form-data; name=\"\(fileFieldName)\"; filename=\"\(fileName)\"\r\n"
                    .data(using: .utf8)!
            )
            body.append("Content-Type: \(mimeType)\r\n\r\n".data(using: .utf8)!)
            body.append(fileData)
            body.append("\r\n".data(using: .utf8)!)
        }
        body.append("--\(boundary)--\r\n".data(using: .utf8)!)
        urlRequest.httpBody = body

        do {
            let (data, response) = try await session.data(for: urlRequest)
            guard let http = response as? HTTPURLResponse else {
                throw APIError.unknown("Invalid response")
            }
            let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
            let message = (json["message"] as? String) ?? HTTPURLResponse.localizedString(forStatusCode: http.statusCode)
            if http.statusCode == 401 || http.statusCode == 419 {
                if !skipAuthInterceptor, await recoverUnauthorized() {
                    return try await postMultipart(
                        path,
                        fields: fields,
                        fileFieldName: fileFieldName,
                        fileData: fileData,
                        fileName: fileName,
                        mimeType: mimeType,
                        skipAuthInterceptor: true
                    )
                }
                if !skipAuthInterceptor { await onUnauthorized?() }
                throw APIError.unauthorized(message)
            }
            if !(200..<300).contains(http.statusCode) {
                let fieldErrors = json["errors"] as? [String: String]
                throw APIError.http(status: http.statusCode, message: message, fieldErrors: fieldErrors)
            }
            return normalize(json)
        } catch let error as APIError {
            throw error
        } catch is CancellationError {
            throw APIError.cancelled
        } catch let urlError as URLError where urlError.code == .cancelled {
            throw APIError.cancelled
        } catch {
            if Task.isCancelled { throw APIError.cancelled }
            throw APIError.unknown(error.localizedDescription)
        }
    }

    private func request(
        method: String,
        path: String,
        query: [String: String],
        body: [String: Any]?,
        skipAuthInterceptor: Bool,
        attempt: Int = 0,
        didRefresh: Bool = false
    ) async throws -> [String: Any] {
        if !(await MainActor.run { NetworkMonitor.shared.isEffectivelyOnline }) {
            throw APIError.offline
        }

        var components = URLComponents(
            url: APIConstants.baseURL.appendingPathComponent(
                trimmed("\(APIConstants.apiVersion)\(path.hasPrefix("/") ? path : "/\(path)")")
            ),
            resolvingAgainstBaseURL: false
        )
        if !query.isEmpty {
            components?.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        }
        guard let url = components?.url else {
            throw APIError.unknown("Invalid URL")
        }

        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = method
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.setValue("application/json", forHTTPHeaderField: "Accept")
        if let auth = await tokenService.authorizationHeader() {
            urlRequest.setValue(auth, forHTTPHeaderField: "Authorization")
        }
        if let body {
            urlRequest.httpBody = try JSONSerialization.data(withJSONObject: body, options: [])
        }

        do {
            let (data, response) = try await session.data(for: urlRequest)
            guard let http = response as? HTTPURLResponse else {
                throw APIError.unknown("Invalid response")
            }

            let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
            let message = (json["message"] as? String) ?? HTTPURLResponse.localizedString(forStatusCode: http.statusCode)

            if http.statusCode == 401 || http.statusCode == 419 {
                if !skipAuthInterceptor, !didRefresh, await recoverUnauthorized() {
                    return try await request(
                        method: method,
                        path: path,
                        query: query,
                        body: body,
                        skipAuthInterceptor: skipAuthInterceptor,
                        attempt: attempt,
                        didRefresh: true
                    )
                }
                if !skipAuthInterceptor {
                    await onUnauthorized?()
                }
                throw APIError.unauthorized(message)
            }

            if !(200..<300).contains(http.statusCode) {
                let fieldErrors = json["errors"] as? [String: String]
                throw APIError.http(status: http.statusCode, message: message, fieldErrors: fieldErrors)
            }

            return normalize(json)
        } catch let error as APIError {
            throw error
        } catch is CancellationError {
            throw APIError.cancelled
        } catch let urlError as URLError where urlError.code == .cancelled {
            throw APIError.cancelled
        } catch {
            if Task.isCancelled { throw APIError.cancelled }
            if attempt < APIConstants.maxRetries, method == "GET" {
                let delay = APIConstants.retryBaseDelay * pow(2.0, Double(attempt))
                try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                return try await request(
                    method: method,
                    path: path,
                    query: query,
                    body: body,
                    skipAuthInterceptor: skipAuthInterceptor,
                    attempt: attempt + 1,
                    didRefresh: didRefresh
                )
            }
            throw APIError.unknown(error.localizedDescription)
        }
    }

    /// Flutter `putMultipart` — pending leave update with a document.
    func putMultipart(
        _ path: String,
        fields: [String: String] = [:],
        fileFieldName: String? = nil,
        fileData: Data? = nil,
        fileName: String = "file.bin",
        mimeType: String = "application/octet-stream",
        skipAuthInterceptor: Bool = false
    ) async throws -> [String: Any] {
        if !(await MainActor.run { NetworkMonitor.shared.isEffectivelyOnline }) {
            throw APIError.offline
        }

        let boundary = "Boundary-\(UUID().uuidString)"
        var components = URLComponents(
            url: APIConstants.baseURL.appendingPathComponent(
                trimmed("\(APIConstants.apiVersion)\(path.hasPrefix("/") ? path : "/\(path)")")
            ),
            resolvingAgainstBaseURL: false
        )
        guard let url = components?.url else {
            throw APIError.unknown("Invalid URL")
        }

        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = "PUT"
        urlRequest.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        urlRequest.setValue("application/json", forHTTPHeaderField: "Accept")
        if let auth = await tokenService.authorizationHeader() {
            urlRequest.setValue(auth, forHTTPHeaderField: "Authorization")
        }

        var body = Data()
        for (key, value) in fields {
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"\(key)\"\r\n\r\n".data(using: .utf8)!)
            body.append("\(value)\r\n".data(using: .utf8)!)
        }
        if let fileFieldName, let fileData {
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append(
                "Content-Disposition: form-data; name=\"\(fileFieldName)\"; filename=\"\(fileName)\"\r\n"
                    .data(using: .utf8)!
            )
            body.append("Content-Type: \(mimeType)\r\n\r\n".data(using: .utf8)!)
            body.append(fileData)
            body.append("\r\n".data(using: .utf8)!)
        }
        body.append("--\(boundary)--\r\n".data(using: .utf8)!)
        urlRequest.httpBody = body

        do {
            let (data, response) = try await session.data(for: urlRequest)
            guard let http = response as? HTTPURLResponse else {
                throw APIError.unknown("Invalid response")
            }
            let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
            let message = (json["message"] as? String) ?? HTTPURLResponse.localizedString(forStatusCode: http.statusCode)
            if http.statusCode == 401 || http.statusCode == 419 {
                if !skipAuthInterceptor, await recoverUnauthorized() {
                    return try await putMultipart(
                        path,
                        fields: fields,
                        fileFieldName: fileFieldName,
                        fileData: fileData,
                        fileName: fileName,
                        mimeType: mimeType,
                        skipAuthInterceptor: true
                    )
                }
                if !skipAuthInterceptor { await onUnauthorized?() }
                throw APIError.unauthorized(message)
            }
            if !(200..<300).contains(http.statusCode) {
                let fieldErrors = json["errors"] as? [String: String]
                throw APIError.http(status: http.statusCode, message: message, fieldErrors: fieldErrors)
            }
            return normalize(json)
        } catch let error as APIError {
            throw error
        } catch is CancellationError {
            throw APIError.cancelled
        } catch let urlError as URLError where urlError.code == .cancelled {
            throw APIError.cancelled
        } catch {
            if Task.isCancelled { throw APIError.cancelled }
            throw APIError.unknown(error.localizedDescription)
        }
    }

    private func recoverUnauthorized() async -> Bool {
        guard let onRefresh else { return false }
        return await onRefresh()
    }

    private func normalize(_ json: [String: Any]) -> [String: Any] {
        var copy = json
        if let data = copy["data"] as? String {
            let trimmed = data.trimmingCharacters(in: .whitespacesAndNewlines)
            if (trimmed.hasPrefix("{") || trimmed.hasPrefix("[")),
               let raw = trimmed.data(using: .utf8),
               let decoded = try? JSONSerialization.jsonObject(with: raw) {
                copy["data"] = decoded
            }
        }
        return copy
    }

    private func trimmed(_ path: String) -> String {
        if path.hasPrefix("/") {
            return String(path.dropFirst())
        }
        return path
    }
}
