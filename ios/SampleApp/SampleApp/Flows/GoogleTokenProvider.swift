import Foundation
import UIKit
import GoogleSignIn

/// What we get back from a successful Google sign-in: the id_token JWT and
/// the nonce we asked Google to embed (so we submit the SAME value to
/// Kratos's `id_token_nonce`).
struct GoogleIDToken: Sendable, Equatable {
    let jwt: String
    let nonce: RawNonce
}

/// Production code paths use `GIDSignIn`. Tests inject a stub so the
/// account-chooser UI doesn't appear.
protocol GoogleTokenProvider: Sendable {
    @MainActor
    func requestIDToken(presenter: UIViewController?, nonce: RawNonce) async throws -> GoogleIDToken
}

/// Real provider. Calls `GIDSignIn.sharedInstance.signIn(withPresenting:hint:additionalScopes:nonce:)`
/// passing `nonce.sha256Hex` — Google embeds this verbatim into the JWT's
/// `nonce` claim. The same value goes into `id_token_nonce` on the Kratos
/// submit (hence the single `RawNonce` round-trip).
struct GIDSignInTokenProvider: GoogleTokenProvider {
    let clientID: String

    init(clientID: String = Secrets.googleIosClientId) {
        self.clientID = clientID
    }

    @MainActor
    func requestIDToken(presenter: UIViewController?, nonce: RawNonce) async throws -> GoogleIDToken {
        // Configure once per process — idempotent.
        if GIDSignIn.sharedInstance.configuration?.clientID != clientID {
            GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
        }

        guard let presenter else {
            throw NSError(domain: "GoogleTokenProvider", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "no presenting view controller"])
        }

        // GIDSignIn 9.x only provides a callback-based API — wrap it with a
        // checked continuation so callers can use async/await.
        // Extract the JWT String inside the callback to avoid sending the
        // non-Sendable GIDSignInResult across the concurrency boundary.
        let jwt: String = try await withCheckedThrowingContinuation { continuation in
            GIDSignIn.sharedInstance.signIn(
                withPresenting: presenter,
                hint: nil,
                additionalScopes: [],
                nonce: nonce.sha256Hex
            ) { signInResult, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let tokenString = signInResult?.user.idToken?.tokenString else {
                    continuation.resume(throwing: NSError(
                        domain: "GoogleTokenProvider", code: 2,
                        userInfo: [NSLocalizedDescriptionKey: "Google sign-in returned no id_token"]))
                    return
                }
                continuation.resume(returning: tokenString)
            }
        }

        return GoogleIDToken(jwt: jwt, nonce: nonce)
    }
}
