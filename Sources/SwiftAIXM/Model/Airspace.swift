public import Foundation

/// A volume of airspace: its kind, class, vertical limits, lateral boundary, and when it is
/// active.
public struct Airspace: Sendable, Codable, Hashable, Identifiable {

  /// The record's identifier, the same from one cycle to the next: the AIXM 5.1 `Airspace`
  /// feature's `gml:identifier` UUID, or the `mid` of the open flightmaps `AseUid`.
  public let id: String

  /// The kind of airspace.
  public let type: AirspaceType?

  /// The airspace class.
  public let airspaceClass: AirspaceClass?

  /// The airspace's designator, such as `"EGR312"`.
  public let designator: String?

  /// The airspace's name.
  public let name: String?

  /// The airspace's upper limit.
  public let upperLimit: VerticalLimit?

  /// The airspace's lower limit.
  public let lowerLimit: VerticalLimit?

  /**
   The airspace's lateral boundary, as one or more closed rings whose union is the airspace.

   Each ring's first and last positions are the same. Arcs and circles are approximated by
   positions no more than 2° apart as seen from their centre, and parts of a boundary that
   follow a border or coastline are replaced by the border's own positions.
   */
  public let boundary: [[Location]]

  /// When the airspace is active, and for what.
  public let activations: [AirspaceActivation]

  /// Creates an airspace record.
  public init(
    id: String,
    type: AirspaceType?,
    airspaceClass: AirspaceClass?,
    designator: String?,
    name: String?,
    upperLimit: VerticalLimit?,
    lowerLimit: VerticalLimit?,
    boundary: [[Location]],
    activations: [AirspaceActivation]
  ) {
    self.id = id
    self.type = type
    self.airspaceClass = airspaceClass
    self.designator = designator
    self.name = name
    self.upperLimit = upperLimit
    self.lowerLimit = lowerLimit
    self.boundary = boundary
    self.activations = activations
  }
}

/// An ICAO airspace class.
public enum AirspaceClass: String, Sendable, Codable, CaseIterable {

  /// Class A.
  case A

  /// Class B.
  case B

  /// Class C.
  case C

  /// Class D.
  case D

  /// Class E.
  case E

  /// Class F.
  case F

  /// Class G.
  case G

  /// A class the data set describes as `OTHER`.
  case other = "OTHER"

  /// Reads a code as written in an AIXM 5.1 or OFMX data set.
  init?(code: String) {
    guard let value = Self(rawValue: code) ?? Self(otherCode: code) else { return nil }
    self = value
  }
}

/**
 The upper or lower limit of an ``Airspace``.

 A limit is measured from a datum: the ground, mean sea level, the WGS-84 ellipsoid, or the
 standard pressure level for a flight level.
 */
public enum VerticalLimit: Sendable, Codable, Hashable {

  /// The surface of the earth.
  case surface

  /// A height above ground level.
  case aboveGroundLevel(Measurement<UnitLength>)

  /// An altitude above mean sea level.
  case aboveMeanSeaLevel(Measurement<UnitLength>)

  /// A height above the WGS-84 ellipsoid.
  case aboveEllipsoid(Measurement<UnitLength>)

  /// A flight level, in hundreds of feet of pressure altitude.
  case flightLevel(UInt)

  /// No upper limit.
  case unlimited
}

/// When an ``Airspace`` is active, and for what.
public struct AirspaceActivation: Sendable, Codable, Hashable {

  /// What the airspace is used for while active.
  public let activity: AirspaceActivity?

  /// Whether the airspace is active or only available for activation.
  public let status: AirspaceActivationStatus?

  /// The hours the activation applies.
  public let hours: OperatingHours?

  /// The hours or conditions as published text, such as `"Activated by NOTAM."`.
  public let remarks: String?

  /// Creates an activation record.
  public init(
    activity: AirspaceActivity?,
    status: AirspaceActivationStatus?,
    hours: OperatingHours?,
    remarks: String?
  ) {
    self.activity = activity
    self.status = status
    self.hours = hours
    self.remarks = remarks
  }
}

/// Whether an ``Airspace`` is active during an ``AirspaceActivation``.
public enum AirspaceActivationStatus: String, Sendable, Codable, CaseIterable {

  /// Available to be activated, by NOTAM or on request.
  case availableForActivation = "AVBL_FOR_ACTIVATION"

  /// Active.
  case active = "ACTIVE"

  /// In use.
  case inUse = "IN_USE"

  /// Not active.
  case inactive = "INACTIVE"

  /// Active from time to time.
  case intermittent = "INTERMITTENT"

  /// A status the data set describes as `OTHER`.
  case other = "OTHER"

  /// Reads a code as written in an AIXM 5.1 data set.
  init?(code: String) {
    guard let value = Self(rawValue: code) ?? Self(otherCode: code) else { return nil }
    self = value
  }
}
