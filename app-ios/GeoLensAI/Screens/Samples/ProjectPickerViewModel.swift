import Foundation

@MainActor
final class ProjectPickerViewModel: ObservableObject {
    enum State: Equatable {
        case idle
        case loading
        case loaded([ProjectDTO])
        case empty
        case failed(String)
    }

    @Published private(set) var state: State = .idle

    var projects: [ProjectDTO] {
        if case .loaded(let projects) = state {
            return projects
        }

        return []
    }

    func loadProjects(repository: any GeoLensRepository) async {
        state = .loading

        do {
            let projects = try await repository.listProjects()
            state = projects.isEmpty ? .empty : .loaded(projects)
        } catch {
            state = .failed(error.localizedDescription)
        }
    }
}
