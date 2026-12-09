public import Foundation

/// A radio navigation aid: a VOR, DME, NDB, TACAN, or a combination of them, or an instrument
/// landing system's localizer.
public struct Navaid: Sendable, Codable, Hashable, Identifiable {

  /// The record's identifier, the same from one cycle to the next: the AIXM 5.1 `Navaid`
  /// feature's `gml:identifier` UUID, or the `mid` of the open flightmaps `VorUid`, `DmeUid`,
  /// `NdbUid`, or `TcnUid`.
  public let id: String

  /// The kind of navaid.
  public let type: NavaidType

  /// The identifier the navaid transmits, such as `"LON"` or `"ISED"`.
  public let identifier: String

  /// The navaid's name.
  public let name: String?

  /// The navaid's position, with its elevation where the data set gives one.
  public let location: Location

  /// The frequency the navaid transmits on: the VOR, NDB, or localizer frequency. A DME or
  /// TACAN on its own has a ``DMEChannel`` instead.
  public let frequency: Measurement<UnitFrequency>?

  /// The DME or TACAN channel.
  public let DMEChannel: DMEChannel?

  /// The magnetic variation at the navaid, positive east.
  public let magneticVariation: Measurement<UnitAngle>?

  /// The localizer course, as a magnetic bearing, or a true bearing where the data set gives
  /// no magnetic one. Only localizers have a course.
  public let course: Measurement<UnitAngle>?

  /// Whether ``course`` is a true bearing rather than a magnetic one.
  public let isCourseTrue: Bool

  /// The country the navaid is in, where the data set gives one: through the state
  /// authority responsible for it, or the ``Airport/country`` of the aerodrome it serves.
  public let country: Locale.Region?

  /// The ``Airport/id`` of the aerodrome the navaid serves, if any: the one the data set names,
  /// or the aerodrome of the runway direction it serves.
  public let airportID: String?

  /// The ``RunwayDirection/id`` of the runway direction a localizer serves, if any.
  public let runwayDirectionID: String?

  /// Creates a navaid record.
  public init(
    id: String,
    type: NavaidType,
    identifier: String,
    name: String?,
    location: Location,
    frequency: Measurement<UnitFrequency>?,
    DMEChannel: DMEChannel?,
    magneticVariation: Measurement<UnitAngle>?,
    course: Measurement<UnitAngle>? = nil,
    isCourseTrue: Bool = false,
    country: Locale.Region?,
    airportID: String?,
    runwayDirectionID: String? = nil
  ) {
    self.id = id
    self.type = type
    self.identifier = identifier
    self.name = name
    self.location = location
    self.frequency = frequency
    self.DMEChannel = DMEChannel
    self.magneticVariation = magneticVariation
    self.course = course
    self.isCourseTrue = isCourseTrue
    self.country = country
    self.airportID = airportID
    self.runwayDirectionID = runwayDirectionID
  }
}

/// The kind of ``Navaid``.
public enum NavaidType: String, Sendable, Codable, CaseIterable {

  /// A VHF omnidirectional range.
  case VOR

  /// Distance measuring equipment.
  case DME

  /// A non-directional beacon.
  case NDB

  /// A tactical air navigation aid.
  case TACAN

  /// A VOR co-located with a TACAN.
  case VORTAC

  /// A VOR co-located with a DME.
  case VOR_DME

  /// An NDB co-located with a DME.
  case NDB_DME

  /// An instrument landing system, represented by its localizer.
  case ILS

  /// An instrument landing system with a DME, represented by its localizer.
  case ILS_DME

  /// A localizer without a glide path.
  case LOC

  /// A localizer with a DME.
  case LOC_DME

  /// Whether the navaid is a localizer, alone or as part of an instrument landing system.
  public var isLocalizer: Bool {
    switch self {
      case .ILS, .ILS_DME, .LOC, .LOC_DME: true
      default: false
    }
  }

  /// Whether the navaid includes distance measuring equipment.
  public var hasDME: Bool {
    switch self {
      case .DME, .TACAN, .VORTAC, .VOR_DME, .NDB_DME, .ILS_DME, .LOC_DME: true
      default: false
    }
  }
}

/// A DME or TACAN channel, such as `112X`.
public struct DMEChannel: Sendable, Codable, Hashable, CustomStringConvertible {

  /// The highest channel number.
  private static let maximumNumber: UInt8 = 126

  /// The channel number, 1 to 126.
  public let number: UInt8

  /// The channel's band.
  public let band: Band

  /// The channel as written, such as `112X`.
  public var description: String { "\(number)\(band.rawValue)" }

  /// Creates a channel from its number and band.
  public init(number: UInt8, band: Band) {
    self.number = number
    self.band = band
  }

  /// Reads a channel written as its number followed by its band, such as `112X`.
  init?(code: String) {
    guard let bandLetter = code.last, let band = Band(rawValue: String(bandLetter)),
      let number = UInt8(code.dropLast()), (1...Self.maximumNumber).contains(number)
    else { return nil }
    self.init(number: number, band: band)
  }

  /// A DME channel band.
  public enum Band: String, Sendable, Codable, CaseIterable {

    /// The X band.
    case X

    /// The Y band.
    case Y

    /// The W band, paired with precision approach frequencies.
    case W

    /// The Z band, paired with precision approach frequencies.
    case Z
  }
}
