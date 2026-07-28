import Foundation

/// A lightweight reference to the existing primary sample image.
///
/// The reference never owns or copies image data. It points to either the
/// locally persisted capture or the first photo already stored for a sample.
struct RepresentativeImage: Hashable {
    let imageReference: String
    let thumbnailReference: String?
    let accessibilityLabel: String

    init(storedImage: StoredCapturedImage) {
        imageReference = storedImage.localURL.absoluteString
        thumbnailReference = nil
        accessibilityLabel = "Original \(storedImage.captureMetadata.captureMode.title.lowercased()) field image"
    }

    init(photo: SamplePhotoDTO) {
        imageReference = photo.imageURL
        thumbnailReference = photo.thumbnailURL
        accessibilityLabel = "Primary \(photo.photoType.lowercased()) field image"
    }

    func resolvedURL(preferThumbnail: Bool, relativeTo baseURL: URL) -> URL? {
        let references = preferThumbnail
            ? [thumbnailReference, imageReference]
            : [imageReference, thumbnailReference]

        guard let reference = references
            .compactMap({ $0?.trimmingCharacters(in: .whitespacesAndNewlines) })
            .first(where: { !$0.isEmpty }),
              let url = URL(string: reference) else {
            return nil
        }

        if url.scheme != nil {
            return url
        }

        return URL(string: reference, relativeTo: baseURL)?.absoluteURL
    }
}

extension Collection where Element == SamplePhotoDTO {
    /// The repository defines its first returned photo as the primary cover.
    var representativeImage: RepresentativeImage? {
        first.map(RepresentativeImage.init(photo:))
    }
}
