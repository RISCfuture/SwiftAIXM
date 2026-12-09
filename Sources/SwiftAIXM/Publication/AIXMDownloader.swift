public import Foundation
import ZIPFoundation

#if canImport(FoundationNetworking)
  public import FoundationNetworking
#endif

/**
 Finds and downloads the data sets ``AIXMSource``s publish for each AIRAC cycle.

 Find a release first with ``release(of:for:)``, which reads only the file's HTTP headers,
 and download it with ``download(_:to:)`` when it is new to you:

 ```swift
 let downloader = AIXMDownloader()
 let release = try await downloader.release(of: .UKAIP, for: .current.next)
 if release.entityTag != storedTag || release.lastModified != storedDate {
   try await downloader.download(release, to: fileURL)
 }
 ```

 Every request a downloader makes, from any task, counts towards its one limit on
 concurrent requests, so share a downloader to bound the load on the publishers.
 */
public struct AIXMDownloader: Sendable {
  private static let notFoundStatus = 404
  private static let successStatuses = 200..<300
  private static let headMethod = "HEAD"
  private static let lastModifiedFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"

  /// The page that links each cycle's NATS digital data sets.
  static let NATSDataSetsPage = URL(
    string: "https://nats-uk.ead-it.com/cms-nats/opencms/en/Publications/digital-datasets/"
  )!

  private static let openFlightmapsSnapshots = URL(
    string: "https://snapshots.openflightmaps.org/live/"
  )!

  private let session: URLSession
  private let limiter: RequestLimiter

  /**
   Creates a downloader.

   - Parameters:
     - session: The session requests are made with.
     - maximumConcurrentRequests: The most requests the downloader makes at once.
   */
  public init(session: URLSession = .shared, maximumConcurrentRequests: Int = 4) {
    precondition(maximumConcurrentRequests > 0, "A downloader must be able to make a request")
    self.session = session
    limiter = RequestLimiter(limit: maximumConcurrentRequests)
  }

  private static func openFlightmapsURL(
    region: OpenFlightmapsRegion,
    cycle: AIRACCycle
  ) -> URL {
    openFlightmapsSnapshots.appending(
      path: "\(cycle.identifier)/ofmx/\(region.rawValue)/latest/isolated/\(region.snapshotFileName)"
    )
  }

  /// The archive a NATS release is published in, matching a corrected archive (`_CORR1`) too.
  private static func NATSArchivePattern(
    for source: AIXMSource,
    cycle: AIRACCycle
  ) -> Regex<(Substring, Substring?)>? {
    let date = cycle.compactEffectiveDate
    let prefix: String
    switch source {
      case .UKAIP: prefix = "EG_AIP_DS_\(date)_XML"
      case .UKObstacles: prefix = "EG_OBS_DS_AREA1_FULL_\(date)_XML"
      case .openFlightmaps: return nil
    }
    return try? Regex("^\(prefix)(?:_CORR([0-9]+))?\\.zip$")
  }

  /// The data set's entry in a NATS archive.
  private static func NATSArchiveEntry(for source: AIXMSource, cycle: AIRACCycle) -> String? {
    let date = cycle.compactEffectiveDate
    switch source {
      case .UKAIP: return "EG_AIP_DS_FULL_\(date).xml"
      case .UKObstacles: return "EG_OBS_DS_AREA1_FULL_\(date).xml"
      case .openFlightmaps: return nil
    }
  }

  private static func lastModified(_ text: String?) -> Date? {
    guard let text else { return nil }
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = .gmt
    formatter.dateFormat = lastModifiedFormat
    return formatter.date(from: text)
  }

  private static func size(_ response: HTTPURLResponse) -> UInt64? {
    response.expectedContentLength >= 0 ? UInt64(response.expectedContentLength) : nil
  }

  /// The name an archive entry is known by, without the directories in its path.
  private static func lastComponent(of path: String) -> String {
    path.split(separator: "/").last.map(String.init) ?? path
  }

  /**
   Finds a source's data set for a cycle, without downloading it.

   - Parameters:
     - source: The source to look for.
     - cycle: The AIRAC cycle whose data set to find.
   - Returns: Where the data set is and the HTTP validators of its file.
   - Throws: ``AIXMDownloadError/notPublished(source:cycle:)`` if the source has not published
     the cycle (yet), or another ``AIXMDownloadError`` if the publisher can't be reached.
   */
  public func release(
    of source: AIXMSource,
    for cycle: AIRACCycle
  ) async throws(AIXMDownloadError) -> AIXMRelease {
    switch source {
      case .openFlightmaps(let region):
        let url = Self.openFlightmapsURL(region: region, cycle: cycle)
        let response = try await head(url)
        if response.statusCode == Self.notFoundStatus {
          throw .notPublished(source: source, cycle: cycle)
        }
        return try release(of: source, cycle: cycle, url: url, entry: nil, response: response)

      case .UKAIP, .UKObstacles:
        let url = try await NATSArchiveURL(for: source, cycle: cycle)
        let response = try await head(url)
        return try release(
          of: source,
          cycle: cycle,
          url: url,
          entry: Self.NATSArchiveEntry(for: source, cycle: cycle),
          response: response
        )
    }
  }

  /**
   Downloads a release's data set to a file, replacing any file already there. A data set
   published in an archive is unpacked, so the file is always the XML document itself.

   - Parameters:
     - release: The release to download, as ``release(of:for:)`` found it.
     - destination: The file to save the data set to.
   - Throws: ``AIXMDownloadError`` if the file can't be downloaded, unpacked, or saved.
   */
  public func download(
    _ release: AIXMRelease,
    to destination: URL
  ) async throws(AIXMDownloadError) {
    let file = try await downloadFile(release.url)
    defer { try? FileManager.default.removeItem(at: file) }

    if let entry = release.archiveEntry {
      try extract(entry, from: file, archiveURL: release.url, to: destination)
    } else {
      try move(file, to: destination)
    }
  }

  // MARK: - Requests

  private func limited<T: Sendable>(
    _ operation: () async throws(AIXMDownloadError) -> T
  ) async throws(AIXMDownloadError) -> T {
    await limiter.acquire()
    let result: Result<T, AIXMDownloadError>
    do {
      result = .success(try await operation())
    } catch {
      result = .failure(error)
    }
    await limiter.release()
    return try result.get()
  }

  private func head(_ url: URL) async throws(AIXMDownloadError) -> HTTPURLResponse {
    var request = URLRequest(url: url)
    request.httpMethod = Self.headMethod
    return try await limited { () async throws(AIXMDownloadError) in
      try await perform(url: url) { try await session.data(for: request) }.response
    }
  }

  private func get(_ url: URL) async throws(AIXMDownloadError) -> Data {
    let (data, response) = try await limited { () async throws(AIXMDownloadError) in
      try await perform(url: url) { try await session.data(for: URLRequest(url: url)) }
    }
    try requireSuccess(response, url: url)
    return data
  }

  private func downloadFile(_ url: URL) async throws(AIXMDownloadError) -> URL {
    let (file, response) = try await limited { () async throws(AIXMDownloadError) in
      try await perform(url: url) { try await session.download(for: URLRequest(url: url)) }
    }
    do {
      try requireSuccess(response, url: url)
    } catch {
      try? FileManager.default.removeItem(at: file)
      throw error
    }
    return file
  }

  private func perform<T>(
    url: URL,
    _ request: () async throws -> (T, URLResponse)
  ) async throws(AIXMDownloadError) -> (value: T, response: HTTPURLResponse) {
    let value: T
    let response: URLResponse
    do {
      (value, response) = try await request()
    } catch {
      throw .requestFailed(url: url, reason: error.localizedDescription)
    }
    guard let response = response as? HTTPURLResponse else {
      throw .requestFailed(url: url, reason: "The response was not an HTTP response.")
    }
    return (value, response)
  }

  private func requireSuccess(
    _ response: HTTPURLResponse,
    url: URL
  ) throws(AIXMDownloadError) {
    guard Self.successStatuses.contains(response.statusCode) else {
      throw .unsuccessfulResponse(url: url, status: response.statusCode)
    }
  }

  private func release(
    of source: AIXMSource,
    cycle: AIRACCycle,
    url: URL,
    entry: String?,
    response: HTTPURLResponse
  ) throws(AIXMDownloadError) -> AIXMRelease {
    try requireSuccess(response, url: url)
    return AIXMRelease(
      source: source,
      cycle: cycle,
      url: url,
      archiveEntry: entry,
      entityTag: response.value(forHTTPHeaderField: "ETag"),
      lastModified: Self.lastModified(response.value(forHTTPHeaderField: "Last-Modified")),
      size: Self.size(response)
    )
  }

  // MARK: - NATS

  /// Finds a release's archive among the links on the NATS data sets page, taking the latest
  /// correction. Only links to the page's own host are followed.
  private func NATSArchiveURL(
    for source: AIXMSource,
    cycle: AIRACCycle
  ) async throws(AIXMDownloadError) -> URL {
    guard let pattern = Self.NATSArchivePattern(for: source, cycle: cycle) else {
      throw .notPublished(source: source, cycle: cycle)
    }
    let page = Self.NATSDataSetsPage
    let html = String(bytes: try await get(page), encoding: .utf8) ?? ""
    let links = html.matches(of: #/href="([^"]+)"/#).compactMap { match in
      URL(string: String(match.1), relativeTo: page)?.absoluteURL
    }
    let archives = links.compactMap { link -> (url: URL, correction: Int)? in
      guard link.host() == page.host(), link.scheme == page.scheme,
        let match = link.lastPathComponent.wholeMatch(of: pattern)
      else { return nil }
      return (link, match.1.flatMap { Int($0) } ?? 0)
    }
    guard let latest = archives.max(by: { $0.correction < $1.correction }) else {
      throw .notPublished(source: source, cycle: cycle)
    }
    return latest.url
  }

  // MARK: - Files

  /// Unpacks the data set from an archive. If the archive has no entry by the expected name
  /// but holds a single XML document, that document is taken.
  private func extract(
    _ entryName: String,
    from file: URL,
    archiveURL: URL,
    to destination: URL
  ) throws(AIXMDownloadError) {
    do {
      let archive = try Archive(url: file, accessMode: .read)
      let documents = archive.filter { $0.path.lowercased().hasSuffix(".xml") }
      let entry =
        documents.first { Self.lastComponent(of: $0.path) == entryName }
        ?? (documents.count == 1 ? documents.first : nil)
      guard let entry else {
        throw AIXMDownloadError.missingArchiveEntry(url: archiveURL, entry: entryName)
      }
      try removeExisting(destination)
      _ = try archive.extract(entry, to: destination)
    } catch let error as AIXMDownloadError {
      throw error
    } catch {
      throw .fileError(url: destination, reason: error.localizedDescription)
    }
  }

  private func move(_ file: URL, to destination: URL) throws(AIXMDownloadError) {
    do {
      try removeExisting(destination)
      try FileManager.default.moveItem(at: file, to: destination)
    } catch {
      throw .fileError(url: destination, reason: error.localizedDescription)
    }
  }

  private func removeExisting(_ destination: URL) throws {
    if FileManager.default.fileExists(atPath: destination.path(percentEncoded: false)) {
      try FileManager.default.removeItem(at: destination)
    }
  }
}

/// Limits how many requests run at once, queueing the rest in the order they arrive.
private actor RequestLimiter {
  private var available: Int
  private var waiting = [CheckedContinuation<Void, Never>]()

  init(limit: Int) {
    available = limit
  }

  func acquire() async {
    guard available == 0 else {
      available -= 1
      return
    }
    await withCheckedContinuation { waiting.append($0) }
  }

  func release() {
    guard waiting.isEmpty else {
      waiting.removeFirst().resume()
      return
    }
    available += 1
  }
}
