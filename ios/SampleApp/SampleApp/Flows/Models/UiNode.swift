import Foundation

enum UiNodeGroup: String, Decodable, Sendable {
    case `default`
    case password
    case profile
    case oidc
    case code
    case webauthn
    case passkey
    case totp
    case lookupSecret = "lookup_secret"
    case link
    /// Identifier-first login: Kratos returns just the identifier field,
    /// then after submit returns the appropriate second-factor step
    /// (password, passkey, etc.). This is the default login mode in Ory
    /// Network and has been for some time.
    case identifierFirst = "identifier_first"
    case unknown

    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = UiNodeGroup(rawValue: raw) ?? .unknown
    }
}

struct UiNode: Decodable, Sendable {
    let type: String
    let group: UiNodeGroup
    let attributes: UiNodeAttributes
    let messages: [UiText]
    let meta: UiMeta?
}

enum UiNodeAttributes: Sendable {
    case input(UiInputAttributes)
    case anchor(UiAnchorAttributes)
    case text(UiTextAttributes)
    case unknown
}

extension UiNodeAttributes: Decodable {
    enum NodeTypeKeys: String, CodingKey { case nodeType = "node_type" }

    init(from decoder: Decoder) throws {
        let typeContainer = try decoder.container(keyedBy: NodeTypeKeys.self)
        let nodeType = try typeContainer.decode(String.self, forKey: .nodeType)
        let single = try decoder.singleValueContainer()
        switch nodeType {
        case "input":
            self = .input(try single.decode(UiInputAttributes.self))
        case "a":
            self = .anchor(try single.decode(UiAnchorAttributes.self))
        case "text":
            self = .text(try single.decode(UiTextAttributes.self))
        default:
            self = .unknown
        }
    }
}

struct UiInputAttributes: Decodable, Sendable {
    let name: String
    let type: String
    let value: AnyCodable?
    let required: Bool?
    let disabled: Bool?
    let label: UiText?
}

struct UiAnchorAttributes: Decodable, Sendable {
    let href: String
    let title: UiText
    let id: String
}

struct UiTextAttributes: Decodable, Sendable {
    let text: UiText
    let id: String
}

struct UiText: Decodable, Sendable {
    let id: Int
    let text: String
    let type: String?
}

struct UiMeta: Decodable, Sendable {
    let label: UiText?
}

/// Type-safe envelope for primitive `input.value` payloads.
enum AnyCodable: Decodable, Sendable {
    case string(String)
    case bool(Bool)
    case int(Int)
    case double(Double)
    case null

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null; return }
        if let s = try? c.decode(String.self) { self = .string(s); return }
        if let b = try? c.decode(Bool.self)   { self = .bool(b);   return }
        if let i = try? c.decode(Int.self)    { self = .int(i);    return }
        if let d = try? c.decode(Double.self) { self = .double(d); return }
        self = .null
    }

    var stringValue: String {
        switch self {
        case .string(let s): return s
        case .bool(let b):   return String(b)
        case .int(let i):    return String(i)
        case .double(let d): return String(d)
        case .null:          return ""
        }
    }
}
