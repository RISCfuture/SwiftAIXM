public import Foundation

/**
 A data set published online for each AIRAC cycle.

 Find a cycle's release of a source with ``AIXMDownloader/release(of:for:)`` and download it
 with ``AIXMDownloader/download(_:to:)``. A source is encoded as its ``name``.
 */
public enum AIXMSource: Sendable, Hashable, CustomStringConvertible {

  /// The NATS UK AIP data set: aerodromes, navaids, designated points, airspace, and radio
  /// services for the United Kingdom and the Crown Dependencies.
  case UKAIP

  /// The NATS UK area 1 obstacle data set: obstacles 100 m or more above ground.
  case UKObstacles

  /// The open flightmaps OFMX snapshot of one region.
  case openFlightmaps(OpenFlightmapsRegion)

  /// Every source, open flightmaps regions first.
  public static let allCases: [Self] =
    OpenFlightmapsRegion.allCases.map(Self.openFlightmaps) + [.UKAIP, .UKObstacles]

  private static let openFlightmapsPrefix = "ofmx/"
  private static let UKAIPName = "uk/aip"
  private static let UKObstaclesName = "uk/obstacles"
  private static let unitedKingdom = Locale.Region("GB")

  /// A stable name for the source, the same from cycle to cycle: `uk/aip`, `uk/obstacles`, or
  /// `ofmx/` followed by the region's snapshot folder, such as `ofmx/ebbu`.
  public var name: String {
    switch self {
      case .UKAIP: Self.UKAIPName
      case .UKObstacles: Self.UKObstaclesName
      case .openFlightmaps(let region): Self.openFlightmapsPrefix + region.rawValue
    }
  }

  /// The countries whose data the source publishes. The NATS data sets also cover the Crown
  /// Dependencies, whose aerodromes have regions of their own (see ``Airport/country``).
  public var countries: [Locale.Region] {
    switch self {
      case .UKAIP, .UKObstacles: [Self.unitedKingdom]
      case .openFlightmaps(let region): region.countries
    }
  }

  /// The format the source's data set is published in.
  public var format: AIXMDataset.Format {
    switch self {
      case .UKAIP, .UKObstacles: .AIXM51
      case .openFlightmaps: .OFMX
    }
  }

  /// The source's name.
  public var description: String { name }

  /// The source with the given ``name``, or `nil` if no source has it.
  public init?(name: String) {
    switch name {
      case Self.UKAIPName: self = .UKAIP
      case Self.UKObstaclesName: self = .UKObstacles
      default:
        guard name.hasPrefix(Self.openFlightmapsPrefix),
          let region = OpenFlightmapsRegion(
            rawValue: String(name.dropFirst(Self.openFlightmapsPrefix.count))
          )
        else { return nil }
        self = .openFlightmaps(region)
    }
  }
}

extension AIXMSource: Codable {
  public init(from decoder: any Decoder) throws {
    let container = try decoder.singleValueContainer()
    let name = try container.decode(String.self)
    guard let source = Self(name: name) else {
      throw DecodingError.dataCorruptedError(
        in: container,
        debugDescription: "“\(name)” is not an AIXM source name."
      )
    }
    self = source
  }

  public func encode(to encoder: any Encoder) throws {
    var container = encoder.singleValueContainer()
    try container.encode(name)
  }
}

/**
 A region open flightmaps publishes an OFMX snapshot for, named by its snapshot folder: the
 ICAO location indicator of the flight information region it is drawn from.
 */
public enum OpenFlightmapsRegion: String, Sendable, Codable, CaseIterable {

  /// Belgium and Luxembourg.
  case EBBU = "ebbu"

  /// Germany.
  case ED = "ed"

  /// Finland.
  case EFIN = "efin"

  /// The Netherlands.
  case EHAA = "ehaa"

  /// Denmark.
  case EKDK = "ekdk"

  /// Poland.
  case EPWW = "epww"

  /// Sweden.
  case ESAA = "esaa"

  /// South Africa.
  case FA = "fa"

  /// Namibia.
  case FYWH = "fywh"

  /// Bulgaria.
  case LBSR = "lbsr"

  /// Croatia.
  case LDZO = "ldzo"

  /// France.
  case LF = "lf"

  /// Greece.
  case LGGG = "lggg"

  /// Hungary.
  case LHCC = "lhcc"

  /// Italy.
  case LI = "li"

  /// Slovenia.
  case LJLA = "ljla"

  /// Czechia.
  case LKAA = "lkaa"

  /// Malta.
  case LMMM = "lmmm"

  /// Austria.
  case LOVV = "lovv"

  /// Romania.
  case LRBB = "lrbb"

  /// Switzerland.
  case LSAS = "lsas"

  /// Slovakia.
  case LZBB = "lzbb"

  /// The length of the prefix open flightmaps names a region's snapshot file with.
  private static let filePrefixLength = 2

  /// The countries whose aerodromes the region's snapshot publishes. A snapshot can also hold
  /// a few aerodromes just across the border.
  public var countries: [Locale.Region] {
    switch self {
      case .EBBU: [.init("BE"), .init("LU")]
      case .ED: [.init("DE")]
      case .EFIN: [.init("FI")]
      case .EHAA: [.init("NL")]
      case .EKDK: [.init("DK")]
      case .EPWW: [.init("PL")]
      case .ESAA: [.init("SE")]
      case .FA: [.init("ZA")]
      case .FYWH: [.init("NA")]
      case .LBSR: [.init("BG")]
      case .LDZO: [.init("HR")]
      case .LF: [.init("FR")]
      case .LGGG: [.init("GR")]
      case .LHCC: [.init("HU")]
      case .LI: [.init("IT")]
      case .LJLA: [.init("SI")]
      case .LKAA: [.init("CZ")]
      case .LMMM: [.init("MT")]
      case .LOVV: [.init("AT")]
      case .LRBB: [.init("RO")]
      case .LSAS: [.init("CH")]
      case .LZBB: [.init("SK")]
    }
  }

  /// The name of the region's snapshot file, such as `ofmx_lo.ofmx`.
  var snapshotFileName: String { "ofmx_\(rawValue.prefix(Self.filePrefixLength)).ofmx" }
}
