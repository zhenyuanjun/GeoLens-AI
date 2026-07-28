import Foundation
import Combine

enum ScanSessionStatus: Equatable {
    case empty
    case loading
    case ready
    case error(AppFailure)
}

enum ScanSessionDraftState: String, Equatable {
    case notStarted = "Not started"
    case drafted = "Drafted"
}

struct ScanSessionDraft: Equatable {
    var sampleNumber: String
    var project: String
    var mineName: String
    var collector: String
    var sampleType: String
    var notes: String
    var state: ScanSessionDraftState
}

struct ScanSession: Identifiable, Equatable {
    let scanID: UUID
    let capturedAt: Date
    let storedImage: StoredCapturedImage?
    let fieldObservation: FieldObservation?
    let captureMetadata: CaptureMetadata
    let scanType: String
    let photoType: String
    let source: String
    let temporaryNotes: String
    let aiFieldReadSummary: String
    let suggestedMinerals: [MineralPrediction]
    let confidence: Double
    let recommendedNextStep: String
    let aiAnalysisResult: AIAnalysisResult?
    var linkedSampleDraft: ScanSessionDraft

    var id: UUID { scanID }

    static func mock() -> ScanSession {
        let sample = MockData.samples[0]
        let capturedAt = Date(timeIntervalSince1970: 1_783_000_000)
        let metadata = CaptureMetadata(
            captureMode: .microscope,
            timestamp: capturedAt,
            deviceModel: "Simulator iPhone microscope rig",
            magnification: "200x",
            orientation: "portrait"
        )

        return ScanSession(
            scanID: UUID(uuidString: "77777777-7777-7777-7777-777777777701")!,
            capturedAt: capturedAt,
            storedImage: nil,
            fieldObservation: nil,
            captureMetadata: metadata,
            scanType: "Microscope scan",
            photoType: "microscope",
            source: "iPhone microscope rig",
            temporaryNotes: "Fresh field scan from El Capitan. Visible metallic grains in quartz-rich matrix.",
            aiFieldReadSummary: "Coarse granular texture with localized metallic luster. AI suggests saving this scan as a sample for follow-up verification.",
            suggestedMinerals: sample.minerals,
            confidence: sample.confidence,
            recommendedNextStep: "Save as sample and generate a field summary.",
            aiAnalysisResult: AIAnalysisResult(
                summary: "This microscope frame is worth saving for follow-up verification.",
                confidence: sample.confidence,
                recommendation: "Save as a local sample draft for later verification.",
                shouldSave: true,
                reason: "The frame includes visible texture and metallic grains."
            ),
            linkedSampleDraft: ScanSessionDraft(
                sampleNumber: "SCAN-00124",
                project: sample.project,
                mineName: sample.mineName,
                collector: sample.collector,
                sampleType: sample.sampleType,
                notes: "\(sample.notes)\n\nScan note: AI field read suggests follow-up verification before assay decisions.",
                state: .notStarted
            )
        )
    }

    static func captured(
        image: StoredCapturedImage,
        fieldObservation: FieldObservation
    ) -> ScanSession {
        let metadata = image.captureMetadata
        let displayPhotoType = metadata.captureMode.title
        let sampleNumber = "CAP-\(String(image.id.uuidString.prefix(8)))"

        return ScanSession(
            scanID: image.id,
            capturedAt: metadata.timestamp,
            storedImage: image,
            fieldObservation: fieldObservation,
            captureMetadata: metadata,
            scanType: "\(displayPhotoType) photo",
            photoType: metadata.captureMode.samplePhotoType,
            source: image.source,
            temporaryNotes: "Photo captured on this device.",
            aiFieldReadSummary: "Photo captured. Analyze it before saving.",
            suggestedMinerals: [],
            confidence: 0,
            recommendedNextStep: "Analyze this photo before deciding whether to save it.",
            aiAnalysisResult: nil,
            linkedSampleDraft: ScanSessionDraft(
                sampleNumber: sampleNumber,
                project: "",
                mineName: "",
                collector: "",
                sampleType: "",
                notes: "Photo captured at \(metadata.timestamp.formatted(date: .abbreviated, time: .shortened)).",
                state: .notStarted
            )
        )
    }

    func applyingAIAnalysis(_ analysis: AIAnalysisResult) -> ScanSession {
        var updatedDraft = linkedSampleDraft
        updatedDraft.notes = "\(linkedSampleDraft.notes)\n\nAI analysis: \(analysis.summary)\nRecommendation: \(analysis.recommendation)"
        let updatedObservation = analysis.fieldObservation ?? fieldObservation?.applyingAIAnalysis(analysis)

        return ScanSession(
            scanID: scanID,
            capturedAt: capturedAt,
            storedImage: storedImage,
            fieldObservation: updatedObservation,
            captureMetadata: captureMetadata,
            scanType: scanType,
            photoType: photoType,
            source: source,
            temporaryNotes: analysis.reason,
            aiFieldReadSummary: analysis.summary,
            suggestedMinerals: suggestedMinerals,
            confidence: analysis.confidence,
            recommendedNextStep: analysis.recommendation,
            aiAnalysisResult: analysis,
            linkedSampleDraft: updatedDraft
        )
    }
}

@MainActor
final class ScanSessionStore: ObservableObject {
    @Published private(set) var status: ScanSessionStatus = .empty
    @Published private(set) var analysisStatus: AIAnalysisStatus = .idle
    @Published private(set) var currentSession: ScanSession?

    private let analysisTimeoutSeconds: TimeInterval
    private var activeAnalysisID: UUID?

    init(analysisTimeoutSeconds: TimeInterval = 60) {
        self.analysisTimeoutSeconds = analysisTimeoutSeconds
    }

    var readySession: ScanSession? {
        guard case .ready = status else {
            return nil
        }

        return currentSession
    }

    var hasSession: Bool {
        currentSession != nil || status != .empty
    }

    func startMockScan() async {
        status = .loading

        try? await Task.sleep(nanoseconds: 350_000_000)

        currentSession = .mock()
        status = .ready
        if let result = currentSession?.aiAnalysisResult {
            analysisStatus = .ready(result)
        }
    }

    func retryMockScan() async {
        await startMockScan()
    }

    func startCapturedScan(
        image: StoredCapturedImage,
        fieldObservation: FieldObservation
    ) {
        currentSession = .captured(
            image: image,
            fieldObservation: fieldObservation
        )
        analysisStatus = .idle
        status = .ready
    }

    func analyzeCurrentSession(
        using analyzer: any AIAnalyzer,
        fieldObservationStore: FieldObservationStore
    ) async {
        guard let session = currentSession else {
            analysisStatus = .failed(
                AppFailure(kind: .captureFailed, context: .analysis)
            )
            return
        }

        if let result = session.aiAnalysisResult {
            analysisStatus = .ready(result)
            return
        }

        guard let image = session.storedImage else {
            analysisStatus = .failed(
                AppFailure(kind: .localStorageFailed, context: .analysis)
            )
            return
        }

        if case .analyzing = analysisStatus {
            return
        }

        let analysisID = UUID()
        activeAnalysisID = analysisID
        analysisStatus = .analyzing

        let context = AIAnalysisContext(
            scanID: session.scanID,
            capturedAt: session.capturedAt,
            source: session.source
        )

        do {
            let result = try await withTimeout(seconds: analysisTimeoutSeconds) {
                try await analyzer.analyze(
                    image: image,
                    metadata: session.captureMetadata,
                    session: session,
                    context: context
                )
            }

            guard activeAnalysisID == analysisID,
                  currentSession?.scanID == session.scanID else {
                return
            }

            let updatedSession = session.applyingAIAnalysis(result)
            currentSession = updatedSession
            if let observation = updatedSession.fieldObservation {
                try? fieldObservationStore.update(observation)
            }
            analysisStatus = .ready(result)
            status = .ready
            activeAnalysisID = nil
        } catch is CancellationError {
            guard activeAnalysisID == analysisID,
                  currentSession?.scanID == session.scanID else {
                return
            }
            activeAnalysisID = nil
            analysisStatus = .idle
        } catch {
            guard activeAnalysisID == analysisID,
                  currentSession?.scanID == session.scanID else {
                return
            }
            activeAnalysisID = nil
            analysisStatus = .failed(
                AppFailure.presenting(error, context: .analysis)
            )
        }
    }

    func syncAnalysisStatusFromCurrentSession() {
        if let result = currentSession?.aiAnalysisResult {
            analysisStatus = .ready(result)
        }
    }

    func cancelSession() {
        activeAnalysisID = nil
        currentSession = nil
        status = .empty
        analysisStatus = .idle
    }

    func markSampleDraftLinked() {
        guard var session = currentSession else {
            return
        }

        session.linkedSampleDraft.state = .drafted
        currentSession = session
        status = .ready
    }

    func setMockError() {
        currentSession = nil
        status = .error(
            AppFailure(kind: .captureFailed, context: .capture)
        )
        analysisStatus = .idle
    }
}
