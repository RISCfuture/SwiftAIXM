import Foundation
import Testing
import ZIPFoundation

@testable import SwiftAIXM

@Suite(.serialized)
struct `Data set downloads` {
  private static let cycle = AIRACCycle(identifier: "2612")!
  private static let page = URL(
    string: "https://nats-uk.ead-it.com/cms-nats/opencms/en/Publications/digital-datasets/"
  )!
  private static let archives =
    "https://nats-uk.ead-it.com/cms-nats/export/sites/default/en/Publications/digital-datasets/ICAO_AIP/"

  #if canImport(FoundationNetworking)
    private static let canStubDownloads = false
  #else
    private static let canStubDownloads = true
  #endif

  private static func archive(_ name: String) -> URL {
    URL(string: archives + name)!
  }

  private static func page(linking names: String...) -> StubURLProtocol.Stub {
    let links = names.map { #"<a href="\#($0)">\#($0)</a>"# }
    return .init(body: Data("<html><body>\(links.joined())</body></html>".utf8))
  }

  @Test
  func `finds the latest correction the NATS page links for the cycle`() async throws {
    let corrected = Self.archive("EG_AIP_DS_20261126_XML_CORR1.zip")
    let session = StubURLProtocol.session([
      Self.page: Self.page(
        linking:
          "/cms-nats/export/sites/default/en/Publications/digital-datasets/ICAO_AIP/EG_AIP_DS_20261126_XML.zip",
        corrected.path(),
        "https://elsewhere.example/EG_AIP_DS_20261126_XML_CORR2.zip",
        "/cms-nats/export/sites/default/en/Publications/digital-datasets/ICAO_AIP/EG_AIP_DS_20261224_XML.zip"
      ),
      corrected: .init(headers: [
        "ETag": #""abc""#,
        "Last-Modified": "Wed, 25 Nov 2026 10:00:00 GMT",
        "Content-Length": "1234"
      ])
    ])

    let release = try await AIXMDownloader(session: session).release(of: .UKAIP, for: Self.cycle)
    #expect(release.url == corrected)
    #expect(release.archiveEntry == "EG_AIP_DS_FULL_20261126.xml")
    #expect(release.entityTag == #""abc""#)
    #expect(release.lastModified == (try Date("2026-11-25T10:00:00Z", strategy: .iso8601)))
    #expect(release.size == 1234)
  }

  @Test
  func `reports a release the publisher has not made as not published`() async throws {
    let snapshot = URL(
      string:
        "https://snapshots.openflightmaps.org/live/2612/ofmx/ebbu/latest/isolated/ofmx_eb.ofmx"
    )!
    let session = StubURLProtocol.session([
      Self.page: Self.page(linking: "EG_AIP_DS_20261126_XML.zip"),
      snapshot: .init(status: 404)
    ])
    let downloader = AIXMDownloader(session: session)

    for source in [AIXMSource.UKObstacles, .openFlightmaps(.EBBU)] {
      let error = await #expect(throws: AIXMDownloadError.self) {
        try await downloader.release(of: source, for: Self.cycle)
      }
      guard case .notPublished(source, Self.cycle) = error else {
        Issue.record("Expected \(source) to be not published, not \(String(describing: error))")
        continue
      }
    }
  }

  @Test(
    .enabled(
      if: canStubDownloads,
      "FoundationNetworking can't complete a download task that a URL protocol stub answers"
    )
  )
  func `unpacks the data set from its archive over an earlier download`() async throws {
    let document = Data("<message:AIXMBasicMessage/>".utf8)
    let archive = try Archive(data: Data(), accessMode: .create)
    try archive.addEntry(
      with: "EG_AIP_DS_FULL_20261126.xml",
      type: .file,
      uncompressedSize: Int64(document.count)
    ) { position, size in
      document.subdata(in: Int(position)..<Int(position) + size)
    }
    let url = Self.archive("EG_AIP_DS_20261126_XML.zip")
    let session = StubURLProtocol.session([url: .init(body: try #require(archive.data))])

    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let destination = directory.appending(path: "uk-aip.xml")
    try Data("stale".utf8).write(to: destination)

    let release = AIXMRelease(
      source: .UKAIP,
      cycle: Self.cycle,
      url: url,
      archiveEntry: "EG_AIP_DS_FULL_20261126.xml",
      entityTag: nil,
      lastModified: nil,
      size: nil
    )
    try await AIXMDownloader(session: session).download(release, to: destination)
    #expect(try Data(contentsOf: destination) == document)
  }
}
