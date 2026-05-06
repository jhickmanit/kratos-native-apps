import Foundation

/// Thin HTTP wrapper used by all flow clients. One instance per app.
class OryClient: @unchecked Sendable {
    let baseURL: URL
    let session: URLSession

    init(baseURL: URL, session: URLSession = .shared) {
        self.baseURL = baseURL
        self.session = session
    }

    /// Convenience: reads `Secrets.orySdkUrl` at call site.
    /// Uses a cookie-free URLSession — Kratos native API flows must not carry
    /// browser cookies or Kratos will reject the request as a browser flow.
    static let shared: OryClient = {
        guard let url = URL(string: Secrets.orySdkUrl), !Secrets.orySdkUrl.isEmpty else {
            fatalError("ORY_SDK_URL not set in .env — run scripts/generate-secrets.sh")
        }
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieAcceptPolicy = .never
        config.httpShouldSetCookies = false
        return OryClient(baseURL: url, session: URLSession(configuration: config))
    }()

    func get<T: Decodable>(_ path: String, sessionToken: String? = nil) async throws -> T {
        var request = URLRequest(url: url(for: path))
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
        var request = URLRequest(url: url(for: path))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let t = sessionToken {
            request.setValue(t, forHTTPHeaderField: "X-Session-Token")
        }
        request.httpBody = try JSONEncoder.kratos.encode(body)
        return try await send(request)
    }

    /// Build a URL from a path that may include a query string.
    /// Uses string concatenation rather than appendingPathComponent so that
    /// query parameters (e.g. `?flow=<id>`) are preserved without percent-encoding.
    private func url(for path: String) -> URL {
        let base = baseURL.absoluteString.hasSuffix("/")
            ? String(baseURL.absoluteString.dropLast())
            : baseURL.absoluteString
        let suffix = path.hasPrefix("/") ? path : "/\(path)"
        // Force-unwrap is safe: baseURL is validated at init and path is
        // a programmer-controlled string literal.
        return URL(string: base + suffix)!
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
