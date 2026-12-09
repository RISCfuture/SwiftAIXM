public import Foundation

/// A named geographical position used in routes, procedures, and visual navigation: a
/// waypoint or a visual reporting point.
public struct DesignatedPoint: Sendable, Codable, Hashable, Identifiable {

  /// The record's identifier, the same from one cycle to the next: the AIXM 5.1
  /// `DesignatedPoint` feature's `gml:identifier` UUID, or the `mid` of the open flightmaps
  /// `DpnUid`.
  public let id: String

  /// The point's designator, such as `"BIG"` or `"VP183"`.
  public let identifier: String

  /// The point's name.
  public let name: String?

  /// The kind of point.
  public let type: DesignatedPointType?

  /// The point's position.
  public let location: Location

  /// The country the point is in, where the data set gives one: the ``Airport/country`` of
  /// the aerodrome it belongs to.
  public let country: Locale.Region?

  /// The ``Airport/id`` of the aerodrome the point belongs to, such as for a visual reporting
  /// point.
  public let airportID: String?

  /// Creates a designated point record.
  public init(
    id: String,
    identifier: String,
    name: String?,
    type: DesignatedPointType?,
    location: Location,
    country: Locale.Region?,
    airportID: String?
  ) {
    self.id = id
    self.identifier = identifier
    self.name = name
    self.type = type
    self.location = location
    self.country = country
    self.airportID = airportID
  }
}

/// The kind of ``DesignatedPoint``.
public enum DesignatedPointType: String, Sendable, Codable, CaseIterable {

  /// A point with a five-letter ICAO name code.
  case ICAO

  /// A point identified by its coordinates.
  case coordinates = "COORD"

  /// A computer navigation fix.
  case computerNavigationFix = "CNF"

  /// A point designed for a procedure.
  case designed = "DESIGNED"

  /// A point on a military training route.
  case militaryTrainingRoute = "MTR"

  /// A point in a terminal area.
  case terminal = "TERMINAL"

  /// A point defined by a bearing and distance from a navaid.
  case bearingDistance = "BRG_DIST"

  /// A point associated with an aerodrome (OFMX).
  case aerodrome = "ADHP"

  /// A visual reporting point (OFMX).
  case visualReportingPoint = "VFR-RP"

  /// A compulsory visual reporting point (OFMX).
  case compulsoryVisualReportingPoint = "VFR-MRP"

  /// An en-route visual reporting point (OFMX).
  case visualEnRoutePoint = "VFR-ENR"

  /// A visual reporting point for gliders (OFMX).
  case gliderReportingPoint = "VFR-GLDR"

  /// A visual reporting point for helicopters (OFMX).
  case helicopterReportingPoint = "VFR-HELI"

  /// A town used as a visual reference (OFMX).
  case town = "TOWN"

  /// A mountain top used as a visual reference (OFMX).
  case mountainTop = "MOUNTAIN-TOP"

  /// A mountain pass (OFMX).
  case mountainPass = "MOUNTAIN-PASS"

  /// A kind the data set describes as `OTHER`.
  case other = "OTHER"

  /// Reads a code as written in an AIXM 5.1 or OFMX data set.
  init?(code: String) {
    guard let value = Self(rawValue: code) ?? Self(otherCode: code) else { return nil }
    self = value
  }
}
