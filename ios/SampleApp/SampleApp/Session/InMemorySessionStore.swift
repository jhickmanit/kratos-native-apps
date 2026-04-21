import Foundation

/// Test-only session store. Ships in the main target so tests can import it
/// without @testable sharing workarounds.
final class InMemorySessionStore: SessionStore, @unchecked Sendable {
    private let lock = NSLock()
    private var token: String?

    init(initial: String? = nil) { self.token = initial }

    func save(token: String) throws {
        lock.lock(); defer { lock.unlock() }
        self.token = token
    }

    func load() throws -> String? {
        lock.lock(); defer { lock.unlock() }
        return token
    }

    func clear() throws {
        lock.lock(); defer { lock.unlock() }
        token = nil
    }
}
