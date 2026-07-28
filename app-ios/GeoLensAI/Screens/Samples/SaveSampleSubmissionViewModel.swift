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
        debugSubmission("submit() entered")
        state = .submitting

        do {
            let request = try draftStore.sampleCreateRequestForSubmission()
            debugSubmission("Prepared sample \(request.sampleNumber); calling repository.saveSample() (remote flow begins with POST /samples)")
            let linkedScan = draftStore.draft.linkedScanSession
            let persistenceRequest = SamplePersistenceRequest(
                sample: request,
                storedImage: linkedScan?.storedImage,
                analysis: linkedScan?.aiAnalysisResult,
                fieldObservation: linkedScan?.fieldObservation
            )
            let result = try await repository.saveSample(persistenceRequest)
            state = .succeeded(result)
            debugSubmission("Repository save succeeded for sample \(result.sample.id.uuidString)")
        } catch {
            let failure = AppFailure.presenting(error, context: .save)
            draftStore.markSubmissionFailed(failure)
            state = .failed(failure)
            debugSubmission("Submission failed safely: \(failure.kind)")
        }
    }

    func reset() {
        state = .idle
    }

    private func debugSubmission(_ message: String) {
        #if DEBUG
        print("[GeoLensAI][SaveSampleSubmission] \(message)")
        #endif
    }
}
