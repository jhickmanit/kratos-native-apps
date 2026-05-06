import XCTest
@testable import SampleApp

final class SettingsClientOIDCWireFormatTests: XCTestCase {
    func test_submitOIDCLink_sendsCorrectBody() async throws {
        let recorder = RecordingOryClient()
        recorder.enqueueSuccess(try loadFixtureDict("registration_flow_missing_traits"))
        let client = SettingsClient(client: recorder)
        _ = try await client.submitOIDCLink(
            flowId: "SFLOW", provider: "google",
            idToken: "JWT", nonce: RawNonce(raw: "RAW"),
            sessionToken: "STK"
        )
        XCTAssertEqual(recorder.lastPath, "/self-service/settings?flow=SFLOW")
        let body = recorder.lastBodyJSON ?? [:]
        XCTAssertEqual(body["method"] as? String, "oidc")
        XCTAssertEqual(body["link"] as? String, "google")
        XCTAssertEqual(body["id_token"] as? String, "JWT")
        XCTAssertEqual(body["id_token_nonce"] as? String, RawNonce(raw: "RAW").sha256Hex)
    }

    func test_submitOIDCUnlink_sendsCorrectBody() async throws {
        let recorder = RecordingOryClient()
        recorder.enqueueSuccess(try loadFixtureDict("registration_flow_missing_traits"))
        let client = SettingsClient(client: recorder)
        _ = try await client.submitOIDCUnlink(flowId: "SFLOW", provider: "google", sessionToken: "STK")
        let body = recorder.lastBodyJSON ?? [:]
        XCTAssertEqual(body["method"] as? String, "oidc")
        XCTAssertEqual(body["unlink"] as? String, "google")
        XCTAssertNil(body["id_token"])
    }

    private func loadFixtureDict(_ name: String) throws -> [String: Any] {
        let bundle = Bundle(for: Self.self)
        guard let url = bundle.url(forResource: name, withExtension: "json") else {
            throw XCTSkip("fixture \(name).json missing")
        }
        return try JSONSerialization.jsonObject(with: try Data(contentsOf: url)) as? [String: Any] ?? [:]
    }
}
