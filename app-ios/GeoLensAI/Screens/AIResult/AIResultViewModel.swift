import Foundation

@MainActor
final class AIResultViewModel: ObservableObject {
    enum State: Equatable {
        case idle
        case loading
        case loaded([AIResultDTO])
        case empty
        case failed(AppFailure)
    }

    @Published private(set) var state: State = .idle

    private let sampleID: UUID

    init(sampleID: UUID) {
        self.sampleID = sampleID
    }

    var latestResult: AIResultDTO? {
        guard case .loaded(let results) = state else {
            return nil
        }

        return results.sorted(by: { $0.createdAt > $1.createdAt }).first
    }

    func load(repository: any GeoLensRepository) async {
        state = .loading

        do {
            let results = try await repository.listAIResults(sampleID: sampleID)
            let sortedResults = results.sorted(by: { $0.createdAt > $1.createdAt })

            state = sortedResults.isEmpty ? .empty : .loaded(sortedResults)
        } catch is CancellationError {
            state = .idle
        } catch {
            state = .failed(
                AppFailure.presenting(error, context: .analysis)
            )
        }
    }
}
