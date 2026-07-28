import Foundation

struct SampleDetailData: Equatable {
    let sample: SamplePreview
    let photos: [SamplePhotoDTO]
    let observation: FieldObservation?
    let aiResults: [AIResultDTO]
    let labResults: [LabResultDTO]
    let reports: [ReportDTO]

    var hasRelatedRecords: Bool {
        !photos.isEmpty || observation != nil || !aiResults.isEmpty || !labResults.isEmpty || !reports.isEmpty
    }

    init(
        sampleDTO: SampleDTO,
        photos: [SamplePhotoDTO],
        observation: FieldObservation?,
        aiResults: [AIResultDTO],
        labResults: [LabResultDTO],
        reports: [ReportDTO],
        fallback: SamplePreview
    ) {
        let representativeImage = photos.representativeImage ?? fallback.representativeImage
        let orderedPhotos = photos.sorted(by: { $0.createdAt > $1.createdAt })
        var displaySample = SamplePreview(dto: sampleDTO, fallback: fallback)
        if let latestAIResult = aiResults.sorted(by: { $0.createdAt > $1.createdAt }).first {
            displaySample = displaySample.applying(aiResult: latestAIResult)
        }
        displaySample = displaySample.applying(
            representativeImage: representativeImage
        )

        self.sample = displaySample
        self.photos = orderedPhotos
        self.observation = observation
        self.aiResults = aiResults.sorted(by: { $0.createdAt > $1.createdAt })
        self.labResults = labResults.sorted(by: { $0.createdAt > $1.createdAt })
        self.reports = reports.sorted(by: { $0.createdAt > $1.createdAt })
    }

    private init(sample: SamplePreview) {
        self.sample = sample
        self.photos = []
        self.observation = nil
        self.aiResults = []
        self.labResults = []
        self.reports = []
    }

    static func fallback(for sample: SamplePreview) -> SampleDetailData {
        SampleDetailData(sample: sample)
    }
}

@MainActor
final class SampleDetailViewModel: ObservableObject {
    enum State: Equatable {
        case idle
        case loading
        case loaded(SampleDetailData)
        case empty(SampleDetailData)
        case failed(AppFailure)
    }

    @Published private(set) var state: State = .idle

    private let initialSample: SamplePreview
    private var cachedDetail: SampleDetailData?

    init(initialSample: SamplePreview) {
        self.initialSample = initialSample
    }

    var detail: SampleDetailData {
        if case .loaded(let detail) = state {
            return detail
        }

        if case .empty(let detail) = state {
            return detail
        }

        return cachedDetail ?? .fallback(for: initialSample)
    }

    func load(repository: any GeoLensRepository, observationStore: FieldObservationStore) async {
        state = .loading

        do {
            try? observationStore.loadAll()

            async let sampleDTO = repository.getSample(sampleID: initialSample.id)
            async let photos = repository.samplePhotos(sampleID: initialSample.id)
            async let aiResults = repository.listAIResults(sampleID: initialSample.id)
            async let labResults = repository.labResults(sampleID: initialSample.id)
            async let reports = repository.listReports(sampleID: initialSample.id)

            let (loadedSample, loadedPhotos, loadedAIResults, loadedLabResults, loadedReports) = try await (
                sampleDTO,
                photos,
                aiResults,
                labResults,
                reports
            )
            let persistedObservation = loadedAIResults
                .sorted(by: { $0.createdAt > $1.createdAt })
                .compactMap(\.fieldObservation)
                .first
            let observation = observationStore.observations(sampleID: loadedSample.id).first
                ?? persistedObservation

            let detail = SampleDetailData(
                sampleDTO: loadedSample,
                photos: loadedPhotos,
                observation: observation,
                aiResults: loadedAIResults,
                labResults: loadedLabResults,
                reports: loadedReports,
                fallback: initialSample
            )

            cachedDetail = detail
            state = detail.hasRelatedRecords ? .loaded(detail) : .empty(detail)
        } catch is CancellationError {
            state = .idle
        } catch {
            state = .failed(
                AppFailure.presenting(error, context: .loading)
            )
        }
    }
}
