import Foundation

struct EmptyResponse: Decodable, Equatable {}

final class APIClient {
    private let baseURL: URL
    private let urlSession: URLSession
    private let decoder: JSONDecoder
    private let encoder: JSONEncoder

    init(
        baseURL: URL,
        urlSession: URLSession = .shared,
        decoder: JSONDecoder = JSONCoding.decoder,
        encoder: JSONEncoder = JSONCoding.encoder
    ) {
        self.baseURL = baseURL
        self.urlSession = urlSession
        self.decoder = decoder
        self.encoder = encoder
    }

    func send<Response: Decodable>(
        _ endpoint: APIEndpoint,
        responseType: Response.Type = Response.self
    ) async throws -> Response {
        try await send(endpoint, bodyData: nil, responseType: responseType)
    }

    func send<Request: Encodable, Response: Decodable>(
        _ endpoint: APIEndpoint,
        body: Request,
        responseType: Response.Type = Response.self
    ) async throws -> Response {
        do {
            let bodyData = try encoder.encode(body)
            return try await send(endpoint, bodyData: bodyData, responseType: responseType)
        } catch let error as APIError {
            throw error
        } catch {
            throw APIError.encodingFailed(error.localizedDescription)
        }
    }

    private func send<Response: Decodable>(
        _ endpoint: APIEndpoint,
        bodyData: Data?,
        responseType: Response.Type
    ) async throws -> Response {
        let request = try makeRequest(endpoint, bodyData: bodyData)
        let data: Data
        let response: URLResponse

        do {
            (data, response) = try await urlSession.data(for: request)
        } catch {
            throw APIError.transport(error.localizedDescription)
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }

        guard (200..<300).contains(httpResponse.statusCode) else {
            throw APIError.requestFailed(
                statusCode: httpResponse.statusCode,
                message: decodeErrorMessage(from: data)
            )
        }

        if responseType == EmptyResponse.self {
            return EmptyResponse() as! Response
        }

        do {
            return try decoder.decode(Response.self, from: data)
        } catch {
            throw APIError.decodingFailed(error.localizedDescription)
        }
    }

    private func makeRequest(_ endpoint: APIEndpoint, bodyData: Data?) throws -> URLRequest {
        guard var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
            throw APIError.invalidURL
        }

        let basePath = components.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let endpointPath = endpoint.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        components.path = "/" + [basePath, endpointPath]
            .filter { !$0.isEmpty }
            .joined(separator: "/")
        components.queryItems = endpoint.queryItems.isEmpty ? nil : endpoint.queryItems

        guard let url = components.url else {
            throw APIError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = endpoint.method.rawValue
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        if let bodyData {
            request.httpBody = bodyData
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }

        return request
    }

    private func decodeErrorMessage(from data: Data) -> String? {
        guard !data.isEmpty else {
            return nil
        }

        if let errorResponse = try? decoder.decode(APIErrorResponse.self, from: data) {
            return errorResponse.message
        }

        return String(data: data, encoding: .utf8)
    }
}

private struct APIErrorResponse: Decodable {
    let detail: JSONValue?

    var message: String? {
        detail?.displayString
    }
}
