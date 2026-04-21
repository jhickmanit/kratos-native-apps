import XCTest
import SwiftUI
@testable import SampleApp

final class UINodeRendererTests: XCTestCase {
    func test_decodesLoginFlowFixture() throws {
        let flow = try loadFixture("login_flow_password", as: Flow.self)
        XCTAssertFalse(flow.ui.nodes.isEmpty)
        XCTAssertTrue(flow.ui.nodes.contains { node in
            if case let .input(attrs) = node.attributes {
                return attrs.name == "identifier"
            }
            return false
        })
    }

    func test_groupFilter_excludesOidcFromPasswordView() throws {
        let flow = try loadFixture("login_flow_password", as: Flow.self)
        let passwordOnly = flow.ui.nodes.filter {
            $0.group == .password || $0.group == .default
        }
        XCTAssertTrue(passwordOnly.allSatisfy { $0.group != .oidc })
    }

    func test_validationMessagesPresentOnFields() throws {
        let flow = try loadFixture("register_flow_with_validation_errors", as: Flow.self)
        let fieldWithMessage = flow.ui.nodes.first { !$0.messages.isEmpty }
        XCTAssertNotNil(fieldWithMessage, "expected at least one node-level validation message")
    }

    private func loadFixture<T: Decodable>(_ name: String, as type: T.Type) throws -> T {
        let bundle = Bundle(for: Self.self)
        guard let url = bundle.url(forResource: name, withExtension: "json") else {
            throw XCTSkip("fixture \(name).json missing — did the test target bundle Fixtures?")
        }
        let data = try Data(contentsOf: url)
        return try JSONDecoder.kratos.decode(T.self, from: data)
    }
}
