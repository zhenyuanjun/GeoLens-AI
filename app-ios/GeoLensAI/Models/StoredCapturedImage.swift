import Foundation

struct StoredCapturedImage: Codable, Identifiable, Equatable {
    let id: UUID
    let localURL: URL
    let filename: String
    let byteCount: Int
    let imageUTType: String
    let source: String
    let pixelWidth: Int?
    let pixelHeight: Int?
    let captureMetadata: CaptureMetadata
    let createdAt: Date
}
