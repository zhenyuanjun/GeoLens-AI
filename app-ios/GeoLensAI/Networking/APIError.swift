import Foundation

enum APIError: Error, Equatable {
    case invalidURL
    case encodingFailed(String)
    case decodingFailed(String)
    case transport(String)
    case invalidResponse
    case requestFailed(statusCode: Int, message: String?)
}

extension APIError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "The API URL could not be created."
        case .encodingFailed(let message):
            return "The request body could not be encoded. \(message)"
        case .decodingFailed(let message):
            return "The response could not be decoded. \(message)"
        case .transport(let message):
            return "The network request failed. \(message)"
        case .invalidResponse:
            return "The server response was not an HTTP response."
        case .requestFailed(let statusCode, let message):
            if let message {
                return "Request failed with status \(statusCode): \(message)"
            }
            return "Request failed with status \(statusCode)."
        }
    }
}
