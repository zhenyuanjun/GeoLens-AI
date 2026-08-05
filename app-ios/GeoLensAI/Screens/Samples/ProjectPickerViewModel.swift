import Foundation

@MainActor
final class ProjectPickerViewModel: ObservableObject {
    enum State: Equatable {
        case idle
        case loading
        case loaded([ProjectDTO])
        case empty
        case failed(AppFailure)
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
        } catch is CancellationError {
            state = .idle
        } catch {
            state = .failed(
                AppFailure.presenting(error, context: .loading)
            )
        }
    }

    func createProject(
        name: String,
        description: String?,
        locationText: String?,
        userID: UUID,
        repository: any GeoLensRepository
    ) async throws -> ProjectDTO {
        let project = try await repository.createProject(
            ProjectCreateRequestDTO(
                userID: userID,
                name: name,
                description: description,
                locationText: locationText
            )
        )
        state = .loaded([project] + projects)
        return project
    }
}
