import XCTest
@testable import SampleApp

final class NonceTests: XCTestCase {
    func test_generate_returnsRawAndSha256Hex() {
        let nonce = RawNonce.generate()
        // The raw is a UUID string (8-4-4-4-12 hex with dashes).
        XCTAssertEqual(nonce.raw.count, 36)
        // sha256 hex of any input is 64 chars lowercase hex.
        XCTAssertEqual(nonce.sha256Hex.count, 64)
        XCTAssertTrue(nonce.sha256Hex.allSatisfy { "0123456789abcdef".contains($0) })
    }

    func test_sha256Hex_isStableForKnownInput() {
        // sha256("hello") = "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824"
        let nonce = RawNonce(raw: "hello")
        XCTAssertEqual(nonce.sha256Hex, "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824")
    }

    func test_generate_returnsDistinctValuesEachCall() {
        XCTAssertNotEqual(RawNonce.generate().raw, RawNonce.generate().raw)
    }
}
