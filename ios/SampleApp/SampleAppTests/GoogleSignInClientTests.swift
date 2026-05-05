import XCTest
@testable import SampleApp

final class GoogleTokenProviderTests: XCTestCase {
    func test_stubProvider_returnsConfiguredToken() async throws {
        let stub = StubGoogleTokenProvider(
            result: .success(GoogleIDToken(jwt: "fake.jwt.value", nonce: RawNonce(raw: "abc")))
        )
        let token = try await stub.requestIDToken(presenter: nil, nonce: RawNonce(raw: "abc"))
        XCTAssertEqual(token.jwt, "fake.jwt.value")
        XCTAssertEqual(token.nonce.raw, "abc")
    }
}

/// Test stub used here and reused in `GoogleSignInClientTests` (Task 4).
///
/// The stored `Result<_, Error>` makes `Result` formally non-Sendable (Swift 6
/// strict concurrency considers the `Error` existential non-Sendable). Marked
/// `@unchecked Sendable` because the property is `let`-bound after init and
/// the class is test-only. Using `Error` (rather than a concrete type) preserves
/// the ability for Task 4 to inject arbitrary errors (e.g. `FlowError`).
final class StubGoogleTokenProvider: GoogleTokenProvider, @unchecked Sendable {
    let result: Result<GoogleIDToken, Error>
    init(result: Result<GoogleIDToken, Error>) { self.result = result }

    @MainActor
    func requestIDToken(presenter: UIViewController?, nonce: RawNonce) async throws -> GoogleIDToken {
        try result.get()
    }
}
