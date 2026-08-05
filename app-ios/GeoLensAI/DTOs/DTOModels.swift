import Foundation

struct ProjectDTO: Codable, Identifiable, Equatable {
    let id: UUID
    let userID: UUID
    let name: String
    let description: String?
    let locationText: String?
    let createdAt: Date
    let updatedAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case userID = "user_id"
        case name
        case description
        case locationText = "location_text"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }
}

struct ProjectCreateRequestDTO: Encodable {
    let userID: UUID
    let name: String
    let description: String?
    let locationText: String?

    enum CodingKeys: String, CodingKey {
        case userID = "user_id"
        case name
        case description
        case locationText = "location_text"
    }
}

struct SampleDTO: Codable, Identifiable, Equatable {
    let id: UUID
    let projectID: UUID
    let sampleNumber: String
    let sampleType: String?
    let mineName: String?
    let collectorName: String?
    let latitude: Decimal?
    let longitude: Decimal?
    let gpsAccuracyM: Decimal?
    let depthFrom: Decimal?
    let depthTo: Decimal?
    let notes: String?
    let status: String
    let createdAt: Date
    let updatedAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case projectID = "project_id"
        case sampleNumber = "sample_number"
        case sampleType = "sample_type"
        case mineName = "mine_name"
        case collectorName = "collector_name"
        case latitude
        case longitude
        case gpsAccuracyM = "gps_accuracy_m"
        case depthFrom = "depth_from"
        case depthTo = "depth_to"
        case notes
        case status
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }
}

struct SampleCreateRequestDTO: Codable, Equatable {
    let projectID: UUID
    let sampleNumber: String
    let sampleType: String?
    let mineName: String?
    let collectorName: String?
    let latitude: Decimal?
    let longitude: Decimal?
    let gpsAccuracyM: Decimal?
    let depthFrom: Decimal?
    let depthTo: Decimal?
    let notes: String?
    let status: String

    enum CodingKeys: String, CodingKey {
        case projectID = "project_id"
        case sampleNumber = "sample_number"
        case sampleType = "sample_type"
        case mineName = "mine_name"
        case collectorName = "collector_name"
        case latitude
        case longitude
        case gpsAccuracyM = "gps_accuracy_m"
        case depthFrom = "depth_from"
        case depthTo = "depth_to"
        case notes
        case status
    }
}

struct SamplePhotoDTO: Codable, Identifiable, Equatable {
    let id: UUID
    let sampleID: UUID
    let imageURL: String
    let thumbnailURL: String?
    let photoType: String
    let magnification: String?
    let lightingType: String?
    let captureDevice: String?
    let notes: String?
    let capturedAt: Date
    let createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case sampleID = "sample_id"
        case imageURL = "image_url"
        case thumbnailURL = "thumbnail_url"
        case photoType = "photo_type"
        case magnification
        case lightingType = "lighting_type"
        case captureDevice = "capture_device"
        case notes
        case capturedAt = "captured_at"
        case createdAt = "created_at"
    }
}

struct AIResultDTO: Codable, Identifiable, Equatable {
    let id: UUID
    let sampleID: UUID
    let modelName: String
    let modelVersion: String
    let mineralsJSON: [String: JSONValue]
    let textureDescription: String?
    let grainSizeBand: String?
    let evidenceNotes: String?
    let recommendation: String?
    let economicPotential: String?
    let confidenceScore: Decimal?
    let summary: String?
    let shouldSave: Bool?
    let reason: String?
    let analyzedAt: Date?
    let fieldObservation: FieldObservation?
    let createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case sampleID = "sample_id"
        case modelName = "model_name"
        case modelVersion = "model_version"
        case mineralsJSON = "minerals_json"
        case textureDescription = "texture_description"
        case grainSizeBand = "grain_size_band"
        case evidenceNotes = "evidence_notes"
        case recommendation
        case economicPotential = "economic_potential"
        case confidenceScore = "confidence_score"
        case summary
        case shouldSave = "should_save"
        case reason
        case analyzedAt = "analyzed_at"
        case fieldObservation = "field_observation"
        case createdAt = "created_at"
    }
}

struct AIResultCreateRequestDTO: Codable, Equatable {
    let modelName: String
    let modelVersion: String
    let mineralsJSON: [String: JSONValue]
    let textureDescription: String?
    let grainSizeBand: String?
    let evidenceNotes: String?
    let recommendation: String?
    let economicPotential: String?
    let confidenceScore: Decimal?
    let summary: String
    let shouldSave: Bool
    let reason: String
    let analyzedAt: Date
    let fieldObservation: FieldObservation?

    init(
        analysis: AIAnalysisResult,
        fieldObservation: FieldObservation?,
        modelName: String = "openai-responses",
        modelVersion: String = "geolens-reasoning-v1-2026-07-24"
    ) {
        self.modelName = modelName
        self.modelVersion = modelVersion
        mineralsJSON = ["predictions": .array([])]
        textureDescription = fieldObservation?.texture
        grainSizeBand = fieldObservation?.grainSize
        evidenceNotes = analysis.reason
        recommendation = analysis.recommendation
        economicPotential = nil
        confidenceScore = Decimal(string: String(analysis.confidence))
        summary = analysis.summary
        shouldSave = analysis.shouldSave
        reason = analysis.reason
        analyzedAt = analysis.analyzedAt
        self.fieldObservation = fieldObservation
    }

    enum CodingKeys: String, CodingKey {
        case modelName = "model_name"
        case modelVersion = "model_version"
        case mineralsJSON = "minerals_json"
        case textureDescription = "texture_description"
        case grainSizeBand = "grain_size_band"
        case evidenceNotes = "evidence_notes"
        case recommendation
        case economicPotential = "economic_potential"
        case confidenceScore = "confidence_score"
        case summary
        case shouldSave = "should_save"
        case reason
        case analyzedAt = "analyzed_at"
        case fieldObservation = "field_observation"
    }
}

struct ReportDTO: Codable, Identifiable, Equatable {
    let id: UUID
    let sampleID: UUID
    let reportType: String
    let reportURL: String
    let generatedBy: UUID
    let createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case sampleID = "sample_id"
        case reportType = "report_type"
        case reportURL = "report_url"
        case generatedBy = "generated_by"
        case createdAt = "created_at"
    }
}

struct LabResultDTO: Codable, Identifiable, Equatable {
    let id: UUID
    let sampleID: UUID
    let testType: String
    let labName: String?
    let resultJSON: [String: JSONValue]
    let reportURL: String?
    let qaStatus: String
    let reportedAt: Date?
    let createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case sampleID = "sample_id"
        case testType = "test_type"
        case labName = "lab_name"
        case resultJSON = "result_json"
        case reportURL = "report_url"
        case qaStatus = "qa_status"
        case reportedAt = "reported_at"
        case createdAt = "created_at"
    }
}

struct FeedbackDTO: Codable, Identifiable, Equatable {
    let id: UUID
    let sampleID: UUID
    let aiResultID: UUID?
    let feedbackType: String
    let correctedMineralsJSON: [String: JSONValue]?
    let comment: String?
    let createdBy: UUID
    let createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case sampleID = "sample_id"
        case aiResultID = "ai_result_id"
        case feedbackType = "feedback_type"
        case correctedMineralsJSON = "corrected_minerals_json"
        case comment
        case createdBy = "created_by"
        case createdAt = "created_at"
    }
}
