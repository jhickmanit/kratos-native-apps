import Foundation
@testable import SampleApp

/// Captures the path + JSON body of the last `post(...)` call so wire-format
/// tests can assert without a real network round-trip. Returns whatever
/// fixture response the test pre-loads.
final class RecordingOryClient: OryClient, @unchecked Sendable {
    private let lock = NSLock()
    private var _lastPath: String?
    private var _lastBodyJSON: [String: Any]?
    private var responseQueue: [Result<Data, Error>] = []

    var lastPath: String? { lock.lock(); defer { lock.unlock() }; return _lastPath }
    var lastBodyJSON: [String: Any]? { lock.lock(); defer { lock.unlock() }; return _lastBodyJSON }

    /// Preload a JSON-encoded success response for the next `post(...)`.
    func enqueueSuccess(_ json: [String: Any]) {
        let data = try! JSONSerialization.data(withJSONObject: json)
        lock.lock(); responseQueue.append(.success(data)); lock.unlock()
    }

    /// Preload an error for the next `post(...)`.
    func enqueueFailure(_ error: Error) {
        lock.lock(); responseQueue.append(.failure(error)); lock.unlock()
    }

    init() {
        super.init(baseURL: URL(string: "https://recording.invalid")!, session: .shared)
    }

    override func post<Body: Encodable, T: Decodable>(
        _ path: String, body: Body, sessionToken: String? = nil
    ) async throws -> T {
        let bodyData = try JSONEncoder.kratos.encode(body)
        let bodyJSON = try JSONSerialization.jsonObject(with: bodyData) as? [String: Any]
        lock.lock()
        _lastPath = path
        _lastBodyJSON = bodyJSON
        let next = responseQueue.isEmpty ? nil : responseQueue.removeFirst()
        lock.unlock()
        switch next {
        case .success(let data): return try JSONDecoder.kratos.decode(T.self, from: data)
        case .failure(let err):  throw err
        case .none:
            throw NSError(domain: "RecordingOryClient", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "no response queued"])
        }
    }
}
