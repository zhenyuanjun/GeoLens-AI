import Foundation

@MainActor
final class ReportPreviewViewModel: ObservableObject {
    enum State: Equatable {
        case idle
        case loading
        case loaded([ReportDTO])
        case empty
        case failed(AppFailure)
    }

    @Published private(set) var state: State = .idle

    private let sampleID: UUID

    init(sampleID: UUID) {
        self.sampleID = sampleID
    }

    var latestReport: ReportDTO? {
        guard case .loaded(let reports) = state else {
            return nil
        }

        return reports.sorted(by: { $0.createdAt > $1.createdAt }).first
    }

    func load(repository: any GeoLensRepository) async {
        state = .loading

        do {
            let reports = try await repository.listReports(sampleID: sampleID)
            let sortedReports = reports.sorted(by: { $0.createdAt > $1.createdAt })

            state = sortedReports.isEmpty ? .empty : .loaded(sortedReports)
        } catch is CancellationError {
            state = .idle
        } catch {
            state = .failed(
                AppFailure.presenting(error, context: .reports)
            )
        }
    }
}
