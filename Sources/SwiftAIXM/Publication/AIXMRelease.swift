public import Foundation

/**
 One cycle's published data set for an ``AIXMSource``: where it is and the HTTP validators
 that identify its contents.

 ``AIXMDownloader/release(of:for:)`` finds a release without downloading it, so compare its
 ``entityTag``, ``lastModified``, and ``size`` with those of the copy you already have to tell
 whether it changed.
 */
public struct AIXMRelease: Sendable, Hashable, Codable {

  /// The source the release belongs to.
  public let source: AIXMSource

  /// The AIRAC cycle the release is published for.
  public let cycle: AIRACCycle

  /// The file to download: the data set itself, or for NATS a zip archive holding it.
  public let url: URL

  /// The data set's entry in the archive at ``url``, or `nil` if ``url`` is the data set itself.
  public let archiveEntry: String?

  /// The file's HTTP entity tag, if the server sends one.
  public let entityTag: String?

  /// When the file last changed, if the server says.
  public let lastModified: Date?

  /// The size of the file at ``url`` in bytes, if the server says.
  public let size: UInt64?

  /// Creates a release record.
  public init(
    source: AIXMSource,
    cycle: AIRACCycle,
    url: URL,
    archiveEntry: String?,
    entityTag: String?,
    lastModified: Date?,
    size: UInt64?
  ) {
    self.source = source
    self.cycle = cycle
    self.url = url
    self.archiveEntry = archiveEntry
    self.entityTag = entityTag
    self.lastModified = lastModified
    self.size = size
  }
}
