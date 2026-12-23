import Foundation

enum APIError: LocalizedError, Equatable {
    case offline
    case cancelled
    case unauthorized(String)
    case http(status: Int, message: String, fieldErrors: [String: String]?)
    case decoding(String)
    case unknown(String)

    var errorDescription: String? {
        switch self {
        case .offline:
            return "No internet connection."
        case .cancelled:
            return "Request cancelled."
        case .unauthorized(let message):
            return message
        case .http(_, let message, _):
            return message
        case .decoding(let message):
            return message
        case .unknown(let message):
            return message
        }
    }

    var statusCode: Int? {
        switch self {
        case .unauthorized: return 401
        case .http(let status, _, _): return status
        default: return nil
        }
    }
}

struct APIEnvelope<T: Decodable>: Decodable {
    let success: Bool?
    let message: String?
    let data: T?
}

struct AnyCodableJSON: Decodable {
    let value: Any

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            value = NSNull()
        } else if let bool = try? container.decode(Bool.self) {
            value = bool
        } else if let int = try? container.decode(Int.self) {
            value = int
        } else if let double = try? container.decode(Double.self) {
            value = double
        } else if let string = try? container.decode(String.self) {
            value = string
        } else if let array = try? container.decode([AnyCodableJSON].self) {
            value = array.map(\.value)
        } else if let dict = try? container.decode([String: AnyCodableJSON].self) {
            value = dict.mapValues(\.value)
        } else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unsupported JSON")
        }
    }
}
