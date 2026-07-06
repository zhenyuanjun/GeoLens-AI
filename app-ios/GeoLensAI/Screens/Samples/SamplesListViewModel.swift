import Foundation

@MainActor
final class SamplesListViewModel: ObservableObject {
    enum State: Equatable {
        case idle
        case loading
        case loaded([SamplePreview])
        case empty
        case failed(String)
    }

    @Published private(set) var state: State = .idle

    func loadSamples(repository: any GeoLensRepository) async {
        state = .loading

        do {
            let samples = try await repository.listSamples(projectID: nil)
            let previews = samples.map { SamplePreview(dto: $0) }
            state = previews.isEmpty ? .empty : .loaded(previews)
        } catch {
            state = .failed(error.localizedDescription)
        }
    }
}
