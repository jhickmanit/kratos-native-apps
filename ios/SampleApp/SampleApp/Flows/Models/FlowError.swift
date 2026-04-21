import Foundation

enum FlowError: Error, @unchecked Sendable {
    case validation(Flow)
    case requiresAAL(String)
    case network(Error)
    case decoding(Error)
    case server(statusCode: Int, body: String)
}
