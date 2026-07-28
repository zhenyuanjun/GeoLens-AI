import Foundation

enum ImageStorageError: LocalizedError {
    case applicationSupportUnavailable
    case missingImageFile(URL)
    case imageTooLarge(byteCount: Int)
    case unsupportedImageType(String)

    var errorDescription: String? {
        switch self {
        case .applicationSupportUnavailable:
            return "Application Support storage is unavailable."
        case .missingImageFile(let url):
            return "Stored image file is missing at \(url.lastPathComponent)."
        case .imageTooLarge:
            return "The image exceeds the supported size."
        case .unsupportedImageType:
            return "The image format is not supported."
        }
    }
}

struct ImageStorageService {
    static let maximumImageByteCount = 15 * 1_024 * 1_024

    private let fileManager: FileManager
    private let rootDirectoryOverride: URL?

    init(fileManager: FileManager = .default, rootDirectory: URL? = nil) {
        self.fileManager = fileManager
        self.rootDirectoryOverride = rootDirectory
    }

    func capturesDirectory() throws -> URL {
        if let rootDirectoryOverride {
            return rootDirectoryOverride
        }

        guard let applicationSupportURL = fileManager.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first else {
            throw ImageStorageError.applicationSupportUnavailable
        }

        return applicationSupportURL
            .appendingPathComponent("GeoLensAI", isDirectory: true)
            .appendingPathComponent("Captures", isDirectory: true)
    }

    func save(_ capturedImage: CapturedImage, metadata: CaptureMetadata) throws -> StoredCapturedImage {
        guard capturedImage.imageData.count <= Self.maximumImageByteCount else {
            throw ImageStorageError.imageTooLarge(byteCount: capturedImage.imageData.count)
        }

        guard Self.isSupportedImageType(capturedImage.imageUTType) else {
            throw ImageStorageError.unsupportedImageType(capturedImage.imageUTType)
        }

        let directory = try capturesDirectory()
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)

        let fileExtension = fileExtension(for: capturedImage.imageUTType)
        let filename = "\(capturedImage.id.uuidString).\(fileExtension)"
        let imageURL = directory.appendingPathComponent(filename, isDirectory: false)

        try capturedImage.imageData.write(to: imageURL, options: [.atomic])

        let storedImage = StoredCapturedImage(
            id: capturedImage.id,
            localURL: imageURL,
            filename: filename,
            byteCount: capturedImage.imageData.count,
            imageUTType: capturedImage.imageUTType,
            source: capturedImage.source,
            pixelWidth: capturedImage.pixelWidth,
            pixelHeight: capturedImage.pixelHeight,
            captureMetadata: metadata,
            createdAt: Date()
        )

        try writeMetadata(storedImage, in: directory)
        return storedImage
    }

    func fileExists(for storedImage: StoredCapturedImage) -> Bool {
        fileManager.fileExists(atPath: storedImage.localURL.path)
    }

    func loadStoredImage(id: UUID) throws -> StoredCapturedImage {
        let directory = try capturesDirectory()
        let metadataURL = metadataURL(for: id, in: directory)
        let data = try Data(contentsOf: metadataURL)
        let storedImage = try JSONDecoder.geolensImageStorage.decode(StoredCapturedImage.self, from: data)

        guard fileManager.fileExists(atPath: storedImage.localURL.path) else {
            throw ImageStorageError.missingImageFile(storedImage.localURL)
        }

        return storedImage
    }

    private func writeMetadata(_ storedImage: StoredCapturedImage, in directory: URL) throws {
        let metadataURL = metadataURL(for: storedImage.id, in: directory)
        let data = try JSONEncoder.geolensImageStorage.encode(storedImage)
        try data.write(to: metadataURL, options: [.atomic])
    }

    private func metadataURL(for id: UUID, in directory: URL) -> URL {
        directory.appendingPathComponent("\(id.uuidString).json", isDirectory: false)
    }

    private func fileExtension(for utType: String) -> String {
        let normalizedType = utType.lowercased()

        if normalizedType.contains("heic") || normalizedType.contains("heif") {
            return "heic"
        }

        if normalizedType.contains("png") {
            return "png"
        }

        return "jpg"
    }

    private static func isSupportedImageType(_ utType: String) -> Bool {
        let normalizedType = utType.lowercased()
        return normalizedType.contains("jpeg")
            || normalizedType.contains("jpg")
            || normalizedType.contains("png")
            || normalizedType.contains("heic")
            || normalizedType.contains("heif")
    }
}

private extension JSONEncoder {
    static var geolensImageStorage: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }
}

private extension JSONDecoder {
    static var geolensImageStorage: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
