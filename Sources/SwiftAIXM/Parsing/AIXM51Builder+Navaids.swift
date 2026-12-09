import Foundation

/// AIXM 5.1 `Navaid` service types that aren't modelled as ``Navaid``s: markers, microwave
/// and transponder landing systems, and direction finders.
private let unmodelledNavaidTypes: Set<String> = [
  "MKR", "MLS", "MLS_DME", "TLS", "NDB_MKR", "DF", "SDF"
]

/// The equipment a navaid is made of, in the order its frequency and magnetic variation are
/// preferred.
enum NavaidEquipmentKind: Int, Comparable {
  case VOR, localizer, NDB, TACAN, DME

  static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// A VOR, DME, NDB, TACAN, or localizer feature, before it is joined to its `Navaid`.
struct NavaidEquipmentRecord {
  let kind: NavaidEquipmentKind
  let designator: String?
  let name: String?
  let location: Location?
  let frequency: Measurement<UnitFrequency>?
  let channel: DMEChannel?
  let magneticVariation: Measurement<UnitAngle>?
  let magneticBearing: Measurement<UnitAngle>?
  let trueBearing: Measurement<UnitAngle>?
  let authority: Reference?
}

/// A `Navaid` feature, before its equipment and references are resolved.
struct NavaidRecord {
  let id: String
  let type: String?
  let designator: String?
  let name: String?
  let location: Location?
  let servedAirport: Reference?
  let equipment: [Reference]
  let directions: [Reference]
}

/// A `DesignatedPoint` feature, before its aerodrome is resolved.
struct DesignatedPointRecord {
  let id: String
  let designator: String
  let name: String?
  let type: DesignatedPointType?
  let location: Location
  let airport: Reference?
}

extension AIXM51Builder {

  // MARK: Consuming

  func consumeNavaid(id: String, slice: XMLNode) {
    navaidRecords.append(
      NavaidRecord(
        id: id,
        type: slice.value("type"),
        designator: slice.value("designator"),
        name: slice.value("name"),
        location: Self.elevatedPoint(slice.descendant("location", "ElevatedPoint")),
        servedAirport: reference(slice.child("servedAirport")),
        equipment: slice.children("navaidEquipment").compactMap {
          reference($0.descendant("NavaidComponent", "theNavaidEquipment"))
        },
        directions: slice.children("runwayDirection").compactMap { reference($0) }
      )
    )
  }

  func consumeEquipment(kind: NavaidEquipmentKind, feature: String, id: String, slice: XMLNode) {
    equipmentByID[id] = NavaidEquipmentRecord(
      kind: kind,
      designator: slice.value("designator"),
      name: slice.value("name"),
      location: Self.elevatedPoint(slice.descendant("location", "ElevatedPoint")),
      frequency: ValueParsing.frequency(
        slice.value("frequency"),
        unit: slice.child("frequency")?.attributes["uom"]
      ),
      channel: code(slice, "channel", feature: feature, id: id, parse: DMEChannel.init(code:)),
      magneticVariation: ValueParsing.degrees(slice.value("magneticVariation")),
      magneticBearing: ValueParsing.degrees(slice.value("magneticBearing")),
      trueBearing: ValueParsing.degrees(slice.value("trueBearing")),
      authority: reference(
        slice.descendant("authority", "AuthorityForNavaidEquipment", "theOrganisationAuthority")
      )
    )
  }

  func consumeDesignatedPoint(id: String, slice: XMLNode) {
    guard let designator = slice.value("designator") else {
      report(AIXMRecordError.missingValue(feature: "DesignatedPoint", id: id, field: "designator"))
      return
    }
    guard let location = Self.point(slice.descendant("location", "Point")) else {
      report(AIXMRecordError.missingValue(feature: "DesignatedPoint", id: id, field: "location"))
      return
    }
    designatedPointRecords.append(
      DesignatedPointRecord(
        id: id,
        designator: designator,
        name: slice.value("name"),
        type: code(
          slice,
          "type",
          feature: "DesignatedPoint",
          id: id,
          parse: DesignatedPointType.init(code:)
        ),
        location: location,
        airport: reference(slice.child("airportHeliport"))
      )
    )
  }

  // MARK: Linking

  func navaids(airportCountries: [String: Locale.Region]) -> [Navaid] {
    let airportsByDirection = airportsByDirection()
    return navaidRecords.compactMap { record in
      navaid(
        from: record,
        airportCountries: airportCountries,
        airportsByDirection: airportsByDirection
      )
    }
  }

  func designatedPoints(airportCountries: [String: Locale.Region]) -> [DesignatedPoint] {
    designatedPointRecords.map { record in
      let airportID = record.airport.flatMap {
        resolve($0, from: "DesignatedPoint", id: record.id)
      }
      return DesignatedPoint(
        id: record.id,
        identifier: record.designator,
        name: record.name,
        type: record.type,
        location: record.location,
        country: airportID.flatMap { airportCountries[$0] },
        airportID: airportID
      )
    }
  }

  private func navaidType(of record: NavaidRecord) -> NavaidType? {
    guard let code = record.type else {
      report(AIXMRecordError.missingValue(feature: "Navaid", id: record.id, field: "type"))
      return nil
    }
    if let type = NavaidType(rawValue: code) { return type }
    if !unmodelledNavaidTypes.contains(code), code != "OTHER", !code.hasPrefix("OTHER:") {
      report(
        AIXMRecordError.invalidValue(feature: "Navaid", id: record.id, field: "type", value: code)
      )
    }
    return nil
  }

  private func navaid(
    from record: NavaidRecord,
    airportCountries: [String: Locale.Region],
    airportsByDirection: [String: String]
  ) -> Navaid? {
    guard let type = navaidType(of: record) else { return nil }
    let equipment = record.equipment
      .compactMap { identifier(of: $0).flatMap { equipmentByID[$0] } }
      .sorted { $0.kind < $1.kind }

    guard let identifier = record.designator ?? equipment.lazy.compactMap(\.designator).first
    else {
      report(AIXMRecordError.missingValue(feature: "Navaid", id: record.id, field: "designator"))
      return nil
    }
    let equipmentLocation = equipment.lazy.compactMap(\.location).first
    guard let location = record.location ?? equipmentLocation else {
      report(AIXMRecordError.missingValue(feature: "Navaid", id: record.id, field: "location"))
      return nil
    }

    let directionIDs = record.directions.compactMap { self.identifier(of: $0) }
    let airportID =
      record.servedAirport.flatMap { resolve($0, from: "Navaid", id: record.id) }
      ?? directionIDs.lazy.compactMap { airportsByDirection[$0] }.first
    let localizer = type.isLocalizer ? equipment.first { $0.kind == .localizer } : nil
    return Navaid(
      id: record.id,
      type: type,
      identifier: identifier,
      name: record.name ?? equipment.lazy.compactMap(\.name).first,
      location: location.with(elevation: location.elevation ?? equipmentLocation?.elevation),
      frequency: equipment.lazy.filter { $0.kind != .DME && $0.kind != .TACAN }
        .compactMap(\.frequency).first,
      DMEChannel: equipment.lazy.compactMap(\.channel).first,
      magneticVariation: equipment.lazy.compactMap(\.magneticVariation).first,
      course: localizer?.magneticBearing ?? localizer?.trueBearing,
      isCourseTrue: localizer?.magneticBearing == nil && localizer?.trueBearing != nil,
      country: equipment.lazy.compactMap { self.country(ofOrganisation: $0.authority) }.first
        ?? airportID.flatMap { airportCountries[$0] },
      airportID: airportID,
      runwayDirectionID: type.isLocalizer ? directionIDs.first : nil
    )
  }
}
