import XCTest
@testable import SampleApp

final class SessionStoreTests: XCTestCase {
    func test_keychain_roundTrip() throws {
        let store = KeychainSession(service: "com.ory.test.\(UUID().uuidString)")
        try store.clear()
        XCTAssertNil(try store.load())
        try store.save(token: "abc")
        XCTAssertEqual(try store.load(), "abc")
        try store.save(token: "xyz")
        XCTAssertEqual(try store.load(), "xyz")
        try store.clear()
        XCTAssertNil(try store.load())
    }

    func test_inMemory_roundTrip() throws {
        let store = InMemorySessionStore()
        XCTAssertNil(try store.load())
        try store.save(token: "abc")
        XCTAssertEqual(try store.load(), "abc")
        try store.clear()
        XCTAssertNil(try store.load())
    }
}
