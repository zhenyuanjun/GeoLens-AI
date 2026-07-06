import Foundation

@MainActor
final class SaveSampleSubmissionViewModel: ObservableObject {
    enum State: Equatable {
        case idle
        case submitting
        case succeeded(SampleDTO)
        case failed(String)
    }

    @Published private(set) var state: State = .idle

    var createdSample: SampleDTO? {
        if case .succeeded(let sample) = state {
            return sample
        }

        return nil
    }

    func submit(
        draftStore: SaveSampleDraftStore,
        repository: any GeoLensRepository
    ) async {
        state = .submitting

        do {
            let request = try draftStore.sampleCreateRequestForSubmission()
            let sample = try await repository.createSample(request)
            state = .succeeded(sample)
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    func reset() {
        state = .idle
    }
}
