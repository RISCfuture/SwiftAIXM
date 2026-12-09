import Foundation
import Synchronization

#if canImport(FoundationNetworking)
  import FoundationNetworking
#endif

/// Answers requests from canned responses, so downloads can be tested without a network.
final class StubURLProtocol: URLProtocol {

  private static let stubs = Mutex([URL: Stub]())

  /// A session whose requests are answered by the given stubs, and fail for any other URL.
  static func session(_ stubs: [URL: Stub]) -> URLSession {
    self.stubs.withLock { $0 = stubs }
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [Self.self]
    return URLSession(configuration: configuration)
  }

  override static func canInit(with _: URLRequest) -> Bool { true }

  override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }

  override func startLoading() {
    guard let url = request.url, let stub = Self.stubs.withLock({ $0[url] }),
      let response = HTTPURLResponse(
        url: url,
        statusCode: stub.status,
        httpVersion: "HTTP/1.1",
        headerFields: stub.headers
      )
    else {
      client?.urlProtocol(self, didFailWithError: URLError(.fileDoesNotExist))
      return
    }
    client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
    if request.httpMethod != "HEAD" { client?.urlProtocol(self, didLoad: stub.body) }
    client?.urlProtocolDidFinishLoading(self)
  }

  override func stopLoading() {}

  /// A canned response.
  struct Stub: Sendable {
    var status = 200
    var headers = [String: String]()
    var body = Data()
  }
}
