import Dependencies
import Foundation
import Observation
import OSLog

nonisolated enum DiagnosticsErrorCategory: Equatable, Codable, Sendable, CustomStringConvertible {
  case unauthorized
  case notFound
  case timeout
  case offline
  case cancelled
  case server(Int)
  case transport

  init(_ error: any Error) {
    if error is CancellationError { self = .cancelled; return }
    if let error = error as? URLError {
      switch error.code {
      case .timedOut: self = .timeout
      case .notConnectedToInternet, .networkConnectionLost, .internationalRoamingOff, .dataNotAllowed:
        self = .offline
      case .cancelled: self = .cancelled
      default: self = .transport
      }
      return
    }
    // A WebSocket that loses its network fails with the socket's errno.
    let error = error as NSError
    guard error.domain == NSPOSIXErrorDomain else { self = .transport; return }
    switch Int32(error.code) {
    case ETIMEDOUT: self = .timeout
    case ENOTCONN, ECONNRESET, ECONNABORTED, EPIPE, ENETDOWN, ENETUNREACH, EHOSTDOWN, EHOSTUNREACH:
      self = .offline
    default: self = .transport
    }
  }

  init(status: Int) {
    switch status {
    case 401: self = .unauthorized
    case 404: self = .notFound
    default: self = .server(status)
    }
  }

  var description: String {
    switch self {
    case .unauthorized: "unauthorized"
    case .notFound: "notFound"
    case .timeout: "timeout"
    case .offline: "offline"
    case .cancelled: "cancelled"
    case let .server(status): "server(\(status))"
    case .transport: "transport"
    }
  }
}

