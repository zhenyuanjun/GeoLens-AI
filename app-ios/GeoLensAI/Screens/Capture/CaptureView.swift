import SwiftUI

struct CaptureView: View {
    let sample: SamplePreview
    @State private var showCaptured = false

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                PageHeader(
                    title: "Capture",
                    subtitle: "Sample \(sample.sampleNumber)",
                    systemImage: "camera.viewfinder"
                )

                VStack(spacing: 16) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 18)
                            .fill(.black.gradient)
                            .aspectRatio(3 / 4, contentMode: .fit)

                        VStack(spacing: 14) {
                            Image(systemName: "viewfinder")
                                .font(.system(size: 54, weight: .light))
                                .foregroundStyle(.white.opacity(0.8))

                            Text("Camera Placeholder")
                                .font(.headline)
                                .foregroundStyle(.white)

                            Text("Microscope and iPhone capture will connect here.")
                                .font(.subheadline)
                                .foregroundStyle(.white.opacity(0.7))
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 32)
                        }
                    }

                    HStack(spacing: 12) {
                        CaptureControl(title: "50X", systemImage: "scope")
                        CaptureControl(title: "LED", systemImage: "lightbulb")
                        CaptureControl(title: "Macro", systemImage: "camera.macro")
                    }

                    PrimaryButton(title: "Capture Frame", systemImage: "camera") {
                        showCaptured = true
                    }

                    NavigationLink {
                        AIResultView(sample: sample)
                    } label: {
                        Label("Review AI result", systemImage: "sparkles")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                    }
                    .buttonStyle(.bordered)
                    .tint(.indigo)
                }
                .padding(.horizontal)
            }
            .padding(.bottom, 24)
        }
        .background(Color(.systemGroupedBackground))
        .navigationBarTitleDisplayMode(.inline)
        .alert("Frame captured", isPresented: $showCaptured) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("This scaffold stores no camera image yet.")
        }
    }
}

private struct CaptureControl: View {
    let title: String
    let systemImage: String

    var body: some View {
        Label(title, systemImage: systemImage)
            .font(.caption.weight(.semibold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(Color(.secondarySystemBackground), in: Capsule())
    }
}
