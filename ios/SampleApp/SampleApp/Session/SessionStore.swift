import Foundation

protocol SessionStore: Sendable {
    func save(token: String) throws
    func load() throws -> String?
    func clear() throws
}

enum SessionStoreError: Error, Sendable {
    case unexpectedKeychainStatus(OSStatus)
    case dataCorruption
}
