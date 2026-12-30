import Foundation
import OpenCodeCore

@MainActor public func checkServer(at url: URL) async throws -> Int {
    let client = Client(url: url)
    _ = try await client.health()
    return try await client.sessions().count
}
