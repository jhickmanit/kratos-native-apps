import Foundation

struct TestIdentity {
    let id: String
    let email: String
    let password: String

    static func make(api: AdminAPI) async throws -> TestIdentity {
        let email = "itest-\(UUID().uuidString.lowercased())@kratos-native-samples.example"
        let password = "Correct-Horse-Battery-Staple-42!"
        let identityId = try await api.createIdentity(email: email, password: password)
        return TestIdentity(id: identityId, email: email, password: password)
    }

    func cleanup(api: AdminAPI) async {
        try? await api.deleteIdentity(id: id)
    }
}
