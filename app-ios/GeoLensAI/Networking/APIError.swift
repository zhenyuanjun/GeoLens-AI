import Foundation

enum APIError: Error, Equatable {
    case invalidURL
    case encodingFailed
    case decodingFailed
    case transport(Int?)
    case invalidResponse
    case requestFailed(statusCode: Int, message: String?)
}

extension APIError: LocalizedError {
    var errorDescription: String? {
        AppFailure.presenting(self, context: .loading).displayMessage
    }
}
