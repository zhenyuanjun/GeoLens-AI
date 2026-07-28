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
        let reasoning = geologicalReasoning(
            observation: observation,
            interpretation: interpretation
        )
        let alternatives = alternativeHypotheses(
            observation: observation,
            minerals: minerals
        )
        let potential = economicPotential(
            explicitLevel: nil,
            shouldSave: result.shouldSave,
            confidence: result.confidence,
            observation: observation,
            text: combinedText(result.summary, result.reason)
        )
        let executiveSummary = executiveSummary(primary: result.summary, potential: potential)
        let observations = keyObservations(
            observation: observation,
            fallback: result.reason
        )

        return AIReport(
            id: result.id,
            createdAt: result.analyzedAt,
            title: "AI Field Report",
            sampleNumber: session.linkedSampleDraft.sampleNumber,
            source: session.linkedSampleDraft.state == .drafted ? "Saved sample" : "Current analysis",
            representativeImage: session.storedImage.map(RepresentativeImage.init(storedImage:)),
            executiveSummary: executiveSummary,
            disposition: disposition(
                recommendation: result.recommendation,
                shouldSave: result.shouldSave,
                confidence: result.confidence
            ),
            keyObservations: observations,
            geologicalReasoning: reasoning,
            possibleMinerals: minerals,
            geologicalInterpretation: interpretation,
            alternativeHypotheses: alternatives,
            economicPotential: potential,
            uncertainty: uncertainty(confidence: result.confidence, observation: observation),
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
                captureMode: session.captureMetadata.captureMode,
                breakdown: observation?.confidenceBreakdown
            ),
            details: AIReportDetails(
                evidence: supportingEvidence(
                    observation: observation,
                    fallback: result.reason,
                    excluding: [executiveSummary] + observations.map(\.text)
                ),
                limitations: limitations(
                    observation: observation,
                    hasMineralPredictions: !session.suggestedMinerals.isEmpty
                ),
                captureContext: captureContext(for: session)
            )
        )
    }

    static func report(from sample: SamplePreview) -> AIReport {
        let observation = sample.fieldObservation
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
            observation: observation,
            text: combinedText(sample.texture, sample.notes, sample.recommendation)
        )
        let observationFallback = combinedText(
            "Texture: \(sample.texture)",
            "Grain size: \(sample.grainSize)",
            sample.notes
        )
        let interpretation = geologicalInterpretation(
            observation: observation,
            text: combinedText(sample.texture, sample.notes),
            confidence: sample.confidence
        )
        let reasoning = geologicalReasoning(
            observation: observation,
            interpretation: interpretation,
            fallbackText: combinedText(sample.texture, sample.notes)
        )
        let alternatives = alternativeHypotheses(
            observation: observation,
            minerals: minerals.isEmpty ? pendingMineralCandidates() : Array(minerals.prefix(5))
        )
        let executiveSummary = sampleExecutiveSummary(sample: sample, potential: potential)
        let observations = keyObservations(observation: observation, fallback: observationFallback)

        return AIReport(
            id: sample.id,
            createdAt: nil,
            title: "AI Sample Report",
            sampleNumber: sample.sampleNumber,
            source: "Saved sample • \(sample.project)",
            representativeImage: sample.representativeImage,
            executiveSummary: executiveSummary,
            disposition: disposition(
                recommendation: sample.recommendation,
                shouldSave: true,
                confidence: sample.confidence
            ),
            keyObservations: observations,
            geologicalReasoning: reasoning,
            possibleMinerals: minerals.isEmpty ? pendingMineralCandidates() : Array(minerals.prefix(5)),
            geologicalInterpretation: interpretation,
            alternativeHypotheses: alternatives,
            economicPotential: potential,
            uncertainty: uncertainty(confidence: sample.confidence, observation: observation),
            recommendedNextSteps: nextSteps(
                recommendation: sample.recommendation,
                observation: observation,
                shouldSave: true
            ),
            recommendedAnalyticalMethods: analyticalMethods(
                minerals: minerals,
                observation: observation,
                text: combinedText(sample.texture, sample.notes, sample.recommendation)
            ),
            confidence: confidence(
                overall: sample.confidence,
                observation: observation,
                mineralCandidates: minerals,
                captureMode: nil,
                breakdown: observation?.confidenceBreakdown
            ),
            details: AIReportDetails(
                evidence: supportingEvidence(
                    observation: observation,
                    fallback: sample.notes,
                    excluding: [executiveSummary] + observations.map(\.text)
                ),
                limitations: limitations(
                    observation: observation,
                    hasMineralPredictions: !minerals.isEmpty
                ),
                captureContext: [
                    AIReportDetailRow(label: "Project", value: sample.project),
                    AIReportDetailRow(label: "Mine / area", value: sample.mineName),
                    AIReportDetailRow(label: "Sample type", value: sample.sampleType),
                    AIReportDetailRow(label: "Location", value: sample.location)
                ]
            )
        )
    }

    private static func executiveSummary(
        primary: String,
        potential: AIReportEconomicPotential
    ) -> String {
        AIReportTextParser.shortPoints(from: primary, maximum: 1).first
            ?? "\(potential.level.rawValue) field follow-up potential; visual evidence remains preliminary."
    }

    private static func sampleExecutiveSummary(
        sample: SamplePreview,
        potential: AIReportEconomicPotential
    ) -> String {
        if let leadingMineral = sample.minerals.max(by: { $0.confidence < $1.confidence }) {
            return "\(potential.level.rawValue) field follow-up priority. \(leadingMineral.name) is the leading image-based candidate, pending laboratory confirmation."
        }

        return "\(potential.level.rawValue) field follow-up priority based on the recorded visual evidence; mineral identity remains unconfirmed."
    }

    private static func keyObservations(
        observation: FieldObservation?,
        fallback: String
    ) -> [AIReportBullet] {
        var structuredObservations = observation?.keyObservations ?? []
        if structuredObservations.isEmpty, let summary = observation?.aiSummary {
            structuredObservations = AIReportTextParser.sectionPoints(
                titled: ["Key observations", "Visible observations"],
                from: summary,
                maximum: 6
            )
        }
        var points = directObservationPoints(from: structuredObservations)

        if let texture = cleaned(observation?.texture) {
            points.append("Texture: \(texture)")
        }
        if let grainSize = cleaned(observation?.grainSize) {
            points.append("Grain size: \(grainSize)")
        } else if let grainVisibility = cleaned(observation?.grainVisibility) {
            points.append("Grain visibility: \(grainVisibility)")
        }
        if let sorting = cleaned(observation?.sorting) {
            points.append("Sorting: \(sorting)")
        }
        if let roundness = cleaned(observation?.roundness) {
            points.append("Grain shape: \(roundness)")
        }
        if let colors = observation?.dominantColors, !colors.isEmpty {
            points.append("Dominant colors: \(colors.prefix(4).joined(separator: ", "))")
        }
        if let reflectiveParticles = observation?.reflectiveParticles {
            points.append(reflectiveParticles
                ? "Reflective or metallic-looking grains are visible."
                : "No reflective particles are visible in the frame.")
        }
        if let veinsVisible = observation?.veinsVisible {
            points.append(veinsVisible
                ? "Veins are visible in the frame."
                : "No veins are visible in the frame.")
        }
        if let fracturesVisible = observation?.fracturesVisible {
            points.append(fracturesVisible
                ? "Fractures are visible in the frame."
                : "No fractures are visible in the frame.")
        }
        if let crystalBoundariesVisible = observation?.crystalBoundariesVisible {
            points.append(crystalBoundariesVisible
                ? "Crystal boundaries are visible in the frame."
                : "Crystal boundaries are not resolved in the frame.")
        }
        if let weathering = cleaned(observation?.weatheringLevel) {
            points.append("Weathering: \(weathering)")
        }
        if let surfaceCondition = cleaned(observation?.surfaceCondition) {
            points.append("Surface condition: \(surfaceCondition)")
        }

        if points.count < 3 {
            points.append(
                contentsOf: directObservationPoints(
                    from: AIReportTextParser.shortPoints(from: fallback, maximum: 8)
                )
                .prefix(5 - points.count)
            )
        }

        if points.isEmpty {
            points = ["No reliable visible feature was extracted from the current record."]
        }

        return unique(points, maximum: 8).map(AIReportBullet.init)
    }

    private static func directObservationPoints(from values: [String]) -> [String] {
        let interpretationMarkers = [
            "may indicate",
            "might indicate",
            "could indicate",
            "suggests",
            "suggesting",
            "consistent with",
            "interpreted as",
            "mineralization",
            "deposit type",
            "economic potential",
            "ore grade",
            "keep sample",
            "worth saving",
            "follow-up"
        ]

        return values.filter { value in
            let normalizedValue = value.lowercased()
            return !interpretationMarkers.contains(where: normalizedValue.contains)
        }
    }

    private static func disposition(
        recommendation: String,
        shouldSave: Bool,
        confidence: Double
    ) -> AIReportDisposition {
        let normalizedRecommendation = recommendation.lowercased()

        if normalizedRecommendation.contains("discard") {
            return .discard
        }
        if normalizedRecommendation.contains("retake")
            || normalizedRecommendation.contains("recapture") {
            return .retake
        }
        if shouldSave {
            return .keep
        }

        return confidence < 0.2 ? .discard : .retake
    }

    private static func uncertainty(
        confidence: Double,
        observation: FieldObservation?
    ) -> String {
        let prefix = confidence >= 0.7
            ? "The visual pattern is sufficiently clear for field prioritization."
            : "The visual interpretation remains tentative."
        let structuralCaveat = observation?.veinsVisible == nil || observation?.fracturesVisible == nil
            ? " Structural context is incomplete."
            : ""

        return "\(prefix)\(structuralCaveat) Mineral identity, composition, and grade remain unconfirmed."
    }

    private static func supportingEvidence(
        observation: FieldObservation?,
        fallback text: String,
        excluding excludedValues: [String]
    ) -> [String] {
        var reportedEvidence = observation?.supportingEvidence ?? []
        if reportedEvidence.isEmpty, let summary = observation?.aiSummary {
            reportedEvidence = AIReportTextParser.sectionPoints(
                titled: ["Supporting evidence", "Evidence"],
                from: summary,
                maximum: 6
            )
        }
        let structuredEvidence = unique(reportedEvidence, maximum: 6)
        if !structuredEvidence.isEmpty {
            return structuredEvidence
        }

        var derived: [String] = []
        if observation?.reflectiveParticles == true {
            derived.append("Metallic or bright reflectance supports considering an opaque mineral phase.")
        }
        if observation?.veinsVisible == true {
            derived.append("Visible veining supports evaluating a fracture-controlled fluid pathway.")
        }
        if observation?.fracturesVisible == true {
            derived.append("The fracture pattern provides a possible pathway for alteration or weathering.")
        }
        if let weathering = cleaned(observation?.weatheringLevel) {
            derived.append("The recorded \(weathering.lowercased()) weathering state informs how closely the surface may represent fresh rock.")
        }
        if let texture = cleaned(observation?.texture) {
            derived.append("The visible \(texture.lowercased()) texture supports the broad textural interpretation.")
        }
        if !derived.isEmpty {
            return unique(derived, maximum: 6)
        }

        let excluded = Set(excludedValues.map {
            $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        })
        let points = AIReportTextParser.shortPoints(from: text, maximum: 5).filter {
            !excluded.contains($0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
        }

        return points.isEmpty
            ? ["The interpretation is based only on the recorded visible features and capture context."]
            : points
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

    private static func geologicalReasoning(
        observation: FieldObservation?,
        interpretation: [AIReportBullet],
        fallbackText: String = ""
    ) -> [AIReportBullet] {
        var reportedReasoning = observation?.geologicalReasoning ?? []
        if reportedReasoning.isEmpty, let summary = observation?.aiSummary {
            reportedReasoning = AIReportTextParser.sectionPoints(
                titled: ["Geological reasoning", "Reasoning"],
                from: summary,
                maximum: 5
            )
        }
        let structured = unique(reportedReasoning, maximum: 5)
        if !structured.isEmpty {
            return structured.map(AIReportBullet.init)
        }

        let lowercasedText = fallbackText.lowercased()
        var points: [String] = []

        if observation?.reflectiveParticles == true || lowercasedText.contains("reflect") || lowercasedText.contains("metallic") {
            points.append("Metallic reflectance permits consideration of an opaque mineral phase, but reflectance alone is not diagnostic of a mineral species.")
        }
        if observation?.veinsVisible == true || lowercasedText.contains("vein") {
            points.append("Material occupying a visible vein may record fluid movement, although the image cannot establish the fluid source or timing.")
        }
        if observation?.fracturesVisible == true || lowercasedText.contains("fracture") {
            points.append("Visible fractures provide pathways where later fluids or weathering could modify the sample surface.")
        }
        if cleaned(observation?.weatheringLevel) != nil || lowercasedText.contains("weather") || lowercasedText.contains("oxid") {
            points.append("Surface weathering can change color and luster, so the photographed surface may not represent fresh-rock mineral relationships.")
        }
        if points.isEmpty, let interpretationPoint = interpretation.first?.text {
            points.append("The recorded texture and color provide field-screening context for the tentative interpretation, but they are not independently diagnostic.")
            if interpretationPoint.lowercased().contains("tentative") {
                points.append("The lack of a diagnostic visible feature keeps the interpretation broad and tentative.")
            }
        }

        return unique(points, maximum: 5).map(AIReportBullet.init)
    }

    private static func geologicalInterpretation(
        observation: FieldObservation?,
        text: String,
        confidence: Double
    ) -> [AIReportBullet] {
        var reportedInterpretation = observation?.aiInterpretation ?? []
        if reportedInterpretation.isEmpty, let summary = observation?.aiSummary {
            reportedInterpretation = AIReportTextParser.sectionPoints(
                titled: ["AI interpretation", "Possible interpretation", "Interpretation"],
                from: summary,
                maximum: 4
            )
        }
        let structured = unique(reportedInterpretation, maximum: 4)
        if !structured.isEmpty {
            return structured.map(AIReportBullet.init)
        }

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

    private static func alternativeHypotheses(
        observation: FieldObservation?,
        minerals: [AIReportMineral]
    ) -> [AIReportAlternativeHypothesis] {
        let structured = observation?.alternativeHypotheses ?? []
        if !structured.isEmpty {
            return uniqueHypotheses(
                structured.map {
                    AIReportAlternativeHypothesis(
                        name: tentativeHypothesisName($0.name),
                        explanation: $0.explanation
                    )
                },
                maximum: 4
            )
        }

        var hypotheses = minerals
            .filter { $0.name != "Mineral identification pending" }
            .map {
                AIReportAlternativeHypothesis(
                    name: tentativeHypothesisName($0.name),
                    explanation: $0.basis
                )
            }

        if observation?.reflectiveParticles == true {
            hypotheses.append(
                AIReportAlternativeHypothesis(
                    name: "Possible opaque sulfide",
                    explanation: "Metallic reflectance could fit a sulfide phase, but color, hardness, streak, and composition are not established."
                )
            )
            hypotheses.append(
                AIReportAlternativeHypothesis(
                    name: "Possible magnetite or other oxide",
                    explanation: "An opaque reflective oxide can resemble sulfide minerals in an image; magnetism and compositional testing would help separate them."
                )
            )
            hypotheses.append(
                AIReportAlternativeHypothesis(
                    name: "Possible graphite",
                    explanation: "Graphite can appear dark and reflective; streak, hardness, and fresh-surface observations are needed to evaluate this alternative."
                )
            )
        }

        if hypotheses.isEmpty {
            hypotheses.append(
                AIReportAlternativeHypothesis(
                    name: "Unresolved weathered or altered phase",
                    explanation: "The visible color and texture are non-diagnostic, and a fresh surface or compositional test is needed before naming a mineral phase."
                )
            )
        }

        return uniqueHypotheses(hypotheses, maximum: 4)
    }

    private static func tentativeHypothesisName(_ value: String) -> String {
        let cleanedValue = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanedValue.lowercased().hasPrefix("possible ") else {
            return cleanedValue
        }
        return "Possible \(cleanedValue)"
    }

    private static func uniqueHypotheses(
        _ values: [AIReportAlternativeHypothesis],
        maximum: Int
    ) -> [AIReportAlternativeHypothesis] {
        var seen: Set<String> = []
        return values.filter {
            seen.insert($0.name.lowercased()).inserted
        }
        .prefix(maximum)
        .map { $0 }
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
        var points = unique(observation?.recommendedNextSteps ?? [], maximum: 5)
        if points.isEmpty {
            points = AIReportTextParser.shortPoints(from: recommendation, maximum: 2)
        }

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
        captureMode: CaptureMode?,
        breakdown: FieldConfidenceBreakdown?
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
        let observationConfidence = normalized(
            breakdown?.observationConfidence ?? imageQuality
        )
        let interpretationConfidence = normalized(
            breakdown?.interpretationConfidence ?? normalizedOverall * 0.82
        )
        let mineralIdentificationConfidence = normalized(
            breakdown?.mineralIdentificationConfidence ?? mineralRecognition
        )
        let economicAssessmentConfidence = normalized(
            breakdown?.economicAssessmentConfidence ?? min(normalizedOverall * 0.45, 0.4)
        )

        return AIReportConfidence(
            overall: normalizedOverall,
            metrics: [
                AIReportConfidenceMetric(label: "Observation Confidence", value: observationConfidence),
                AIReportConfidenceMetric(label: "Interpretation Confidence", value: interpretationConfidence),
                AIReportConfidenceMetric(label: "Mineral Identification Confidence", value: mineralIdentificationConfidence),
                AIReportConfidenceMetric(label: "Economic Assessment Confidence", value: economicAssessmentConfidence)
            ]
        )
    }

    private static func limitations(
        observation: FieldObservation?,
        hasMineralPredictions: Bool
    ) -> [String] {
        var reportedLimitations = observation?.limitations ?? []
        if reportedLimitations.isEmpty, let summary = observation?.aiSummary {
            reportedLimitations = AIReportTextParser.sectionPoints(
                titled: ["Limitations", "Image limitations", "Image quality"],
                from: summary,
                maximum: 6
            )
        }
        let structured = unique(reportedLimitations, maximum: 6)
        if !structured.isEmpty {
            return structured
        }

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
    private static let sectionTitles = [
        "key observations",
        "visible observations",
        "geological reasoning",
        "reasoning",
        "ai interpretation",
        "possible interpretation",
        "interpretation",
        "supporting evidence",
        "evidence",
        "limitations",
        "image limitations",
        "image quality",
        "alternative hypotheses",
        "recommended actions",
        "recommended next steps",
        "decision support"
    ]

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

    static func sectionPoints(
        titled requestedTitles: [String],
        from text: String,
        maximum: Int = 5
    ) -> [String] {
        guard maximum > 0 else { return [] }

        let normalizedRequestedTitles = requestedTitles.map {
            $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        }
        let lines = text.components(separatedBy: .newlines)
        var sectionLines: [String] = []
        var isInRequestedSection = false

        for line in lines {
            let cleanedLine = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleanedLine.isEmpty else { continue }

            if let heading = sectionHeading(in: cleanedLine) {
                if normalizedRequestedTitles.contains(heading.title) {
                    isInRequestedSection = true
                    if !heading.remainder.isEmpty {
                        sectionLines.append(heading.remainder)
                    }
                } else if isInRequestedSection {
                    break
                }
                continue
            }

            if isInRequestedSection {
                sectionLines.append(cleanedLine)
            }
        }

        return shortPoints(from: sectionLines.joined(separator: "\n"), maximum: maximum)
    }

    private static func sectionHeading(in line: String) -> (title: String, remainder: String)? {
        let normalizedLine = line.lowercased()
        for title in sectionTitles {
            let prefix = "\(title):"
            guard normalizedLine.hasPrefix(prefix) else { continue }
            let remainderStart = line.index(line.startIndex, offsetBy: prefix.count)
            let remainder = line[remainderStart...].trimmingCharacters(in: .whitespacesAndNewlines)
            return (title, remainder)
        }
        return nil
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
