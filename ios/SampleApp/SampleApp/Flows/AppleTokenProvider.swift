import Foundation
import UIKit
import AuthenticationServices

/// What we get back from a successful Apple sign-in.
///
/// `name` is non-nil ONLY on the FIRST authorization for a given user.
/// Subsequent sign-ins return nil. The Jsonnet mapper handles this
/// gracefully — first-time registrations get `name`, repeat logins don't.
struct AppleIDToken: Sendable, Equatable {
    let jwt: String
    let nonce: RawNonce
    let userIdentifier: String  // stable Apple user ID; Kratos keys on `sub`
    let givenName: String?
    let familyName: String?
    let email: String?  // may be a private relay address
}

/// Production code paths use `ASAuthorizationAppleIDProvider`. Tests inject
/// a stub so the system Sign In with Apple sheet doesn't appear.
protocol AppleTokenProvider: Sendable {
    @MainActor
    func requestIDToken(presenter: ASPresentationAnchor?, nonce: RawNonce) async throws -> AppleIDToken
}

/// Real provider. Calls `ASAuthorizationController.performRequests(...)` with
/// `nonce.sha256Hex` as the request nonce — Apple embeds this into the JWT's
/// `nonce` claim.
final class ASAuthorizationTokenProvider: NSObject, AppleTokenProvider, @unchecked Sendable {
    private var continuation: CheckedContinuation<AppleIDToken, Error>?
    private var nonce: RawNonce?
    private var presentationAnchor: ASPresentationAnchor?

    @MainActor
    func requestIDToken(presenter: ASPresentationAnchor?, nonce: RawNonce) async throws -> AppleIDToken {
        try await withCheckedThrowingContinuation { (cc: CheckedContinuation<AppleIDToken, Error>) in
            self.continuation = cc
            self.nonce = nonce
            self.presentationAnchor = presenter

            let request = ASAuthorizationAppleIDProvider().createRequest()
            request.requestedScopes = [.fullName, .email]
            request.nonce = nonce.sha256Hex

            let controller = ASAuthorizationController(authorizationRequests: [request])
            controller.delegate = self
            controller.presentationContextProvider = self
            controller.performRequests()
        }
    }
}

extension ASAuthorizationTokenProvider: ASAuthorizationControllerDelegate {
    func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithAuthorization authorization: ASAuthorization
    ) {
        guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
              let identityTokenData = credential.identityToken,
              let jwt = String(data: identityTokenData, encoding: .utf8),
              let nonce = self.nonce else {
            continuation?.resume(throwing: NSError(domain: "AppleTokenProvider", code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Apple sign-in returned no identity token"]))
            cleanup()
            return
        }
        let token = AppleIDToken(
            jwt: jwt,
            nonce: nonce,
            userIdentifier: credential.user,
            givenName: credential.fullName?.givenName,
            familyName: credential.fullName?.familyName,
            email: credential.email
        )
        continuation?.resume(returning: token)
        cleanup()
    }

    func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithError error: Error
    ) {
        continuation?.resume(throwing: error)
        cleanup()
    }

    private func cleanup() {
        continuation = nil
        nonce = nil
        presentationAnchor = nil
    }
}

extension ASAuthorizationTokenProvider: ASAuthorizationControllerPresentationContextProviding {
    @MainActor
    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        presentationAnchor ?? UIWindow()
    }
}
