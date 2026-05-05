import Foundation
import CryptoKit

/// A pair: the raw nonce we ask the OIDC provider to embed in the id_token,
/// and its SHA-256 hex. Google's iOS SDK accepts the SHA-256 hex as the
/// `nonce` parameter and embeds it (literally, no further hashing) into the
/// JWT's `nonce` claim. So we pass `sha256Hex` to `GIDSignIn.signIn` AND to
/// Kratos's `id_token_nonce` field — they must match byte-for-byte.
///
/// The single-value design exists to prevent the most common bug on this
/// flow: passing `raw` to Kratos and `sha256Hex` to Google.
struct RawNonce: Sendable, Equatable {
    let raw: String
    let sha256Hex: String

    /// Designated initializer — useful for tests with known inputs.
    init(raw: String) {
        self.raw = raw
        let digest = SHA256.hash(data: Data(raw.utf8))
        self.sha256Hex = digest.map { String(format: "%02x", $0) }.joined()
    }

    /// Generate a fresh nonce backed by a random UUID.
    static func generate() -> RawNonce {
        RawNonce(raw: UUID().uuidString)
    }
}
