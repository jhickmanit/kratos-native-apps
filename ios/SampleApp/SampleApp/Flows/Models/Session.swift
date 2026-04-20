import Foundation

struct Session: Decodable, Sendable {
    let id: String
    let active: Bool
    let identity: Identity
    let expiresAt: Date?
    let authenticatedAt: Date?
    let authenticatorAssuranceLevel: String?

    enum CodingKeys: String, CodingKey {
        case id, active, identity
        case expiresAt = "expires_at"
        case authenticatedAt = "authenticated_at"
        case authenticatorAssuranceLevel = "authenticator_assurance_level"
    }
}

struct Identity: Decodable, Sendable {
    let id: String
    let traits: IdentityTraits
}

struct IdentityTraits: Codable, Sendable, Equatable {
    let email: String
    let name: Name?
    let newsletter: Bool?
    let enterprise: Bool?

    struct Name: Codable, Sendable, Equatable {
        let first: String?
        let last: String?
    }
}

struct SessionTokenEnvelope: Decodable, Sendable {
    let sessionToken: String
    let session: Session

    enum CodingKeys: String, CodingKey {
        case sessionToken = "session_token"
        case session
    }
}
