import Foundation

@MainActor
final class SaveSampleSubmissionViewModel: ObservableObject {
    enum State: Equatable {
        case idle
        case submitting
        case succeeded(SamplePersistenceResult)
        case failed(AppFailure)
    }

    @Published private(set) var state: State = .idle

    var createdSample: SampleDTO? {
        if case .succeeded(let result) = state {
            return result.sample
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
            let linkedScan = draftStore.draft.linkedScanSession
            let persistenceRequest = SamplePersistenceRequest(
                sample: request,
                storedImage: linkedScan?.storedImage,
                analysis: linkedScan?.aiAnalysisResult,
                fieldObservation: linkedScan?.fieldObservation
            )
            let result = try await repository.saveSample(persistenceRequest)
            state = .succeeded(result)
        } catch {
            let failure = AppFailure.presenting(error, context: .save)
            draftStore.markSubmissionFailed(failure)
            state = .failed(failure)
        }
    }

    func reset() {
        state = .idle
    }

}
