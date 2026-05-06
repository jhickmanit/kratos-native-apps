import Foundation
import os
@testable import SampleApp

/// Captures the path + JSON body of the last `post(...)` call so wire-format
/// tests can assert without a real network round-trip. Returns whatever
/// fixture response the test pre-loads.
///
/// `@unchecked Sendable` because `Error` (in the response queue) is a
/// non-Sendable existential in Swift 6. All mutable state is protected by
/// `OSAllocatedUnfairLock`, which is safe to use from async contexts (it
/// does not suspend the caller, unlike NSLock).
final class RecordingOryClient: OryClient, @unchecked Sendable {
    private struct State: @unchecked Sendable {
        var lastPath: String?
        var lastBodyData: Data?
        var responseQueue: [Result<Data, Error>] = []
    }
    private let state = OSAllocatedUnfairLock(initialState: State())

    var lastPath: String? { state.withLock { $0.lastPath } }
    /// Deserializes the last recorded request body on-demand.
    var lastBodyJSON: [String: Any]? {
        guard let data = state.withLock({ $0.lastBodyData }) else { return nil }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

    /// Preload a JSON-encoded success response for the next `post(...)`.
    func enqueueSuccess(_ json: [String: Any]) {
        let data = try! JSONSerialization.data(withJSONObject: json)
        state.withLock { $0.responseQueue.append(.success(data)) }
    }

    /// Preload an error for the next `post(...)`.
    func enqueueFailure(_ error: Error) {
        state.withLock { $0.responseQueue.append(.failure(error)) }
    }

    init() {
        super.init(baseURL: URL(string: "https://recording.invalid")!, session: .shared)
    }

    override func post<Body: Encodable, T: Decodable>(
        _ path: String, body: Body, sessionToken: String? = nil
    ) async throws -> T {
        let bodyData = try JSONEncoder.kratos.encode(body)
        let next: Result<Data, Error>? = state.withLock { s in
            s.lastPath = path
            s.lastBodyData = bodyData
            return s.responseQueue.isEmpty ? nil : s.responseQueue.removeFirst()
        }
        switch next {
        case .success(let data): return try JSONDecoder.kratos.decode(T.self, from: data)
        case .failure(let err):  throw err
        case .none:
            throw NSError(domain: "RecordingOryClient", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "no response queued"])
        }
    }
}
