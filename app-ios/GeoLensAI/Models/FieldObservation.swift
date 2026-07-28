import Foundation

struct FieldObservation: Codable, Identifiable, Equatable, Hashable {
    let observationID: UUID
    var sampleID: UUID?
    let imageID: UUID
    let captureMode: CaptureMode

    var weatheringLevel: String?
    var moisture: String?
    var surfaceCondition: String?

    var texture: String?
    var grainVisibility: String?
    var grainSize: String?
    var sorting: String?
    var roundness: String?

    var dominantColors: [String]
    var reflectiveParticles: Bool?
    var fracturesVisible: Bool?
    var veinsVisible: Bool?
    var crystalBoundariesVisible: Bool?

    // Optional so reports saved before reasoning v1 continue to decode.
    var keyObservations: [String]? = nil
    var geologicalReasoning: [String]? = nil
    var aiInterpretation: [String]? = nil
    var supportingEvidence: [String]? = nil
    var limitations: [String]? = nil
    var alternativeHypotheses: [FieldAlternativeHypothesis]? = nil
    var confidenceBreakdown: FieldConfidenceBreakdown? = nil
    var recommendedNextSteps: [String]? = nil

    var humanNotes: String
    var aiSummary: String?
    var confidence: Double?

    var recommendedAction: String?
    var shouldKeepSample: Bool?

    var observer: String
    let createdAt: Date
    var updatedAt: Date

    var id: UUID {
        observationID
    }

    static func initial(
        for storedImage: StoredCapturedImage,
        observer: String = "Field user",
        createdAt: Date = Date()
    ) -> FieldObservation {
        FieldObservation(
            observationID: UUID(),
            sampleID: nil,
            imageID: storedImage.id,
            captureMode: storedImage.captureMetadata.captureMode,
            weatheringLevel: nil,
            moisture: nil,
            surfaceCondition: nil,
            texture: nil,
            grainVisibility: nil,
            grainSize: nil,
            sorting: nil,
            roundness: nil,
            dominantColors: [],
            reflectiveParticles: nil,
            fracturesVisible: nil,
            veinsVisible: nil,
            crystalBoundariesVisible: nil,
            keyObservations: [],
            geologicalReasoning: [],
            aiInterpretation: [],
            supportingEvidence: [],
            limitations: [],
            alternativeHypotheses: [],
            confidenceBreakdown: nil,
            recommendedNextSteps: [],
            humanNotes: "",
            aiSummary: nil,
            confidence: nil,
            recommendedAction: nil,
            shouldKeepSample: nil,
            observer: observer,
            createdAt: createdAt,
            updatedAt: createdAt
        )
    }

    func applyingAIAnalysis(_ analysis: AIAnalysisResult, updatedAt: Date = Date()) -> FieldObservation {
        var observation = self
        observation.aiSummary = analysis.summary
        observation.confidence = analysis.confidence
        observation.recommendedAction = analysis.recommendation
        observation.shouldKeepSample = analysis.shouldSave
        observation.updatedAt = updatedAt
        return observation
    }

    func updatingHumanNotes(_ notes: String, updatedAt: Date = Date()) -> FieldObservation {
        var observation = self
        observation.humanNotes = notes
        observation.updatedAt = updatedAt
        return observation
    }

    func linked(to sampleID: UUID, updatedAt: Date = Date()) -> FieldObservation {
        var observation = self
        observation.sampleID = sampleID
        observation.updatedAt = updatedAt
        return observation
    }
}

struct FieldAlternativeHypothesis: Codable, Equatable, Hashable {
    let name: String
    let explanation: String
}

struct FieldConfidenceBreakdown: Codable, Equatable, Hashable {
    let observationConfidence: Double?
    let interpretationConfidence: Double?
    let mineralIdentificationConfidence: Double?
    let economicAssessmentConfidence: Double?
}

struct StoredCapturedImageReference: Codable, Equatable {
    let id: UUID
    let localURL: URL
    let filename: String
    let byteCount: Int
    let imageUTType: String
    let source: String
    let pixelWidth: Int?
    let pixelHeight: Int?
    let createdAt: Date

    init(storedImage: StoredCapturedImage) {
        self.id = storedImage.id
        self.localURL = storedImage.localURL
        self.filename = storedImage.filename
        self.byteCount = storedImage.byteCount
        self.imageUTType = storedImage.imageUTType
        self.source = storedImage.source
        self.pixelWidth = storedImage.pixelWidth
        self.pixelHeight = storedImage.pixelHeight
        self.createdAt = storedImage.createdAt
    }
}

struct FieldObservationExport: Codable, Equatable {
    let fieldObservation: FieldObservation
    let captureMetadata: CaptureMetadata
    let storedImage: StoredCapturedImageReference
    let exportedAt: Date
}
