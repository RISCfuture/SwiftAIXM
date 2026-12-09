public import Foundation

/// An aerodrome or heliport, with its runways and radio services.
public struct Airport: Sendable, Hashable, Identifiable {

  /// The record's identifier, the same from one cycle to the next: the AIXM 5.1
  /// `AirportHeliport` feature's `gml:identifier` UUID, or the `mid` of the open flightmaps
  /// `AhpUid` (its aerodrome code where it has no `mid`).
  public let id: String

  /// The aerodrome's designator. This is its ICAO location indicator when it has one, or a
  /// national code otherwise.
  public let designator: String

  /// The ICAO location indicator, if the aerodrome has one.
  public let ICAOIdentifier: String?

  /// The IATA code, if the aerodrome has one.
  public let IATAIdentifier: String?

  /// The aerodrome's name.
  public let name: String

  /// The city the aerodrome serves.
  public let city: String?

  /// The kind of aerodrome.
  public let type: AirportType?

  /// The aerodrome reference point, with the aerodrome's elevation.
  public let referencePoint: Location?

  /// The magnetic variation, positive east.
  public let magneticVariation: Measurement<UnitAngle>?

  /**
   The country the aerodrome is in, where the data set gives one: from the nationality
   letters of its ICAO location indicator, which also tell apart territories such as the
   Crown Dependencies, or otherwise from the state responsible for it.
   */
  public let country: Locale.Region?

  /// The aerodrome's runways (and, for heliports, final approach and takeoff areas).
  public let runways: [Runway]

  /// The air traffic and information services the aerodrome is served by, with their radio
  /// channels.
  public let radioServices: [RadioService]

  /// Creates an aerodrome record.
  public init(
    id: String,
    designator: String,
    ICAOIdentifier: String?,
    IATAIdentifier: String?,
    name: String,
    city: String?,
    type: AirportType?,
    referencePoint: Location?,
    magneticVariation: Measurement<UnitAngle>?,
    runways: [Runway],
    country: Locale.Region? = nil,
    radioServices: [RadioService] = []
  ) {
    self.id = id
    self.designator = designator
    self.ICAOIdentifier = ICAOIdentifier
    self.IATAIdentifier = IATAIdentifier
    self.name = name
    self.city = city
    self.type = type
    self.referencePoint = referencePoint
    self.magneticVariation = magneticVariation
    self.runways = runways
    self.country = country
    self.radioServices = radioServices
  }
}

extension Airport: Codable {
  /// Decodes an aerodrome. A country the encoding leaves out is `nil`, and radio services empty.
  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    id = try container.decode(String.self, forKey: .id)
    designator = try container.decode(String.self, forKey: .designator)
    ICAOIdentifier = try container.decodeIfPresent(String.self, forKey: .ICAOIdentifier)
    IATAIdentifier = try container.decodeIfPresent(String.self, forKey: .IATAIdentifier)
    name = try container.decode(String.self, forKey: .name)
    city = try container.decodeIfPresent(String.self, forKey: .city)
    type = try container.decodeIfPresent(AirportType.self, forKey: .type)
    referencePoint = try container.decodeIfPresent(Location.self, forKey: .referencePoint)
    magneticVariation = try container.decodeIfPresent(
      Measurement<UnitAngle>.self,
      forKey: .magneticVariation
    )
    country = try container.decodeIfPresent(Locale.Region.self, forKey: .country)
    runways = try container.decode([Runway].self, forKey: .runways)
    radioServices =
      try container.decodeIfPresent([RadioService].self, forKey: .radioServices) ?? []
  }

  private enum CodingKeys: String, CodingKey {
    case id, designator, ICAOIdentifier, IATAIdentifier, name, city, type, referencePoint,
      magneticVariation, country, runways, radioServices
  }
}
