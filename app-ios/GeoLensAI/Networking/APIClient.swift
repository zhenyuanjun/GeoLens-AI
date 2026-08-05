import Foundation

protocol APIIdentityProviding: AnyObject {
    func identityHeaders() -> [String: String]
}

struct EmptyResponse: Decodable, Equatable {}

struct MultipartFormPart {
    let name: String
    let filename: String?
    let contentType: String?
    let data: Data

    static func field(name: String, value: String) -> MultipartFormPart {
        MultipartFormPart(
            name: name,
            filename: nil,
            contentType: nil,
            data: Data(value.utf8)
        )
    }

    static func file(name: String, filename: String, contentType: String, data: Data) -> MultipartFormPart {
        MultipartFormPart(
            name: name,
            filename: filename,
            contentType: contentType,
            data: data
        )
    }
}

final class APIClient {
    private let baseURL: URL
    private let urlSession: URLSession
    private let decoder: JSONDecoder
    private let encoder: JSONEncoder
    private weak var identityProvider: APIIdentityProviding?

    init(
        baseURL: URL,
        identityProvider: APIIdentityProviding? = nil,
        urlSession: URLSession = .shared,
        decoder: JSONDecoder = JSONCoding.decoder,
        encoder: JSONEncoder = JSONCoding.encoder
    ) {
        self.baseURL = baseURL
        self.identityProvider = identityProvider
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
            return try await send(endpoint, bodyData: bodyData, contentType: "application/json", responseType: responseType)
        } catch let error as APIError {
            throw error
        } catch {
            throw APIError.encodingFailed
        }
    }

    func sendMultipart<Response: Decodable>(
        _ endpoint: APIEndpoint,
        parts: [MultipartFormPart],
        responseType: Response.Type = Response.self
    ) async throws -> Response {
        let boundary = "Boundary-\(UUID().uuidString)"
        let bodyData = makeMultipartBody(parts: parts, boundary: boundary)
        return try await send(
            endpoint,
            bodyData: bodyData,
            contentType: "multipart/form-data; boundary=\(boundary)",
            responseType: responseType
        )
    }

    func fetchImageData(from url: URL) async throws -> Data {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 30
        request.setValue("image/*", forHTTPHeaderField: "Accept")
        for (name, value) in identityProvider?.identityHeaders() ?? [:] {
            request.setValue(value, forHTTPHeaderField: name)
        }

        let (data, response) = try await urlSession.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            throw APIError.requestFailed(statusCode: httpResponse.statusCode, message: nil)
        }
        return data
    }

    private func send<Response: Decodable>(
        _ endpoint: APIEndpoint,
        bodyData: Data?,
        contentType: String? = nil,
        responseType: Response.Type
    ) async throws -> Response {
        let request = try makeRequest(endpoint, bodyData: bodyData, contentType: contentType)
        print("[GeoLensAI][Network] request created method=\(request.httpMethod ?? "?") url=\(request.url?.absoluteString ?? "<nil>")")
        let data: Data
        let response: URLResponse

        do {
            print("[GeoLensAI][Network] request started url=\(request.url?.absoluteString ?? "<nil>")")
            (data, response) = try await urlSession.data(for: request)
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError {
            print("[GeoLensAI][Network] transport error url=\(request.url?.absoluteString ?? "<nil>") code=\(error.code.rawValue)")
            if error.code == .cancelled, Task.isCancelled {
                throw CancellationError()
            }
            throw APIError.transport(error.code.rawValue)
        } catch {
            print("[GeoLensAI][Network] transport error url=\(request.url?.absoluteString ?? "<nil>")")
            throw APIError.transport(nil)
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }

        print("[GeoLensAI][Network] response received status=\(httpResponse.statusCode) url=\(request.url?.absoluteString ?? "<nil>")")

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
            print("[GeoLensAI][Network] decoding error status=\(httpResponse.statusCode) url=\(request.url?.absoluteString ?? "<nil>")")
            throw APIError.decodingFailed
        }
    }

    private func makeRequest(_ endpoint: APIEndpoint, bodyData: Data?, contentType: String?) throws -> URLRequest {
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
        request.timeoutInterval = endpoint.timeoutInterval
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        for (name, value) in identityProvider?.identityHeaders() ?? [:] {
            request.setValue(value, forHTTPHeaderField: name)
        }

        if let bodyData {
            request.httpBody = bodyData
            request.setValue(contentType ?? "application/json", forHTTPHeaderField: "Content-Type")
        }

        return request
    }

    private func makeMultipartBody(parts: [MultipartFormPart], boundary: String) -> Data {
        var body = Data()

        for part in parts {
            body.append(Data("--\(boundary)\r\n".utf8))
            var disposition = "Content-Disposition: form-data; name=\"\(part.name)\""
            if let filename = part.filename {
                disposition += "; filename=\"\(filename)\""
            }
            body.append(Data("\(disposition)\r\n".utf8))
            if let contentType = part.contentType {
                body.append(Data("Content-Type: \(contentType)\r\n".utf8))
            }
            body.append(Data("\r\n".utf8))
            body.append(part.data)
            body.append(Data("\r\n".utf8))
        }

        body.append(Data("--\(boundary)--\r\n".utf8))
        return body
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
