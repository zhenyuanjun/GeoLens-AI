import Foundation
import Combine

enum FieldObservationStoreError: LocalizedError {
    case applicationSupportUnavailable
    case observationNotFound(UUID)

    var errorDescription: String? {
        switch self {
        case .applicationSupportUnavailable:
            return "Application Support storage is unavailable."
        case .observationNotFound(let id):
            return "Field observation \(id.uuidString) could not be found."
        }
    }
}

@MainActor
final class FieldObservationStore: ObservableObject {
    @Published private(set) var observations: [UUID: FieldObservation] = [:]

    private let fileManager: FileManager
    private let rootDirectoryOverride: URL?

    init(fileManager: FileManager = .default, rootDirectory: URL? = nil) {
        self.fileManager = fileManager
        self.rootDirectoryOverride = rootDirectory
        try? loadAll()
    }

    func observationsDirectory() throws -> URL {
        if let rootDirectoryOverride {
            return rootDirectoryOverride
        }

        guard let applicationSupportURL = fileManager.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first else {
            throw FieldObservationStoreError.applicationSupportUnavailable
        }

        return applicationSupportURL
            .appendingPathComponent("GeoLensAI", isDirectory: true)
            .appendingPathComponent("Observations", isDirectory: true)
    }

    @discardableResult
    func createObservation(for storedImage: StoredCapturedImage, observer: String = "Field user") throws -> FieldObservation {
        if let existing = observation(forImageID: storedImage.id) {
            return existing
        }

        let observation = FieldObservation.initial(for: storedImage, observer: observer)
        try save(observation)
        return observation
    }

    func save(_ observation: FieldObservation) throws {
        let directory = try observationsDirectory()
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)

        let data = try JSONEncoder.geolensObservationStorage.encode(observation)
        try data.write(to: observationURL(for: observation.observationID, in: directory), options: [.atomic])
        observations[observation.observationID] = observation
    }

    func update(_ observation: FieldObservation) throws {
        try save(observation)
    }

    func updateHumanNotes(observationID: UUID, notes: String) throws -> FieldObservation {
        guard let observation = observations[observationID] else {
            throw FieldObservationStoreError.observationNotFound(observationID)
        }

        let updatedObservation = observation.updatingHumanNotes(notes)
        try save(updatedObservation)
        return updatedObservation
    }

    func linkObservation(imageID: UUID, sampleID: UUID) throws -> FieldObservation {
        guard let observation = observation(forImageID: imageID) else {
            throw FieldObservationStoreError.observationNotFound(imageID)
        }

        let updatedObservation = observation.linked(to: sampleID)
        try save(updatedObservation)
        return updatedObservation
    }

    func loadObservation(id: UUID) throws -> FieldObservation {
        if let observation = observations[id] {
            return observation
        }

        let directory = try observationsDirectory()
        let data = try Data(contentsOf: observationURL(for: id, in: directory))
        let observation = try JSONDecoder.geolensObservationStorage.decode(FieldObservation.self, from: data)
        observations[observation.observationID] = observation
        return observation
    }

    func loadAll() throws {
        let directory = try observationsDirectory()
        guard fileManager.fileExists(atPath: directory.path) else {
            observations = [:]
            return
        }

        let files = try fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil
        )
        let loadedObservations = try files
            .filter { $0.pathExtension.lowercased() == "json" }
            .map { fileURL in
                let data = try Data(contentsOf: fileURL)
                return try JSONDecoder.geolensObservationStorage.decode(FieldObservation.self, from: data)
            }

        observations = Dictionary(uniqueKeysWithValues: loadedObservations.map { ($0.observationID, $0) })
    }

    func observation(forImageID imageID: UUID) -> FieldObservation? {
        observations.values.first { $0.imageID == imageID }
    }

    func observations(sampleID: UUID) -> [FieldObservation] {
        observations.values
            .filter { $0.sampleID == sampleID }
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    func exportPackage(
        observation: FieldObservation,
        storedImage: StoredCapturedImage,
        exportedAt: Date = Date()
    ) -> FieldObservationExport {
        FieldObservationExport(
            fieldObservation: observation,
            captureMetadata: storedImage.captureMetadata,
            storedImage: StoredCapturedImageReference(storedImage: storedImage),
            exportedAt: exportedAt
        )
    }

    func exportJSON(observation: FieldObservation, storedImage: StoredCapturedImage) throws -> Data {
        let exportPackage = exportPackage(observation: observation, storedImage: storedImage)
        return try JSONEncoder.geolensObservationStorage.encode(exportPackage)
    }

    private func observationURL(for observationID: UUID, in directory: URL) -> URL {
        directory.appendingPathComponent("\(observationID.uuidString).json", isDirectory: false)
    }
}

private extension JSONEncoder {
    static var geolensObservationStorage: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }
}

private extension JSONDecoder {
    static var geolensObservationStorage: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
