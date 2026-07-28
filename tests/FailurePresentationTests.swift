import Foundation

@main
struct FailurePresentationTests {
    static func main() async throws {
        let cases: [(String, AppFailure, AppFailureKind)] = [
            (
                "no internet",
                AppFailure.presenting(
                    APIError.transport(URLError.notConnectedToInternet.rawValue),
                    context: .analysis
                ),
                .noInternet
            ),
            (
                "backend unavailable",
                AppFailure.presenting(
                    APIError.transport(URLError.cannotConnectToHost.rawValue),
                    context: .loading
                ),
                .backendUnavailable
            ),
            (
                "request timeout",
                AppFailure.presenting(
                    APIError.transport(URLError.timedOut.rawValue),
                    context: .loading
                ),
                .requestTimedOut
            ),
            (
                "OpenAI timeout",
                AppFailure.presenting(
                    APIError.requestFailed(statusCode: 504, message: "provider timeout details"),
                    context: .analysis
                ),
                .analysisTimedOut
            ),
            (
                "invalid AI response",
                AppFailure.presenting(
                    APIError.requestFailed(
                        statusCode: 502,
                        message: "Analysis returned an unreadable result. Try again."
                    ),
                    context: .analysis
                ),
                .invalidAIResponse
            ),
            (
                "parser/schema mismatch",
                AppFailure.presenting(APIError.decodingFailed, context: .analysis),
                .responseMismatch
            ),
            (
                "save failure",
                AppFailure.presenting(TestError(), context: .save),
                .saveFailed
            ),
            (
                "upload failure",
                AppFailure.presenting(
                    ContextualFailure(
                        underlyingFailure: TestError(),
                        failureContext: .upload
                    ),
                    context: .save
                ),
                .uploadFailed
            ),
            (
                "image too large",
                AppFailure.presenting(
                    APIError.requestFailed(statusCode: 413, message: "internal limit details"),
                    context: .upload
                ),
                .imageTooLarge
            ),
            (
                "unsupported image",
                AppFailure.presenting(
                    APIError.requestFailed(statusCode: 415, message: "internal parser details"),
                    context: .upload
                ),
                .unsupportedImage
            ),
            (
                "server error",
                AppFailure.presenting(
                    APIError.requestFailed(statusCode: 500, message: "database password"),
                    context: .loading
                ),
                .serverError
            ),
            (
                "unknown error",
                AppFailure.presenting(TestError(), context: .unknown),
                .unknown
            ),
        ]

        for (name, failure, expectedKind) in cases {
            try expect(failure.kind == expectedKind, "\(name) mapped to \(failure.kind)")
            try expect(!failure.title.isEmpty, "\(name) did not provide what happened")
            try expect(!failure.recoverySuggestion.isEmpty, "\(name) did not provide a next step")
            try expect(!failure.primaryActionTitle.isEmpty, "\(name) did not provide a recovery action")
            try expect(
                !failure.displayMessage.localizedCaseInsensitiveContains("database password"),
                "\(name) exposed a technical exception"
            )
            try expect(
                !failure.displayMessage.localizedCaseInsensitiveContains("provider timeout details"),
                "\(name) exposed provider details"
            )
        }

        do {
            _ = try await withTimeout(seconds: 0.01) {
                try await Task.sleep(nanoseconds: 1_000_000_000)
                return true
            }
            throw TestFailure(message: "bounded operation did not time out")
        } catch is OperationTimeoutError {
            // Expected: the loading operation ends with a recoverable timeout.
        }

        try expect(APIEndpoint.listSamples(projectID: nil).timeoutInterval == 20, "default request timeout changed")
        try expect(APIEndpoint.uploadSamplePhoto(sampleID: UUID()).timeoutInterval == 30, "upload timeout changed")
        try expect(APIEndpoint.analyzeFieldObservation.timeoutInterval == 60, "analysis timeout changed")

        print("Validated 12 user-facing failure states and bounded operation timeouts.")
    }

    private static func expect(_ condition: @autoclosure () -> Bool, _ message: String) throws {
        guard condition() else {
            throw TestFailure(message: message)
        }
    }
}

private struct TestError: Error {}

private struct TestFailure: Error, CustomStringConvertible {
    let message: String
    var description: String { message }
}
