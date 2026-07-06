import Foundation
import Combine

enum ScanSessionStatus: Equatable {
    case empty
    case loading
    case ready
    case error(String)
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
    let scanType: String
    let photoType: String
    let source: String
    let temporaryNotes: String
    let aiFieldReadSummary: String
    let suggestedMinerals: [MineralPrediction]
    let confidence: Double
    let recommendedNextStep: String
    var linkedSampleDraft: ScanSessionDraft

    var id: UUID { scanID }

    static func mock() -> ScanSession {
        let sample = MockData.samples[0]
        return ScanSession(
            scanID: UUID(uuidString: "77777777-7777-7777-7777-777777777701")!,
            capturedAt: Date(timeIntervalSince1970: 1_783_000_000),
            scanType: "Microscope scan",
            photoType: "microscope",
            source: "iPhone microscope rig",
            temporaryNotes: "Fresh field scan from El Capitan. Visible metallic grains in quartz-rich matrix.",
            aiFieldReadSummary: "Coarse granular texture with localized metallic luster. AI suggests saving this scan as a sample for follow-up verification.",
            suggestedMinerals: sample.minerals,
            confidence: sample.confidence,
            recommendedNextStep: "Save as sample and generate a field summary.",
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
}

@MainActor
final class ScanSessionStore: ObservableObject {
    @Published private(set) var status: ScanSessionStatus = .empty
    @Published private(set) var currentSession: ScanSession?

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
    }

    func retryMockScan() async {
        await startMockScan()
    }

    func cancelSession() {
        currentSession = nil
        status = .empty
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
        status = .error("Mock scan could not be analyzed. Retake the frame and retry.")
    }
}
