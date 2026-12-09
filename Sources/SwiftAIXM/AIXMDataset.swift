public import Foundation

#if canImport(FoundationXML)
  import FoundationXML
#endif

/**
 The aerodromes, obstacles, navaids, designated points, and airspace in an AIXM data set.

 Reads AIXM 5.1 and 5.1.1 `AIXMBasicMessage` documents, as published in ICAO AIP and
 obstacle data sets, and open flightmaps OFMX snapshots. The format is detected from
 the document's root element. Documents are streamed, so very large files are read
 without holding them in memory.
 */
public struct AIXMDataset: Sendable {

  /// The format the data set was read from.
  public let format: Format

  /// The aerodromes in the data set, with their runways and radio services.
  public let airports: [Airport]

  /// The obstacles in the data set.
  public let obstacles: [Obstacle]

  /// The radio navigation aids in the data set.
  public let navaids: [Navaid]

  /// The designated points and visual reporting points in the data set.
  public let designatedPoints: [DesignatedPoint]

  /// The airspaces in the data set.
  public let airspaces: [Airspace]

  /**
   When the data set's data takes effect: the start of the AIXM 5.1 message's temporal
   extent where it gives one, or otherwise the effective date of the AIRAC cycle it was read
   for. `nil` when neither is known.
   */
  public let effectiveFrom: Date?

  /**
   When the data set's data stops being in effect: the end of the AIXM 5.1 message's
   temporal extent where it gives one, or otherwise the expiration of the AIRAC cycle it was
   read for. `nil` when neither is known.
   */
  public let effectiveUntil: Date?

  /**
   Reads a data set from a file.

   - Parameters:
     - url: The data set file.
     - cycle: The AIRAC cycle the data set is published for. It supplies
       ``effectiveFrom`` and ``effectiveUntil`` where the document doesn't, and the
       effective date when none is given.
     - effectiveDate: The date whose data to read. AIXM 5.1 features carry time slices,
       and only the one in effect on this date is used. Defaults to the cycle's effective
       date, or now without a cycle. Pass a date in a later cycle to read that cycle's data
       early.
     - errorCallback: Called for each record that can't be read in full. The record is
       skipped or the affected value omitted, and reading continues.
   - Throws: ``AIXMError`` if the file can't be opened or isn't a recognized data set.
   */
  public init(
    url: URL,
    cycle: AIRACCycle? = nil,
    effectiveDate: Date? = nil,
    errorCallback: ((any Error) -> Void)? = nil
  ) throws(AIXMError) {
    guard FileManager.default.isReadableFile(atPath: url.path(percentEncoded: false)),
      let stream = InputStream(url: url)
    else { throw .fileNotFound(url) }
    try self.init(
      parser: XMLParser(stream: stream),
      cycle: cycle,
      effectiveDate: effectiveDate,
      errorCallback: errorCallback
    )
  }

  /**
   Reads a data set from memory.

   - Parameters:
     - data: The data set document.
     - cycle: The AIRAC cycle the data set is published for. It supplies
       ``effectiveFrom`` and ``effectiveUntil`` where the document doesn't, and the
       effective date when none is given.
     - effectiveDate: The date whose data to read. AIXM 5.1 features carry time slices,
       and only the one in effect on this date is used. Defaults to the cycle's effective
       date, or now without a cycle.
     - errorCallback: Called for each record that can't be read in full. The record is
       skipped or the affected value omitted, and reading continues.
   - Throws: ``AIXMError`` if the data isn't a recognized data set.
   */
  public init(
    data: Data,
    cycle: AIRACCycle? = nil,
    effectiveDate: Date? = nil,
    errorCallback: ((any Error) -> Void)? = nil
  ) throws(AIXMError) {
    // Streamed like a file: Linux's libxml2 rejects a document over 10 MB given in one piece.
    try self.init(
      parser: XMLParser(stream: InputStream(data: data)),
      cycle: cycle,
      effectiveDate: effectiveDate,
      errorCallback: errorCallback
    )
  }

  private init(
    parser: XMLParser,
    cycle: AIRACCycle?,
    effectiveDate: Date?,
    errorCallback: ((any Error) -> Void)?
  ) throws(AIXMError) {
    let report = errorCallback ?? { _ in }
    let date = effectiveDate ?? cycle?.effectiveDate ?? .now
    let stream = FeatureStream { rootName in
      Format(rootElement: rootName)?.builder(effectiveDate: date, report: report)
    }
    #if canImport(Darwin)
      // Darwin declares `XMLParser.delegate` unowned(unsafe); `stream` outlives the parse below.
      unsafe parser.delegate = stream
    #else
      parser.delegate = stream
    #endif
    let succeeded = parser.parse()

    guard let builder = stream.builder, let format = Format(rootElement: stream.rootName) else {
      throw .unrecognizedFormat(rootElement: stream.rootName)
    }
    guard succeeded, stream.isComplete else {
      throw .malformedXML(
        reason: parser.parserError?.localizedDescription ?? "",
        line: parser.lineNumber
      )
    }

    let features = builder.finish()
    self.format = format
    airports = features.airports
    obstacles = features.obstacles
    navaids = features.navaids
    designatedPoints = features.designatedPoints
    airspaces = features.airspaces
    effectiveFrom = features.effectiveFrom ?? cycle?.effectiveDate
    effectiveUntil = features.effectiveUntil ?? cycle?.expirationDate
  }

  /// A data set format.
  public enum Format: String, Sendable, Codable {

    /// An AIXM 5.1 or 5.1.1 `AIXMBasicMessage`.
    case AIXM51

    /// An open flightmaps OFMX snapshot.
    case OFMX

    init?(rootElement: String?) {
      switch rootElement {
        case "AIXMBasicMessage": self = .AIXM51
        case "OFMX-Snapshot": self = .OFMX
        default: return nil
      }
    }

    func builder(effectiveDate: Date, report: @escaping (any Error) -> Void) -> any FeatureBuilder {
      switch self {
        case .AIXM51: AIXM51Builder(effectiveDate: effectiveDate, report: report)
        case .OFMX: OFMXBuilder(report: report)
      }
    }
  }
}

extension AIXMDataset: Codable {
  /**
   Decodes a data set. Navaids, designated points, and airspaces the encoding leaves out
   decode as empty, and effective dates it leaves out as `nil`.
   */
  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    format = try container.decode(Format.self, forKey: .format)
    airports = try container.decode([Airport].self, forKey: .airports)
    obstacles = try container.decode([Obstacle].self, forKey: .obstacles)
    navaids = try container.decodeIfPresent([Navaid].self, forKey: .navaids) ?? []
    designatedPoints =
      try container.decodeIfPresent([DesignatedPoint].self, forKey: .designatedPoints) ?? []
    airspaces = try container.decodeIfPresent([Airspace].self, forKey: .airspaces) ?? []
    effectiveFrom = try container.decodeIfPresent(Date.self, forKey: .effectiveFrom)
    effectiveUntil = try container.decodeIfPresent(Date.self, forKey: .effectiveUntil)
  }

  private enum CodingKeys: String, CodingKey {
    case format, airports, obstacles, navaids, designatedPoints, airspaces, effectiveFrom,
      effectiveUntil
  }
}
