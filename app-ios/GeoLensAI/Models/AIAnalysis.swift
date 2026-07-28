import Foundation

enum AIAnalysisStatus: Equatable {
    case idle
    case analyzing
    case ready(AIAnalysisResult)
    case failed(AppFailure)
}

struct AIAnalysisResult: Identifiable, Equatable {
    let id: UUID
    let analyzedAt: Date
    let summary: String
    let confidence: Double
    let recommendation: String
    let shouldSave: Bool
    let reason: String
    let fieldObservation: FieldObservation?

    init(
        id: UUID = UUID(),
        analyzedAt: Date = Date(),
        summary: String,
        confidence: Double,
        recommendation: String,
        shouldSave: Bool,
        reason: String,
        fieldObservation: FieldObservation? = nil
    ) {
        self.id = id
        self.analyzedAt = analyzedAt
        self.summary = summary
        self.confidence = confidence
        self.recommendation = recommendation
        self.shouldSave = shouldSave
        self.reason = reason
        self.fieldObservation = fieldObservation
    }
}
