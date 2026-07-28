import Foundation

enum CapturedImageSource: String {
    case photoLibrary = "Photo Library"
}

struct CapturedImage: Identifiable, Equatable {
    let id: UUID
    let capturedAt: Date
    let imageData: Data
    let imageUTType: String
    let source: String
    let pixelWidth: Int?
    let pixelHeight: Int?

    init(
        id: UUID = UUID(),
        capturedAt: Date = Date(),
        imageData: Data,
        imageUTType: String,
        source: String,
        pixelWidth: Int? = nil,
        pixelHeight: Int? = nil
    ) {
        self.id = id
        self.capturedAt = capturedAt
        self.imageData = imageData
        self.imageUTType = imageUTType
        self.source = source
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
    }
}
