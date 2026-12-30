import Foundation
import Testing
@testable import OpenCodeCore

/// Exact request bodies and failure handling for the live HTTP transport,
/// captured below URLSession.
struct WireRequestTests {

  @Test func serverEndpointReplacesPathQueryAndFragment() {
    let server = OpenCodeServer(url: "  https://host.example:4096/base?token=x#part \n", username: "u", password: "p")
    #expect(server.endpoint(path: "/api/event")?.absoluteString == "https://host.example:4096/api/event")
    #expect(server.endpoint(path: "/api/model", query: [URLQueryItem(name: "directory", value: "/a b")])?.absoluteString
      == "https://host.example:4096/api/model?directory=/a%20b")
    #expect(server.basicAuthorization == "Basic " + Data("u:p".utf8).base64EncodedString())
    #expect(OpenCodeServer(url: "https://host.example", username: "u", password: "").basicAuthorization == nil)
    for url in ["ftp://example.invalid", "https://", "not a url"] {
      #expect(OpenCodeServer(url: url, username: "", password: "").endpoint(path: "/api/event") == nil)
    }
  }

}
