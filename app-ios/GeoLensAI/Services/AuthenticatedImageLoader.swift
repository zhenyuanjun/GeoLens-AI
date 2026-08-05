import Foundation
import Combine
import UIKit

@MainActor
final class AuthenticatedImageLoader: ObservableObject {
    private let apiClient: APIClient
    private let cache = NSCache<NSURL, UIImage>()

    init(apiClient: APIClient) {
        self.apiClient = apiClient
        cache.countLimit = 100
    }

    func image(from url: URL) async throws -> UIImage {
        if let cached = cache.object(forKey: url as NSURL) {
            return cached
        }

        let data = try await apiClient.fetchImageData(from: url)
        guard let image = UIImage(data: data) else {
            throw APIError.decodingFailed
        }
        cache.setObject(image, forKey: url as NSURL)
        return image
    }
}
