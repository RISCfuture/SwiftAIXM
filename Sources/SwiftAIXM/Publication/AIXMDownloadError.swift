public import Foundation

/// Reasons a published data set could not be found or downloaded.
public enum AIXMDownloadError: Error, LocalizedError, Sendable {

  /// The source has not published its data set for the cycle, or not yet: open flightmaps has
  /// no snapshot for it, or the NATS data sets page does not link it.
  case notPublished(source: AIXMSource, cycle: AIRACCycle)

  /// The server answered with an HTTP status other than success.
  case unsuccessfulResponse(url: URL, status: Int)

  /// The request could not be made or did not complete.
  case requestFailed(url: URL, reason: String)

  /// The downloaded archive does not hold the data set.
  case missingArchiveEntry(url: URL, entry: String)

  /// The downloaded file could not be saved or unpacked.
  case fileError(url: URL, reason: String)

  /// A general description of the error: whether the data set wasn't published or couldn't be
  /// downloaded.
  public var errorDescription: String? {
    switch self {
      case .notPublished:
        String(localized: "AIXM data set has not been published.", bundle: .module)
      case .unsuccessfulResponse, .requestFailed, .missingArchiveEntry, .fileError:
        String(localized: "AIXM data set could not be downloaded.", bundle: .module)
    }
  }

  /// The specific problem: the source and cycle, the HTTP status, or the file at fault.
  public var failureReason: String? {
    switch self {
      case let .notPublished(source, cycle):
        String(
          localized: "No \(source.name) data set is published for AIRAC cycle \(cycle.identifier).",
          bundle: .module
        )
      case let .unsuccessfulResponse(url, status):
        String(
          localized: "\(url.absoluteString) answered with HTTP status \(String(status)).",
          bundle: .module
        )
      case let .requestFailed(url, reason):
        String(
          localized: "The request for \(url.absoluteString) failed: \(reason)",
          bundle: .module
        )
      case let .missingArchiveEntry(url, entry):
        String(
          localized: "The archive at \(url.absoluteString) does not contain “\(entry)”.",
          bundle: .module
        )
      case let .fileError(url, reason):
        String(localized: "“\(url.path)” could not be written: \(reason)", bundle: .module)
    }
  }
}
