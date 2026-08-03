import Foundation

enum AppFailureContext: Equatable {
    case analysis
    case capture
    case delete
    case loading
    case localStorage
    case photoImport
    case reports
    case save
    case upload
    case unknown
}

enum AppFailureKind: Equatable {
    case quotaExceeded
    case noInternet
    case backendUnavailable
    case requestTimedOut
    case analysisTimedOut
    case invalidAIResponse
    case responseMismatch
    case saveFailed
    case uploadFailed
    case imageTooLarge
    case unsupportedImage
    case serverError
    case cameraPermissionDenied
    case captureFailed
    case localStorageFailed
    case unknown
}

struct AppFailure: Error, Equatable {
    let kind: AppFailureKind
    let context: AppFailureContext

    init(kind: AppFailureKind, context: AppFailureContext) {
        self.kind = kind
        self.context = context
    }

    var title: String {
        switch kind {
        case .quotaExceeded:
            return "Monthly AI limit reached"
        case .noInternet:
            return "No internet connection"
        case .backendUnavailable:
            return "Service unavailable"
        case .requestTimedOut:
            return "Request took too long"
        case .analysisTimedOut:
            return "Analysis took too long"
        case .invalidAIResponse:
            return "Analysis could not be read"
        case .responseMismatch:
            return "Information could not be loaded"
        case .saveFailed:
            return "Sample was not saved"
        case .uploadFailed:
            return "Photo was not uploaded"
        case .imageTooLarge:
            return "Photo is too large"
        case .unsupportedImage:
            return "Photo is not supported"
        case .serverError:
            return "Something went wrong on the server"
        case .cameraPermissionDenied:
            return "Camera access is off"
        case .captureFailed:
            return "Photo could not be captured"
        case .localStorageFailed:
            return "Photo could not be stored"
        case .unknown:
            switch context {
            case .analysis:
                return "Analysis stopped"
            case .reports:
                return "Reports could not be refreshed"
            case .save, .upload:
                return "Sample was not saved"
            case .capture, .photoImport:
                return "Photo could not be prepared"
            case .delete:
                return "Sample was not deleted"
            case .loading:
                return "Information could not be loaded"
            case .localStorage:
                return "Work could not be stored"
            case .unknown:
                return "Something went wrong"
            }
        }
    }

    var message: String {
        switch kind {
        case .quotaExceeded:
            return "You have used all available AI analyses for your current plan."
        case .noInternet:
            return "GeoLens AI could not reach the service. Your current photo, notes, and report are still available."
        case .backendUnavailable:
            return "The GeoLens AI service is temporarily unavailable. Your work has not been discarded."
        case .requestTimedOut:
            return "The service did not respond in time. Your work is still available."
        case .analysisTimedOut:
            return "The analysis did not finish in the expected time. The captured photo and field notes are still here."
        case .invalidAIResponse:
            return "The analysis service returned a result GeoLens AI could not use. The captured photo and notes are still here."
        case .responseMismatch:
            return "The service returned information in an unexpected format. Existing work remains available."
        case .saveFailed:
            return "The sample record could not be saved. The photo, report, and entered details are still available."
        case .uploadFailed:
            return "The sample photo could not be uploaded. The local photo, report, and sample details are still available."
        case .imageTooLarge:
            return "This image is larger than the 15 MB upload limit."
        case .unsupportedImage:
            return "GeoLens AI can use JPEG, PNG, or HEIC images."
        case .serverError:
            return "The service could not complete this request. Your current work has not been discarded."
        case .cameraPermissionDenied:
            return "GeoLens AI needs camera access to take a field photo. Photo import is still available."
        case .captureFailed:
            return "The camera did not return a usable photo."
        case .localStorageFailed:
            return "GeoLens AI could not safely store this photo on the device."
        case .unknown:
            switch context {
            case .analysis:
                return "The analysis could not finish. The captured photo and notes are still here."
            case .reports:
                return "Saved reports could not be refreshed. Your current unsaved report remains available."
            case .save, .upload:
                return "The sample could not be saved. The photo, report, and entered details are still available."
            case .capture:
                return "The camera could not prepare a field photo."
            case .photoImport:
                return "The selected photo could not be imported."
            case .delete:
                return "The account was not deleted."
            case .loading:
                return "The latest information could not be loaded."
            case .localStorage:
                return "GeoLens AI could not safely store the latest change on this device."
            case .unknown:
                return "GeoLens AI could not complete that action. Your existing work has not been discarded."
            }
        }
    }

    var recoverySuggestion: String {
        switch kind {
        case .quotaExceeded:
            return "View your account plan or cancel and continue without running analysis."
        case .noInternet:
            return "Check Wi-Fi or cellular data, then try again."
        case .backendUnavailable, .serverError:
            return "Try again in a moment. If it keeps happening, come back later."
        case .requestTimedOut:
            return "Check your connection and try again."
        case .analysisTimedOut, .invalidAIResponse:
            return "Retry analysis, or return to Scan to use a different photo."
        case .responseMismatch:
            return "Try again. If it keeps happening, update the app or come back later."
        case .saveFailed, .uploadFailed:
            return "Retry the save when the connection is stable, or go back and keep working."
        case .imageTooLarge:
            return "Retake the photo at a lower resolution or choose a smaller image."
        case .unsupportedImage:
            return "Retake the photo or choose a JPEG, PNG, or HEIC image."
        case .cameraPermissionDenied:
            return "Allow Camera access in Settings, then return here and try again."
        case .captureFailed:
            return "Hold the device steady and retake the photo, or import one from Photos."
        case .localStorageFailed:
            return "Check available device storage, then retake or import the photo."
        case .unknown:
            switch context {
            case .analysis:
                return "Retry analysis, or return to Scan to use a different photo."
            case .capture, .photoImport:
                return "Try again, retake the photo, or choose another image."
            case .delete:
                return "Try deleting the account again later."
            case .reports, .loading:
                return "Check your connection and try again."
            case .save, .upload:
                return "Retry the save when you are ready."
            case .localStorage:
                return "Check available device storage and try again."
            case .unknown:
                return "Try again. If it keeps happening, come back later."
            }
        }
    }

    var primaryActionTitle: String {
        switch kind {
        case .quotaExceeded:
            return "View Plan"
        case .analysisTimedOut, .invalidAIResponse:
            return "Retry Analysis"
        case .saveFailed, .uploadFailed:
            return "Retry Save"
        case .imageTooLarge, .unsupportedImage:
            return "Choose Another Photo"
        case .cameraPermissionDenied:
            return "Open Settings"
        case .captureFailed, .localStorageFailed:
            return "Retake Photo"
        case .noInternet:
            return "Try Again"
        case .backendUnavailable, .requestTimedOut, .responseMismatch, .serverError, .unknown:
            switch context {
            case .analysis:
                return "Retry Analysis"
            case .save, .upload:
                return "Retry Save"
            default:
                return "Try Again"
            }
        }
    }

    var displayMessage: String {
        "\(message) \(recoverySuggestion)"
    }

    static func presenting(_ error: Error, context: AppFailureContext) -> AppFailure {
        if let failure = error as? AppFailure {
            return failure
        }

        if let contextualError = error as? ContextualFailureProviding {
            return presenting(
                contextualError.underlyingFailure,
                context: contextualError.failureContext
            )
        }

        if error is OperationTimeoutError {
            let kind: AppFailureKind
            switch context {
            case .analysis:
                kind = .analysisTimedOut
            case .capture, .photoImport:
                kind = .captureFailed
            case .localStorage:
                kind = .localStorageFailed
            case .delete, .loading, .reports, .save, .upload, .unknown:
                kind = .requestTimedOut
            }
            return AppFailure(kind: kind, context: context)
        }

        if let accountError = error as? AccountError {
            switch accountError {
            case .quotaExceeded:
                return AppFailure(kind: .quotaExceeded, context: context)
            case .signInUnavailable, .missingAppleSubject, .invalidIdentityToken:
                return AppFailure(kind: .unknown, context: context)
            }
        }

        if let apiError = error as? APIError {
            return presenting(apiError, context: context)
        }

        if let urlError = error as? URLError {
            return presenting(urlErrorCode: urlError.code, context: context)
        }

        return AppFailure(kind: defaultKind(for: context), context: context)
    }

    private static func presenting(_ error: APIError, context: AppFailureContext) -> AppFailure {
        switch error {
        case .invalidURL:
            return AppFailure(kind: .backendUnavailable, context: context)
        case .encodingFailed:
            return AppFailure(kind: defaultKind(for: context), context: context)
        case .decodingFailed:
            return AppFailure(kind: .responseMismatch, context: context)
        case .transport(let code):
            guard let code else {
                return AppFailure(kind: .backendUnavailable, context: context)
            }
            return presenting(urlErrorCode: URLError.Code(rawValue: code), context: context)
        case .invalidResponse:
            return AppFailure(kind: .responseMismatch, context: context)
        case .requestFailed(let statusCode, let message):
            let kind: AppFailureKind
            switch statusCode {
            case 408:
                kind = context == .analysis ? .analysisTimedOut : .requestTimedOut
            case 413:
                kind = .imageTooLarge
            case 415:
                kind = .unsupportedImage
            case 422:
                kind = .responseMismatch
            case 429:
                kind = .quotaExceeded
            case 502 where context == .analysis && message?.localizedCaseInsensitiveContains("unreadable") == true:
                kind = .invalidAIResponse
            case 502, 503:
                kind = .backendUnavailable
            case 504:
                kind = context == .analysis ? .analysisTimedOut : .requestTimedOut
            case 500...599:
                kind = .serverError
            default:
                kind = defaultKind(for: context)
            }
            return AppFailure(kind: kind, context: context)
        }
    }

    private static func presenting(
        urlErrorCode: URLError.Code,
        context: AppFailureContext
    ) -> AppFailure {
        let kind: AppFailureKind

        switch urlErrorCode {
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff:
            kind = .noInternet
        case .timedOut:
            kind = context == .analysis ? .analysisTimedOut : .requestTimedOut
        case .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed:
            kind = .backendUnavailable
        default:
            kind = defaultKind(for: context)
        }

        return AppFailure(kind: kind, context: context)
    }

    private static func defaultKind(for context: AppFailureContext) -> AppFailureKind {
        switch context {
        case .save:
            return .saveFailed
        case .upload:
            return .uploadFailed
        case .capture:
            return .captureFailed
        case .localStorage:
            return .localStorageFailed
        case .analysis, .delete, .loading, .photoImport, .reports, .unknown:
            return .unknown
        }
    }
}

extension AppFailure: LocalizedError {
    var errorDescription: String? {
        displayMessage
    }
}

protocol ContextualFailureProviding {
    var underlyingFailure: Error { get }
    var failureContext: AppFailureContext { get }
}

struct ContextualFailure: Error, ContextualFailureProviding {
    let underlyingFailure: Error
    let failureContext: AppFailureContext
}
