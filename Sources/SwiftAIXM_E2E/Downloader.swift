import Foundation
import SwiftAIXM
import ZIPFoundation

/// Fetches live data sets into a working directory, reusing any already there.
struct Downloader: Sendable {

  /// Where data sets are kept.
  let directory: URL

  /// The cycle whose data sets are fetched.
  let cycle: AIRACCycle

  private let downloader = AIXMDownloader()

  /// Copies the data set entries of a local archive into the working directory.
  static func extractDataSets(from archive: URL, into directory: URL) throws -> [URL] {
    let archive = try Archive(url: archive, accessMode: .read)
    return try archive.filter { isDataSet($0.path) }.map { entry in
      let destination = directory.appending(path: lastComponent(of: entry.path))
      try? FileManager.default.removeItem(at: destination)
      _ = try archive.extract(entry, to: destination)
      return destination
    }
  }

  private static func isDataSet(_ path: String) -> Bool {
    let lowercased = path.lowercased()
    return lowercased.hasSuffix(".xml") || lowercased.hasSuffix(".ofmx")
  }

  /// The file name an archive entry is extracted to. Directories in the entry's path are
  /// dropped, so an entry cannot be written outside the working directory.
  private static func lastComponent(of path: String) -> String {
    path.split(separator: "/").last.map(String.init) ?? path
  }

  /// Downloads a live source, capturing a failure instead of throwing it. A data set already
  /// in the working directory is read from there.
  func input(for source: AIXMSource) async -> Input {
    let destination = directory.appending(path: source.filename(cycle: cycle))
    if FileManager.default.fileExists(atPath: destination.path(percentEncoded: false)) {
      return Input(name: source.name, url: nil, file: .success(destination))
    }

    var url: URL?
    do {
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
      let release = try await downloader.release(of: source, for: cycle)
      url = release.url
      try await downloader.download(release, to: destination)
      return Input(name: source.name, url: url, file: .success(destination))
    } catch {
      return Input(name: source.name, url: url, file: .failure(error))
    }
  }
}
