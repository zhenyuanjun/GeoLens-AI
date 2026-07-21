import Foundation

enum AIReportMapper {
    static func report(from session: ScanSession) -> AIReport? {
        guard let result = session.aiAnalysisResult else {
            return nil
        }

        let observation = result.fieldObservation ?? session.fieldObservation
        let minerals = mineralCandidates(
            predictions: session.suggestedMinerals,
            observation: observation,
            text: combinedText(result.summary, result.reason, result.recommendation)
        )
        let interpretation = geologicalInterpretation(
            observation: observation,
            text: combinedText(result.summary, result.reason),
            confidence: result.confidence
        )
        let potential = economicPotential(
            explicitLevel: nil,
            shouldSave: result.shouldSave,
            confidence: result.confidence,
            observation: observation,
            text: combinedText(result.summary, result.reason)
        )

        return AIReport(
            id: result.id,
            createdAt: result.analyzedAt,
            title: "AI Field Report",
            sampleNumber: session.linkedSampleDraft.sampleNumber,
            source: session.linkedSampleDraft.state == .drafted ? "Saved scan" : "Current analysis",
            summary: summaryPoints(
                primary: result.summary,
                observation: observation,
                potential: potential
            ),
            keyObservations: keyObservations(
                observation: observation,
                fallback: result.reason
            ),
            possibleMinerals: minerals,
            geologicalInterpretation: interpretation,
            economicPotential: potential,
            recommendedNextSteps: nextSteps(
                recommendation: result.recommendation,
                observation: observation,
                shouldSave: result.shouldSave
            ),
            recommendedAnalyticalMethods: analyticalMethods(
                minerals: minerals,
                observation: observation,
                text: combinedText(result.summary, result.reason, result.recommendation)
            ),
            confidence: confidence(
                overall: result.confidence,
                observation: observation,
                mineralCandidates: minerals,
                captureMode: session.captureMetadata.captureMode
            ),
            details: AIReportDetails(
                evidence: AIReportTextParser.shortPoints(from: result.reason, maximum: 5),
                limitations: limitations(observation: observation, hasMineralPredictions: !session.suggestedMinerals.isEmpty),
                captureContext: captureContext(for: session)
            )
        )
    }

    static func report(from sample: SamplePreview) -> AIReport {
        let minerals = sample.minerals.map {
            AIReportMineral(
                name: $0.name,
                likelihood: normalized($0.confidence),
                basis: "Image-based appearance; laboratory confirmation required."
            )
        }
        let potential = economicPotential(
            explicitLevel: sample.economicPotential,
            shouldSave: true,
            confidence: sample.confidence,
            observation: nil,
            text: combinedText(sample.texture, sample.notes, sample.recommendation)
        )
        let observationFallback = combinedText(
            "Texture: \(sample.texture)",
            "Grain size: \(sample.grainSize)",
            sample.notes
        )
        let interpretation = geologicalInterpretation(
            observation: nil,
            text: combinedText(sample.texture, sample.notes),
            confidence: sample.confidence
        )

        return AIReport(
            id: sample.id,
            createdAt: nil,
            title: "AI Sample Report",
            sampleNumber: sample.sampleNumber,
            source: "Saved sample • \(sample.project)",
            summary: sampleSummaryPoints(sample: sample, potential: potential),
            keyObservations: keyObservations(observation: nil, fallback: observationFallback),
            possibleMinerals: minerals.isEmpty ? pendingMineralCandidates() : Array(minerals.prefix(5)),
            geologicalInterpretation: interpretation,
            economicPotential: potential,
            recommendedNextSteps: nextSteps(
                recommendation: sample.recommendation,
                observation: nil,
                shouldSave: true
            ),
            recommendedAnalyticalMethods: analyticalMethods(
                minerals: minerals,
                observation: nil,
                text: combinedText(sample.texture, sample.notes, sample.recommendation)
            ),
            confidence: confidence(
                overall: sample.confidence,
                observation: nil,
                mineralCandidates: minerals,
                captureMode: nil
            ),
            details: AIReportDetails(
                evidence: AIReportTextParser.shortPoints(from: sample.notes, maximum: 5),
                limitations: limitations(observation: nil, hasMineralPredictions: !minerals.isEmpty),
                captureContext: [
                    AIReportDetailRow(label: "Project", value: sample.project),
                    AIReportDetailRow(label: "Mine / area", value: sample.mineName),
                    AIReportDetailRow(label: "Sample type", value: sample.sampleType),
                    AIReportDetailRow(label: "Location", value: sample.location)
                ]
            )
        )
    }

    private static func summaryPoints(
        primary: String,
        observation: FieldObservation?,
        potential: AIReportEconomicPotential
    ) -> [String] {
        var points = AIReportTextParser.shortPoints(from: primary, maximum: 2)

        if points.count < 2, let observation {
            if observation.veinsVisible == true {
                points.append("Visible veins warrant structural follow-up.")
            } else if observation.reflectiveParticles == true {
                points.append("Reflective grains warrant mineral verification.")
            }
        }

        if points.count < 3 {
            points.append("\(potential.level.rawValue) field follow-up potential; not a lab result.")
        }

        return unique(points, maximum: 3)
    }

    private static func sampleSummaryPoints(
        sample: SamplePreview,
        potential: AIReportEconomicPotential
    ) -> [String] {
        var points = AIReportTextParser.shortPoints(from: sample.texture, maximum: 2)
        if let leadingMineral = sample.minerals.max(by: { $0.confidence < $1.confidence }) {
            points.append("\(leadingMineral.name) is the leading image-based mineral candidate.")
        }
        points.append("\(potential.level.rawValue) field follow-up potential; laboratory confirmation pending.")
        return unique(points, maximum: 3)
    }

    private static func keyObservations(
        observation: FieldObservation?,
        fallback: String
    ) -> [AIReportBullet] {
        var points: [String] = []

        if let texture = cleaned(observation?.texture) {
            points.append("Texture: \(texture)")
        }
        if let grainSize = cleaned(observation?.grainSize) {
            points.append("Grain size: \(grainSize)")
        } else if let grainVisibility = cleaned(observation?.grainVisibility) {
            points.append("Grain visibility: \(grainVisibility)")
        }
        if let colors = observation?.dominantColors, !colors.isEmpty {
            points.append("Dominant colors: \(colors.prefix(4).joined(separator: ", "))")
        }
        if observation?.veinsVisible == true {
            points.append("Veins are visible in the frame.")
        }
        if observation?.reflectiveParticles == true {
            points.append("Reflective or metallic-looking grains are visible.")
        }
        if observation?.fracturesVisible == true {
            points.append("Fractures are visible.")
        }
        if let weathering = cleaned(observation?.weatheringLevel) {
            points.append("Weathering: \(weathering)")
        }

        if points.count < 3 {
            points.append(contentsOf: AIReportTextParser.shortPoints(from: fallback, maximum: 5 - points.count))
        }

        if points.isEmpty {
            points = ["No reliable visible feature was extracted from the current record."]
        }

        return unique(points, maximum: 5).map(AIReportBullet.init)
    }

    private static func mineralCandidates(
        predictions: [MineralPrediction],
        observation: FieldObservation?,
        text: String
    ) -> [AIReportMineral] {
        if !predictions.isEmpty {
            return predictions
                .sorted { $0.confidence > $1.confidence }
                .prefix(5)
                .map {
                    AIReportMineral(
                        name: $0.name,
                        likelihood: normalized($0.confidence),
                        basis: "Visual model candidate; confirm with mineralogical testing."
                    )
                }
        }

        let lowercasedText = text.lowercased()
        var candidates: [AIReportMineral] = []

        if lowercasedText.contains("quartz") {
            candidates.append(AIReportMineral(name: "Quartz", likelihood: 0.58, basis: "Quartz is referenced in the field description."))
        }
        if lowercasedText.contains("pyrite") || lowercasedText.contains("sulfide") || observation?.reflectiveParticles == true {
            candidates.append(AIReportMineral(name: "Sulfide / metallic mineral", likelihood: 0.38, basis: "Reflective appearance is non-diagnostic in a photo."))
        }
        if lowercasedText.contains("iron") || lowercasedText.contains("oxide") || lowercasedText.contains("rust") {
            candidates.append(AIReportMineral(name: "Iron oxide", likelihood: 0.42, basis: "Color or oxidation wording suggests an iron-bearing surface phase."))
        }

        return candidates.isEmpty ? pendingMineralCandidates() : Array(candidates.prefix(5))
    }

    private static func pendingMineralCandidates() -> [AIReportMineral] {
        [
            AIReportMineral(
                name: "Mineral identification pending",
                likelihood: 0.2,
                basis: "The current image does not provide diagnostic mineral evidence."
            )
        ]
    }

    private static func geologicalInterpretation(
        observation: FieldObservation?,
        text: String,
        confidence: Double
    ) -> [AIReportBullet] {
        let lowercasedText = text.lowercased()
        var points: [String] = []

        if observation?.veinsVisible == true || lowercasedText.contains("vein") {
            points.append("Veining may record fluid movement through the host rock.")
        }
        if observation?.fracturesVisible == true || lowercasedText.contains("fracture") {
            points.append("Fractures may have controlled fluid flow or later weathering.")
        }
        if observation?.reflectiveParticles == true || lowercasedText.contains("metallic") || lowercasedText.contains("sulfide") {
            points.append("Opaque or reflective grains could indicate a sulfide-bearing phase.")
        }
        if cleaned(observation?.weatheringLevel) != nil || lowercasedText.contains("weather") || lowercasedText.contains("oxid") {
            points.append("Surface weathering may obscure fresh-rock mineral relationships.")
        }
        if lowercasedText.contains("banded") {
            points.append("Banding may reflect layering, deformation, or alteration; orientation is needed.")
        }

        if points.isEmpty {
            points.append("Visible features support preliminary field triage only.")
        }
        points.append(confidence >= 0.7
            ? "Interpretation is suitable for follow-up planning, not deposit confirmation."
            : "Interpretation remains tentative because visual evidence is limited.")

        return unique(points, maximum: 4).map(AIReportBullet.init)
    }

    private static func economicPotential(
        explicitLevel: String?,
        shouldSave: Bool,
        confidence: Double,
        observation: FieldObservation?,
        text: String
    ) -> AIReportEconomicPotential {
        let level: AIReportEconomicPotential.Level
        switch explicitLevel?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "low": level = .low
        case "medium": level = .medium
        case "high": level = .high
        default:
            if !shouldSave {
                level = .low
            } else if confidence >= 0.68 {
                level = .medium
            } else {
                level = .uncertain
            }
        }

        let lowercasedText = text.lowercased()
        let possibleDepositType: String?
        if (observation?.veinsVisible == true || lowercasedText.contains("vein"))
            && (observation?.reflectiveParticles == true || lowercasedText.contains("sulfide") || lowercasedText.contains("metallic")) {
            possibleDepositType = "Possible hydrothermal vein setting — unverified"
        } else {
            possibleDepositType = nil
        }

        let rationale: String
        switch level {
        case .low:
            rationale = "Current visible evidence does not justify priority sampling."
        case .medium:
            rationale = "Visible features justify targeted follow-up, but grade is unknown."
        case .high:
            rationale = "Priority follow-up is indicated; the image alone cannot confirm grade."
        case .uncertain:
            rationale = "Evidence is insufficient for a reliable economic ranking."
        }

        return AIReportEconomicPotential(
            level: level,
            rationale: rationale,
            possibleDepositType: possibleDepositType
        )
    }

    private static func nextSteps(
        recommendation: String,
        observation: FieldObservation?,
        shouldSave: Bool
    ) -> [AIReportBullet] {
        var points = AIReportTextParser.shortPoints(from: recommendation, maximum: 2)

        if !shouldSave {
            points.append("Retake an overview image with scale and even lighting.")
        } else {
            points.append("Capture overview and close-up images from multiple angles.")
        }
        if observation?.veinsVisible == true || observation?.fracturesVisible == true {
            points.append("Record vein or fracture orientation, width, and host-rock contact.")
        } else {
            points.append("Record sample location, scale, and structural context.")
        }
        points.append("Collect representative material across nearby positions.")
        points.append("Expose a fresh surface before final visual comparison.")

        return unique(points, maximum: 5).map(AIReportBullet.init)
    }

    private static func analyticalMethods(
        minerals: [AIReportMineral],
        observation: FieldObservation?,
        text: String
    ) -> [AIReportAnalyticalMethod] {
        let lowercasedText = text.lowercased()
        let mineralNames = minerals.map(\.name).joined(separator: " ").lowercased()
        let tokens = Set(
            lowercasedText.components(separatedBy: CharacterSet.alphanumerics.inverted)
                .filter { !$0.isEmpty }
        )
        let mayContainMetallicPhase = observation?.reflectiveParticles == true
            || lowercasedText.contains("metallic")
            || lowercasedText.contains("sulfide")
            || mineralNames.contains("sulfide")
            || mineralNames.contains("pyrite")
        let preciousMetalTarget = lowercasedText.contains("gold")
            || lowercasedText.contains("silver")
            || tokens.contains("au")
            || tokens.contains("ag")

        var methods: [AIReportAnalyticalMethod] = [
            AIReportAnalyticalMethod(
                name: "Portable XRF",
                reason: "Rapidly screen Fe, Cu, Pb, Zn, and other detectable elements.",
                priority: "Screen"
            ),
            AIReportAnalyticalMethod(
                name: "XRD",
                reason: "Confirm crystalline mineral phases that a photo cannot distinguish.",
                priority: "Confirm"
            )
        ]

        if mayContainMetallicPhase {
            methods.append(
                AIReportAnalyticalMethod(
                    name: "SEM-EDS",
                    reason: "Identify reflective grains and their local elemental composition.",
                    priority: "Targeted"
                )
            )
        }
        if preciousMetalTarget || mayContainMetallicPhase {
            methods.append(
                AIReportAnalyticalMethod(
                    name: "Fire Assay",
                    reason: "Use when Au or Ag is the target; visual appearance cannot estimate grade.",
                    priority: preciousMetalTarget ? "Priority" : "If Au/Ag target"
                )
            )
        }
        methods.append(
            AIReportAnalyticalMethod(
                name: "ICP-MS",
                reason: "Measure trace elements and confirm multi-element geochemical patterns.",
                priority: "Follow-up"
            )
        )

        return Array(methods.prefix(5))
    }

    private static func confidence(
        overall: Double,
        observation: FieldObservation?,
        mineralCandidates: [AIReportMineral],
        captureMode: CaptureMode?
    ) -> AIReportConfidence {
        let normalizedOverall = normalized(overall)
        let observationCount = [
            cleaned(observation?.texture),
            cleaned(observation?.grainSize),
            cleaned(observation?.grainVisibility),
            cleaned(observation?.weatheringLevel)
        ].compactMap { $0 }.count
        let imageQualityBase: Double
        switch captureMode {
        case .macro: imageQualityBase = 0.54
        case .rock, .microscope: imageQualityBase = 0.72
        case nil: imageQualityBase = 0.55
        }
        let imageQuality = normalized(imageQualityBase + Double(observationCount) * 0.04)
        let isPendingMineral = mineralCandidates.first?.name == "Mineral identification pending"
        let mineralRecognition = isPendingMineral
            ? min(normalizedOverall, 0.3)
            : normalized(mineralCandidates.map(\.likelihood).reduce(0, +) / Double(max(mineralCandidates.count, 1)))

        return AIReportConfidence(
            overall: normalizedOverall,
            metrics: [
                AIReportConfidenceMetric(label: "Image quality", value: imageQuality),
                AIReportConfidenceMetric(label: "Mineral recognition", value: mineralRecognition),
                AIReportConfidenceMetric(label: "Interpretation", value: normalized(normalizedOverall * 0.82)),
                AIReportConfidenceMetric(label: "Recommendations", value: normalized(max(normalizedOverall * 0.9, 0.55)))
            ]
        )
    }

    private static func limitations(
        observation: FieldObservation?,
        hasMineralPredictions: Bool
    ) -> [String] {
        var values = [
            "Image-based screening cannot determine composition or grade.",
            "Lighting, scale, and surface weathering can change visual appearance."
        ]
        if !hasMineralPredictions {
            values.append("Mineral candidates are limited without diagnostic model output.")
        }
        if observation?.veinsVisible == nil || observation?.fracturesVisible == nil {
            values.append("Structural observations are incomplete in the current record.")
        }
        return Array(values.prefix(4))
    }

    private static func captureContext(for session: ScanSession) -> [AIReportDetailRow] {
        var rows = [
            AIReportDetailRow(label: "Mode", value: session.captureMetadata.captureMode.title),
            AIReportDetailRow(label: "Captured", value: session.capturedAt.formatted(date: .abbreviated, time: .shortened)),
            AIReportDetailRow(label: "Source", value: session.source)
        ]
        if let magnification = session.captureMetadata.magnification {
            rows.insert(AIReportDetailRow(label: "Magnification", value: magnification), at: 1)
        }
        return rows
    }

    private static func combinedText(_ values: String?...) -> String {
        values.compactMap(cleaned).joined(separator: ". ")
    }

    private static func cleaned(_ value: String?) -> String? {
        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else {
            return nil
        }
        return value
    }

    private static func unique(_ values: [String], maximum: Int) -> [String] {
        var seen: Set<String> = []
        return values.compactMap { value in
            let cleanedValue = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleanedValue.isEmpty else { return nil }
            let key = cleanedValue.lowercased()
            guard seen.insert(key).inserted else { return nil }
            return cleanedValue
        }
        .prefix(maximum)
        .map { $0 }
    }

    private static func normalized(_ value: Double) -> Double {
        min(max(value, 0), 1)
    }
}

enum AIReportTextParser {
    static func shortPoints(from text: String, maximum: Int = 5) -> [String] {
        guard maximum > 0 else { return [] }

        let separators = CharacterSet(charactersIn: "\n\r•;!?")
        let chunks = text.components(separatedBy: separators)
            .flatMap { sentenceChunk in
                sentenceChunk.components(separatedBy: ". ")
            }

        var seen: Set<String> = []
        var points: [String] = []

        for chunk in chunks {
            let point = compact(stripListPrefix(from: chunk), maximumCharacters: 120)
            guard !point.isEmpty else { continue }
            let key = point.lowercased()
            guard seen.insert(key).inserted else { continue }
            points.append(point.hasSuffix(".") ? point : "\(point).")
            if points.count == maximum { break }
        }

        return points
    }

    private static func stripListPrefix(from text: String) -> String {
        var value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let prefixCharacters = CharacterSet(charactersIn: "0123456789.-–—) ")
        while let scalar = value.unicodeScalars.first, prefixCharacters.contains(scalar) {
            value.removeFirst()
        }
        return value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func compact(_ text: String, maximumCharacters: Int) -> String {
        guard text.count > maximumCharacters else { return text }
        let prefix = text.prefix(maximumCharacters)
        if let finalSpace = prefix.lastIndex(of: " ") {
            return String(prefix[..<finalSpace]) + "…"
        }
        return String(prefix) + "…"
    }
}
