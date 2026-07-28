import SwiftUI
import UIKit

struct RepresentativeImageView: View {
    @EnvironmentObject private var environment: AppEnvironment

    let image: RepresentativeImage?
    let height: CGFloat
    var preferThumbnail = false
    var cornerRadius: CGFloat = 12
    var contentMode: ContentMode = .fill

    var body: some View {
        imageContent
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background(Color(.tertiarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius)
                    .strokeBorder(Color.primary.opacity(0.06))
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(image?.accessibilityLabel ?? "No sample photo")
    }

    @ViewBuilder
    private var imageContent: some View {
        if let image,
           let imageURL = image.resolvedURL(
               preferThumbnail: preferThumbnail,
               relativeTo: environment.configuration.backendBaseURL
           ) {
            if imageURL.isFileURL {
                if let localImage = UIImage(contentsOfFile: imageURL.path) {
                    fittedImage(Image(uiImage: localImage))
                } else {
                    placeholder(title: "Image unavailable", systemImage: "photo.badge.exclamationmark")
                }
            } else if let scheme = imageURL.scheme?.lowercased(),
                      scheme == "http" || scheme == "https" {
                AsyncImage(url: imageURL) { phase in
                    switch phase {
                    case .empty:
                        ProgressView()
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    case .success(let loadedImage):
                        fittedImage(loadedImage)
                    case .failure:
                        placeholder(title: "Image unavailable", systemImage: "photo.badge.exclamationmark")
                    @unknown default:
                        placeholder(title: "Image unavailable", systemImage: "photo.badge.exclamationmark")
                    }
                }
            } else {
                placeholder(title: "No sample photo", systemImage: "photo.on.rectangle.angled")
            }
        } else {
            placeholder(title: "No sample photo", systemImage: "photo.on.rectangle.angled")
        }
    }

    @ViewBuilder
    private func fittedImage(_ image: Image) -> some View {
        switch contentMode {
        case .fit:
            image
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .fill:
            image
                .resizable()
                .scaledToFill()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
        }
    }

    private func placeholder(title: String, systemImage: String) -> some View {
        ZStack {
            LinearGradient(
                colors: [Color.teal.opacity(0.08), Color.secondary.opacity(0.08)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            VStack(spacing: 6) {
                Image(systemName: systemImage)
                    .font(.title3)
                Text(title)
                    .font(.caption2.weight(.medium))
            }
            .foregroundStyle(.secondary)
        }
    }
}
