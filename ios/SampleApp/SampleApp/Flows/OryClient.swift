import Foundation

/// Thin HTTP wrapper used by all flow clients. One instance per app.
final class OryClient: Sendable {
    let baseURL: URL
    let session: URLSession

    init(baseURL: URL, session: URLSession = .shared) {
        self.baseURL = baseURL
        self.session = session
    }

    /// Convenience: reads `Secrets.orySdkUrl` at call site.
    static let shared: OryClient = {
        guard let url = URL(string: Secrets.orySdkUrl), !Secrets.orySdkUrl.isEmpty else {
            fatalError("ORY_SDK_URL not set in .env — run scripts/generate-secrets.sh")
        }
        return OryClient(baseURL: url)
    }()

    func get<T: Decodable>(_ path: String, sessionToken: String? = nil) async throws -> T {
        var request = URLRequest(url: baseURL.appendingPathComponent(path))
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let t = sessionToken {
            request.setValue(t, forHTTPHeaderField: "X-Session-Token")
        }
        return try await send(request)
    }

    func post<Body: Encodable, T: Decodable>(
        _ path: String,
        body: Body,
        sessionToken: String? = nil
    ) async throws -> T {
        var request = URLRequest(url: baseURL.appendingPathComponent(path))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let t = sessionToken {
            request.setValue(t, forHTTPHeaderField: "X-Session-Token")
        }
        request.httpBody = try JSONEncoder.kratos.encode(body)
        return try await send(request)
    }

    private func send<T: Decodable>(_ request: URLRequest) async throws -> T {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw FlowError.network(URLError(.badServerResponse))
        }
        switch http.statusCode {
        case 200..<300:
            do { return try JSONDecoder.kratos.decode(T.self, from: data) }
            catch { throw FlowError.decoding(error) }
        case 400:
            if let flow = try? JSONDecoder.kratos.decode(Flow.self, from: data) {
                throw FlowError.validation(flow)
            }
            throw FlowError.server(statusCode: 400, body: String(data: data, encoding: .utf8) ?? "")
        case 403:
            let body = String(data: data, encoding: .utf8) ?? ""
            throw FlowError.requiresAAL(body)
        default:
            throw FlowError.server(
                statusCode: http.statusCode,
                body: String(data: data, encoding: .utf8) ?? ""
            )
        }
    }
}

extension JSONEncoder {
    static let kratos: JSONEncoder = {
        let e = JSONEncoder()
        e.keyEncodingStrategy = .useDefaultKeys
        e.dateEncodingStrategy = .iso8601
        return e
    }()
}

extension JSONDecoder {
    static let kratos: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .useDefaultKeys
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        d.dateDecodingStrategy = .custom { decoder in
            let c = try decoder.singleValueContainer()
            let s = try c.decode(String.self)
            if let d = iso.date(from: s) { return d }
            let iso2 = ISO8601DateFormatter()
            iso2.formatOptions = [.withInternetDateTime]
            if let d = iso2.date(from: s) { return d }
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "bad date: \(s)")
        }
        return d
    }()
}
