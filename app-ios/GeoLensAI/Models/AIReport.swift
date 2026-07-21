import Foundation

struct AIReport: Identifiable, Equatable {
    let id: UUID
    let createdAt: Date?
    let title: String
    let sampleNumber: String?
    let source: String
    let summary: [String]
    let keyObservations: [AIReportBullet]
    let possibleMinerals: [AIReportMineral]
    let geologicalInterpretation: [AIReportBullet]
    let economicPotential: AIReportEconomicPotential
    let recommendedNextSteps: [AIReportBullet]
    let recommendedAnalyticalMethods: [AIReportAnalyticalMethod]
    let confidence: AIReportConfidence
    let details: AIReportDetails
}

struct AIReportBullet: Identifiable, Equatable {
    let text: String

    var id: String { text }
}

struct AIReportMineral: Identifiable, Equatable {
    let name: String
    let likelihood: Double
    let basis: String

    var id: String { name }
}

struct AIReportEconomicPotential: Equatable {
    enum Level: String, Equatable {
        case low = "Low"
        case medium = "Medium"
        case high = "High"
        case uncertain = "Uncertain"
    }

    let level: Level
    let rationale: String
    let possibleDepositType: String?
}

struct AIReportAnalyticalMethod: Identifiable, Equatable {
    let name: String
    let reason: String
    let priority: String

    var id: String { name }
}

struct AIReportConfidence: Equatable {
    let overall: Double
    let metrics: [AIReportConfidenceMetric]
}

struct AIReportConfidenceMetric: Identifiable, Equatable {
    let label: String
    let value: Double

    var id: String { label }
}

struct AIReportDetails: Equatable {
    let evidence: [String]
    let limitations: [String]
    let captureContext: [AIReportDetailRow]
}

struct AIReportDetailRow: Identifiable, Equatable {
    let label: String
    let value: String

    var id: String { label }
}
