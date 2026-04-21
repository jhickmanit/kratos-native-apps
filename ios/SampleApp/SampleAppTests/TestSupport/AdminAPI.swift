import Foundation
@testable import SampleApp

/// Minimal admin API helper for integration tests. Creates and deletes
/// throwaway identities so tests don't pollute the dev project.
struct AdminAPI {
    let baseURL: URL
    let apiKey: String

    static func fromSecrets() throws -> AdminAPI {
        guard let url = URL(string: Secrets.orySdkUrl), !Secrets.orySdkUrl.isEmpty else {
            throw NSError(domain: "AdminAPI", code: 1, userInfo: [NSLocalizedDescriptionKey: "ORY_SDK_URL missing"])
        }
        guard !Secrets.oryProjectApiKey.isEmpty else {
            throw NSError(domain: "AdminAPI", code: 2, userInfo: [NSLocalizedDescriptionKey: "ORY_PROJECT_API_KEY missing"])
        }
        return AdminAPI(baseURL: url, apiKey: Secrets.oryProjectApiKey)
    }

    func createIdentity(email: String, password: String,
                        firstName: String = "Test",
                        lastName: String = "User") async throws -> String {
        // schema_id: the hashed schema used by this Ory Network project.
        // traits.name uses {first, last} per the project's identity schema.
        struct Body: Encodable {
            let schema_id = "ba80cecbef045b16316f9637c6d0b1b571d0cfe5ec2d17ff05715705baefa735a54c41e4f7f89b66ecb4c5d5beee25b5d55d42d160524202745bdd907454ea43"
            let traits: Traits
            let credentials: Credentials
            struct Traits: Encodable {
                let email: String
                let name: Name
                struct Name: Encodable {
                    let first: String
                    let last: String
                }
            }
            struct Credentials: Encodable {
                let password: PasswordCred
                struct PasswordCred: Encodable { let config: Config }
                struct Config: Encodable { let password: String }
            }
        }
        struct Response: Decodable { let id: String }

        let body = Body(
            traits: .init(email: email, name: .init(first: firstName, last: lastName)),
            credentials: .init(password: .init(config: .init(password: password)))
        )
        var req = URLRequest(url: baseURL.appendingPathComponent("/admin/identities"))
        req.httpMethod = "POST"
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.httpBody = try JSONEncoder().encode(body)

        let (data, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            let body = String(data: data, encoding: .utf8) ?? ""
            throw NSError(domain: "AdminAPI", code: 3, userInfo: [
                NSLocalizedDescriptionKey: "create identity failed (\(((resp as? HTTPURLResponse)?.statusCode ?? 0))): \(body)"
            ])
        }
        return try JSONDecoder().decode(Response.self, from: data).id
    }

    func deleteIdentity(id: String) async throws {
        var req = URLRequest(url: baseURL.appendingPathComponent("/admin/identities/\(id)"))
        req.httpMethod = "DELETE"
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        let (_, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) || http.statusCode == 404 else {
            throw NSError(domain: "AdminAPI", code: 4)
        }
    }
}
