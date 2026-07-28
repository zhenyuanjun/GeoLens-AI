import Foundation

@MainActor
final class SamplesListViewModel: ObservableObject {
    enum State: Equatable {
        case idle
        case loading
        case loaded([SamplePreview])
        case empty
        case failed(AppFailure)
    }

    @Published private(set) var state: State = .idle
    @Published private(set) var deletingSampleID: UUID?
    @Published private(set) var deleteFailure: AppFailure?
    @Published private(set) var refreshFailure: AppFailure?

    private var cachedSamples: [SamplePreview] = []

    var isDeleting: Bool {
        deletingSampleID != nil
    }

    func loadSamples(repository: any GeoLensRepository) async {
        guard !isDeleting else {
            return
        }

        refreshFailure = nil
        if cachedSamples.isEmpty {
            state = .loading
        }

        do {
            let samples = try await repository.listSamples(projectID: nil)
            var previews: [SamplePreview] = []
            var partialFailure: AppFailure?

            for sample in samples {
                var preview = SamplePreview(dto: sample)
                do {
                    let photos = try await repository.samplePhotos(sampleID: sample.id)
                    preview = preview.applying(representativeImage: photos.representativeImage)
                } catch {
                    partialFailure = partialFailure
                        ?? AppFailure.presenting(error, context: .loading)
                }
                previews.append(preview)
            }

            cachedSamples = previews
            state = previews.isEmpty ? .empty : .loaded(previews)
            refreshFailure = partialFailure
        } catch is CancellationError {
            if cachedSamples.isEmpty {
                state = .idle
            } else {
                state = .loaded(cachedSamples)
            }
        } catch {
            let failure = AppFailure.presenting(error, context: .loading)
            if cachedSamples.isEmpty {
                state = .failed(failure)
            } else {
                state = .loaded(cachedSamples)
                refreshFailure = failure
            }
        }
    }

    func deleteSample(id: UUID, repository: any GeoLensRepository) async {
        guard deletingSampleID == nil else {
            return
        }

        deletingSampleID = id
        deleteFailure = nil

        do {
            try await repository.deleteSample(id: id)
            removeSample(id: id)
        } catch {
            deleteFailure = AppFailure.presenting(error, context: .delete)
        }

        deletingSampleID = nil
    }

    func dismissDeleteError() {
        deleteFailure = nil
    }

    private func removeSample(id: UUID) {
        guard case .loaded(let samples) = state else {
            return
        }

        let remainingSamples = samples.filter { $0.id != id }
        cachedSamples = remainingSamples
        state = remainingSamples.isEmpty ? .empty : .loaded(remainingSamples)
    }
}
