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
final class StubGoogleTokenProvider: GoogleTokenProvider {
    let result: Result<GoogleIDToken, Error>
    init(result: Result<GoogleIDToken, Error>) { self.result = result }
    func requestIDToken(presenter: UIViewController?, nonce: RawNonce) async throws -> GoogleIDToken {
        try result.get()
    }
}
