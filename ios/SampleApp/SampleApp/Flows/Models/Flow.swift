import Foundation

struct Flow: Decodable, Sendable {
    let id: String
    let type: String
    let expiresAt: Date?
    let issuedAt: Date?
    let requestUrl: String?
    let state: String?
    let ui: UiContainer

    enum CodingKeys: String, CodingKey {
        case id, type, state, ui
        case expiresAt = "expires_at"
        case issuedAt = "issued_at"
        case requestUrl = "request_url"
    }
}

struct UiContainer: Decodable, Sendable {
    let action: String
    let method: String
    let nodes: [UiNode]
    let messages: [UiText]?
}
