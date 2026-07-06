import Foundation

/// Errors surfaced by `HelperClient`.
public enum HelperClientError: Error, LocalizedError {
    case connectionFailed(String)

    public var errorDescription: String? {
        switch self {
        case .connectionFailed(let reason): return "Helper connection failed: \(reason)"
        }
    }
}

/// XPC client for the privileged helper. One instance per connection.
public final class HelperClient {
    private let connection: NSXPCConnection

    /// - Parameter requireSignature: pin the helper's code signature to our team.
    ///   Leave on except when debugging unsigned local builds.
    public init(requireSignature: Bool = true) {
        // `.privileged` = connect to a LaunchDaemon's mach service (root domain).
        connection = NSXPCConnection(
            machServiceName: HelperConstants.machServiceName,
            options: .privileged
        )
        connection.remoteObjectInterface = NSXPCInterface(with: HelperXPCProtocol.self)
        if requireSignature, #available(macOS 13.0, *) {
            connection.setCodeSigningRequirement(HelperConstants.signingRequirement)
        }
        connection.resume()
    }

    deinit {
        connection.invalidate()
    }

    private func proxy(_ onError: @escaping (Error) -> Void) -> HelperXPCProtocol? {
        connection.remoteObjectProxyWithErrorHandler(onError) as? HelperXPCProtocol
    }

    /// Ask the helper for its version (also serves as a health check).
    public func version() async throws -> String {
        try await withCheckedThrowingContinuation { cont in
            let done = CompletionGuard(cont)
            guard let proxy = proxy({ done.fail($0) }) else {
                return done.fail(HelperClientError.connectionFailed("no proxy"))
            }
            proxy.version { done.succeed($0) }
        }
    }

    /// Run `/usr/sbin/purge` as root. Returns (exit code, combined output).
    public func purge() async throws -> (exitCode: Int32, output: String) {
        try await withCheckedThrowingContinuation { cont in
            let done = CompletionGuard(cont)
            guard let proxy = proxy({ done.fail($0) }) else {
                return done.fail(HelperClientError.connectionFailed("no proxy"))
            }
            proxy.purge { code, output in done.succeed((code, output)) }
        }
    }
}

/// Ensures a continuation is resumed exactly once even if XPC calls both the
/// reply block and the error handler (or neither path is obviously exclusive).
private final class CompletionGuard<T>: @unchecked Sendable {
    private var continuation: CheckedContinuation<T, Error>?
    private let lock = NSLock()

    init(_ continuation: CheckedContinuation<T, Error>) {
        self.continuation = continuation
    }

    private func take() -> CheckedContinuation<T, Error>? {
        lock.lock()
        defer { lock.unlock() }
        let c = continuation
        continuation = nil
        return c
    }

    func succeed(_ value: T) { take()?.resume(returning: value) }
    func fail(_ error: Error) { take()?.resume(throwing: error) }
}
