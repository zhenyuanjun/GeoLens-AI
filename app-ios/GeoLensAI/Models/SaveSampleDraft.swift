import Foundation
import Combine

enum SaveSampleDraftStatus: Equatable {
    case empty
    case editing
    case review
    case ready
    case error(String)
}

enum SaveSampleDraftField: Hashable {
    case project
    case sampleNumber
    case sampleType
}

struct LinkedScanSessionMetadata: Equatable {
    let scanID: UUID
    let capturedAt: Date
    let scanType: String
    let photoType: String
    let source: String
    let aiFieldReadSummary: String
    let confidence: Double
    let recommendedNextStep: String
    let aiAnalysisResult: AIAnalysisResult?
    let storedImage: StoredCapturedImage?
    let fieldObservation: FieldObservation?
}

struct SaveSampleLocalDraft: Equatable {
    var projectID: UUID?
    var sampleNumber: String
    var projectName: String
    var mineName: String
    var collectorName: String
    var sampleType: String
    var notes: String
    var linkedScanSession: LinkedScanSessionMetadata?

    var isEmpty: Bool {
        projectID == nil &&
            sampleNumber.isEmpty &&
            projectName.isEmpty &&
            mineName.isEmpty &&
            collectorName.isEmpty &&
            sampleType.isEmpty &&
            notes.isEmpty &&
            linkedScanSession == nil
    }

    static let empty = SaveSampleLocalDraft(
        projectID: nil,
        sampleNumber: "",
        projectName: "",
        mineName: "",
        collectorName: "",
        sampleType: "",
        notes: "",
        linkedScanSession: nil
    )

    static func from(scanSession session: ScanSession) -> SaveSampleLocalDraft {
        let linkedScanSession = LinkedScanSessionMetadata(
            scanID: session.scanID,
            capturedAt: session.capturedAt,
            scanType: session.scanType,
            photoType: session.photoType,
            source: session.source,
            aiFieldReadSummary: session.aiFieldReadSummary,
            confidence: session.confidence,
            recommendedNextStep: session.recommendedNextStep,
            aiAnalysisResult: session.aiAnalysisResult,
            storedImage: session.storedImage,
            fieldObservation: session.fieldObservation
        )

        return SaveSampleLocalDraft(
            projectID: nil,
            sampleNumber: session.linkedSampleDraft.sampleNumber,
            projectName: session.linkedSampleDraft.project,
            mineName: session.linkedSampleDraft.mineName,
            collectorName: session.linkedSampleDraft.collector,
            sampleType: session.linkedSampleDraft.sampleType,
            notes: session.linkedSampleDraft.notes,
            linkedScanSession: linkedScanSession
        )
    }
}

struct SaveSamplePayloadField: Identifiable, Equatable {
    let key: String
    let value: String
    let isRequired: Bool

    var id: String { key }
}

struct SaveSamplePayloadPreview: Equatable {
    let method: String
    let path: String
    let projectDisplayName: String
    let fields: [SaveSamplePayloadField]

    static func from(draft: SaveSampleLocalDraft) -> SaveSamplePayloadPreview {
        let projectValue = draft.projectID?.uuidString ?? "Missing project selection: cannot submit."

        return SaveSamplePayloadPreview(
            method: "POST",
            path: "/samples",
            projectDisplayName: draft.projectName.isEmpty ? "Not selected" : draft.projectName,
            fields: [
                SaveSamplePayloadField(key: "project_id", value: projectValue, isRequired: true),
                SaveSamplePayloadField(key: "sample_number", value: draft.sampleNumber, isRequired: true),
                SaveSamplePayloadField(key: "sample_type", value: optionalValue(draft.sampleType), isRequired: false),
                SaveSamplePayloadField(key: "mine_name", value: optionalValue(draft.mineName), isRequired: false),
                SaveSamplePayloadField(key: "collector_name", value: optionalValue(draft.collectorName), isRequired: false),
                SaveSamplePayloadField(key: "latitude", value: "null", isRequired: false),
                SaveSamplePayloadField(key: "longitude", value: "null", isRequired: false),
                SaveSamplePayloadField(key: "gps_accuracy_m", value: "null", isRequired: false),
                SaveSamplePayloadField(key: "depth_from", value: "null", isRequired: false),
                SaveSamplePayloadField(key: "depth_to", value: "null", isRequired: false),
                SaveSamplePayloadField(key: "notes", value: optionalValue(draft.notes), isRequired: false),
                SaveSamplePayloadField(key: "status", value: "draft", isRequired: false)
            ]
        )
    }

    private static func optionalValue(_ value: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "null" : trimmed
    }
}

enum SaveSampleDraftSubmissionError: LocalizedError {
    case invalidDraft
    case notReady
    case missingProject

    var errorDescription: String? {
        switch self {
        case .invalidDraft:
            return "Fix the highlighted fields before saving."
        case .notReady:
            return "Review the field record before keeping this sample."
        case .missingProject:
            return "Select a project before saving."
        }
    }
}

@MainActor
final class SaveSampleDraftStore: ObservableObject {
    @Published var draft: SaveSampleLocalDraft = .empty
    @Published private(set) var status: SaveSampleDraftStatus = .empty
    @Published private(set) var validationErrors: [SaveSampleDraftField: String] = [:]
    @Published private(set) var payloadPreview: SaveSamplePayloadPreview?

    private(set) var reviewedDraft: SaveSampleLocalDraft?

    var hasPayloadPreview: Bool {
        payloadPreview != nil
    }

    func seed(from scanSession: ScanSession?, force: Bool = false) {
        guard let scanSession else {
            return
        }

        guard force || draft.isEmpty else {
            return
        }

        draft = SaveSampleLocalDraft.from(scanSession: scanSession)
        validationErrors = [:]
        payloadPreview = nil
        reviewedDraft = nil
        status = .editing
    }

    func markEditing() {
        guard !draft.isEmpty else {
            status = .empty
            validationErrors = [:]
            return
        }

        if reviewedDraft.map({ $0 != draft }) ?? true {
            payloadPreview = nil
            status = .editing
        }
    }

    @discardableResult
    func validate() -> Bool {
        var errors: [SaveSampleDraftField: String] = [:]

        if draft.projectID == nil {
            errors[.project] = "Project is required before keeping this sample."
        }

        if draft.sampleNumber.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            errors[.sampleNumber] = "Sample number is required before saving a local draft."
        }

        if draft.sampleType.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            errors[.sampleType] = "Sample type is required before saving a local draft."
        }

        validationErrors = errors
        if !errors.isEmpty {
            payloadPreview = nil
            status = .error("Fix the highlighted fields before reviewing.")
        }

        return errors.isEmpty
    }

    @discardableResult
    func beginReview() -> Bool {
        guard validate() else {
            return false
        }

        reviewedDraft = draft
        payloadPreview = SaveSamplePayloadPreview.from(draft: draft)
        status = .review
        validationErrors = [:]
        return true
    }

    @discardableResult
    func confirmReady() -> Bool {
        guard validate() else {
            return false
        }

        if payloadPreview == nil || (reviewedDraft.map({ $0 != draft }) ?? true) {
            payloadPreview = SaveSamplePayloadPreview.from(draft: draft)
        }

        reviewedDraft = draft
        status = .ready
        validationErrors = [:]
        return true
    }

    @discardableResult
    func saveDraft() -> Bool {
        return confirmReady()
    }

    func sampleCreateRequestForSubmission() throws -> SampleCreateRequestDTO {
        guard validate() else {
            throw SaveSampleDraftSubmissionError.invalidDraft
        }

        guard case .ready = status else {
            status = .error("Review the field record before keeping this sample.")
            throw SaveSampleDraftSubmissionError.notReady
        }

        guard let projectID = draft.projectID else {
            status = .error("Select a project before saving.")
            throw SaveSampleDraftSubmissionError.missingProject
        }

        return SampleCreateRequestDTO(
            projectID: projectID,
            sampleNumber: draft.sampleNumber,
            sampleType: optionalValue(draft.sampleType),
            mineName: optionalValue(draft.mineName),
            collectorName: optionalValue(draft.collectorName),
            latitude: nil,
            longitude: nil,
            gpsAccuracyM: nil,
            depthFrom: nil,
            depthTo: nil,
            notes: optionalValue(draft.notes),
            status: "draft"
        )
    }

    func retryFromScanSession(_ scanSession: ScanSession?) {
        guard let scanSession else {
            status = .error("No active scan session is available to reload.")
            return
        }

        seed(from: scanSession, force: true)
    }

    func markSubmissionFailed(_ message: String) {
        status = .error("Could not save sample: \(message)")
    }

    func clearDraft() {
        draft = .empty
        validationErrors = [:]
        payloadPreview = nil
        reviewedDraft = nil
        status = .empty
    }

    func cancelEditing() {
        if let reviewedDraft {
            draft = reviewedDraft
            payloadPreview = SaveSamplePayloadPreview.from(draft: reviewedDraft)
            validationErrors = [:]
            status = .review
        } else {
            clearDraft()
        }
    }

    func editDraft() {
        guard !draft.isEmpty else {
            clearDraft()
            return
        }

        payloadPreview = nil
        status = .editing
    }

    private func optionalValue(_ value: String) -> String? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
