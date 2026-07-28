import Foundation

struct OperationTimeoutError: Error, Equatable {}

func withTimeout<Value>(
    seconds: TimeInterval,
    operation: @escaping () async throws -> Value
) async throws -> Value {
    try await withThrowingTaskGroup(of: Value.self) { group in
        group.addTask {
            try await operation()
        }
        group.addTask {
            let nanoseconds = UInt64(max(seconds, 0) * 1_000_000_000)
            try await Task.sleep(nanoseconds: nanoseconds)
            throw OperationTimeoutError()
        }

        guard let result = try await group.next() else {
            throw OperationTimeoutError()
        }

        group.cancelAll()
        return result
    }
}
