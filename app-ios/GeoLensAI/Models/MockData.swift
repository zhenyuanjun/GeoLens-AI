import Foundation

struct MineralPrediction: Identifiable, Hashable {
    let id = UUID()
    let name: String
    let confidence: Double
}

extension MineralPrediction {
    static func predictions(from mineralsJSON: [String: JSONValue], fallback: [MineralPrediction]) -> [MineralPrediction] {
        guard case .array(let predictionValues)? = mineralsJSON["predictions"] else {
            return fallback
        }

        let predictions = predictionValues.compactMap { value -> MineralPrediction? in
            guard case .object(let object) = value,
                  case .string(let name)? = object["name"] else {
                return nil
            }

            let confidence: Double
            switch object["confidence"] {
            case .number(let value)?:
                confidence = value
            case .string(let value)?:
                confidence = Double(value) ?? 0
            default:
                confidence = 0
            }

            return MineralPrediction(name: name, confidence: confidence)
        }

        return predictions.isEmpty ? fallback : predictions
    }
}

struct SamplePreview: Identifiable, Hashable {
    let id: UUID
    let sampleNumber: String
    let project: String
    let mineName: String
    let collector: String
    let sampleType: String
    let status: String
    let location: String
    let notes: String
    let texture: String
    let grainSize: String
    let recommendation: String
    let economicPotential: String
    let confidence: Double
    let minerals: [MineralPrediction]
    let representativeImage: RepresentativeImage?
    let fieldObservation: FieldObservation?

    init(
        id: UUID = UUID(),
        sampleNumber: String,
        project: String,
        mineName: String,
        collector: String,
        sampleType: String,
        status: String,
        location: String,
        notes: String,
        texture: String,
        grainSize: String,
        recommendation: String,
        economicPotential: String,
        confidence: Double,
        minerals: [MineralPrediction],
        representativeImage: RepresentativeImage? = nil,
        fieldObservation: FieldObservation? = nil
    ) {
        self.id = id
        self.sampleNumber = sampleNumber
        self.project = project
        self.mineName = mineName
        self.collector = collector
        self.sampleType = sampleType
        self.status = status
        self.location = location
        self.notes = notes
        self.texture = texture
        self.grainSize = grainSize
        self.recommendation = recommendation
        self.economicPotential = economicPotential
        self.confidence = confidence
        self.minerals = minerals
        self.representativeImage = representativeImage
        self.fieldObservation = fieldObservation
    }
}

extension SamplePreview {
    init(
        dto: SampleDTO,
        projectName: String? = nil,
        fallback: SamplePreview? = nil
    ) {
        self.init(
            id: dto.id,
            sampleNumber: dto.sampleNumber,
            project: projectName ?? fallback?.project ?? "Project \(dto.projectID.uuidString.prefix(8))",
            mineName: dto.mineName ?? "Unknown mine",
            collector: dto.collectorName ?? "Unassigned",
            sampleType: dto.sampleType?.capitalized ?? "Unknown",
            status: dto.status.capitalized,
            location: Self.locationText(latitude: dto.latitude, longitude: dto.longitude),
            notes: dto.notes ?? "No field notes recorded.",
            texture: fallback?.texture ?? "AI texture summary not loaded yet.",
            grainSize: fallback?.grainSize ?? "Pending",
            recommendation: fallback?.recommendation ?? "Run or review AI analysis for decision support.",
            economicPotential: fallback?.economicPotential ?? "Pending",
            confidence: fallback?.confidence ?? 0,
            minerals: fallback?.minerals ?? [],
            representativeImage: fallback?.representativeImage,
            fieldObservation: fallback?.fieldObservation
        )
    }

    func applying(aiResult: AIResultDTO) -> SamplePreview {
        SamplePreview(
            id: id,
            sampleNumber: sampleNumber,
            project: project,
            mineName: mineName,
            collector: collector,
            sampleType: sampleType,
            status: status,
            location: location,
            notes: notes,
            texture: aiResult.textureDescription ?? aiResult.summary ?? texture,
            grainSize: aiResult.grainSizeBand ?? grainSize,
            recommendation: aiResult.recommendation ?? recommendation,
            economicPotential: aiResult.economicPotential?.capitalized ?? economicPotential,
            confidence: aiResult.confidenceScore.map(Self.double) ?? confidence,
            minerals: MineralPrediction.predictions(from: aiResult.mineralsJSON, fallback: minerals),
            representativeImage: representativeImage,
            fieldObservation: aiResult.fieldObservation ?? fieldObservation
        )
    }

    func applying(representativeImage: RepresentativeImage?) -> SamplePreview {
        SamplePreview(
            id: id,
            sampleNumber: sampleNumber,
            project: project,
            mineName: mineName,
            collector: collector,
            sampleType: sampleType,
            status: status,
            location: location,
            notes: notes,
            texture: texture,
            grainSize: grainSize,
            recommendation: recommendation,
            economicPotential: economicPotential,
            confidence: confidence,
            minerals: minerals,
            representativeImage: representativeImage,
            fieldObservation: fieldObservation
        )
    }

    private static func locationText(latitude: Decimal?, longitude: Decimal?) -> String {
        guard let latitude, let longitude else {
            return "Location not recorded"
        }

        return "\(latitude), \(longitude)"
    }

    private static func double(from decimal: Decimal) -> Double {
        NSDecimalNumber(decimal: decimal).doubleValue
    }
}

enum MockData {
    static let samples: [SamplePreview] = [
        SamplePreview(
            sampleNumber: "00124",
            project: "El Capitan",
            mineName: "El Capitan",
            collector: "Jimmy",
            sampleType: "Ore",
            status: "Analyzed",
            location: "Arizona field station",
            notes: "Dark metallic grains in quartz-rich material.",
            texture: "Coarse granular texture with localized metallic luster.",
            grainSize: "Medium to coarse",
            recommendation: "XRF suggested; consider lab verification before decisions.",
            economicPotential: "Medium",
            confidence: 0.80,
            minerals: [
                MineralPrediction(name: "Quartz", confidence: 0.88),
                MineralPrediction(name: "Pyrite", confidence: 0.79),
                MineralPrediction(name: "Magnetite", confidence: 0.72)
            ]
        ),
        SamplePreview(
            sampleNumber: "00125",
            project: "El Capitan",
            mineName: "North Ridge",
            collector: "Avery",
            sampleType: "Rock",
            status: "Draft",
            location: "North ridge trench",
            notes: "Light matrix, weak visible sulfide indicators.",
            texture: "Mixed granular texture with limited opaque grains.",
            grainSize: "Fine to medium",
            recommendation: "Retake microscope photo before screening.",
            economicPotential: "Low",
            confidence: 0.63,
            minerals: [
                MineralPrediction(name: "Quartz", confidence: 0.82),
                MineralPrediction(name: "Pyrite", confidence: 0.58),
                MineralPrediction(name: "Magnetite", confidence: 0.48)
            ]
        ),
        SamplePreview(
            sampleNumber: "00126",
            project: "Pilot Campaign",
            mineName: "South Cut",
            collector: "Mina",
            sampleType: "Core",
            status: "Reported",
            location: "Core shack",
            notes: "Banded texture with scattered reflective grains.",
            texture: "Banded, angular grains with mixed reflectance.",
            grainSize: "Medium",
            recommendation: "Include in report and compare with lab results.",
            economicPotential: "Medium",
            confidence: 0.74,
            minerals: [
                MineralPrediction(name: "Quartz", confidence: 0.76),
                MineralPrediction(name: "Magnetite", confidence: 0.69),
                MineralPrediction(name: "Pyrite", confidence: 0.61)
            ]
        )
    ]
}
