import SwiftUI
import UIKit

struct RepresentativeImageView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @State private var loadedImage: UIImage?
    @State private var isLoading = false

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
                Group {
                    if let loadedImage {
                        fittedImage(Image(uiImage: loadedImage))
                    } else if isLoading {
                        ProgressView()
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        placeholder(title: "Image unavailable", systemImage: "photo.badge.exclamationmark")
                    }
                }
                .task(id: imageURL) {
                    await loadImage(from: imageURL)
                }
            } else {
                placeholder(title: "No sample photo", systemImage: "photo.on.rectangle.angled")
            }
        } else {
            placeholder(title: "No sample photo", systemImage: "photo.on.rectangle.angled")
        }
    }

    private func loadImage(from url: URL) async {
        loadedImage = nil
        isLoading = true
        defer { isLoading = false }
        do {
            loadedImage = try await environment.imageLoader.image(from: url)
        } catch is CancellationError {
            return
        } catch {
            loadedImage = nil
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
