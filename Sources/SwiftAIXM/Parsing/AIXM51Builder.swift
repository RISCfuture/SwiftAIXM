import Foundation

/**
 Builds model records from an AIXM 5.1 or 5.1.1 `AIXMBasicMessage`.

 Each feature contributes the time slice in effect on the effective date: a `BASELINE`
 or `SNAPSHOT` slice whose valid time contains that date, taking the highest sequence
 and correction number when several do. Features whose lifetime has ended are dropped.
 Features refer to each other by `xlink:href`, either `urn:uuid:` identifiers or local
 `#` references, which are resolved once the whole message has been read.
 */
final class AIXM51Builder: FeatureBuilder {
  private static let currentInterpretations: Set<String> = ["BASELINE", "SNAPSHOT"]
  private static let uuidPrefix = "urn:uuid:"
  private static let messageMetadata = "messageMetadata"
  private static let stateOrganisation = "STATE"

  /// The equipment features a `Navaid` is made of.
  static let navaidEquipment: [String: NavaidEquipmentKind] = [
    "VOR": .VOR, "DME": .DME, "NDB": .NDB, "TACAN": .TACAN, "Localizer": .localizer
  ]

  /// The features that provide radio services.
  static let serviceFeatures: Set<String> = [
    "AirTrafficControlService", "InformationService", "GroundTrafficControlService",
    "AirTrafficManagementService", "SearchRescueService"
  ]

  let featureNames = Set<String>(
    [
      "AirportHeliport", "Runway", "RunwayDirection", "RunwayCentrelinePoint", "Navaid",
      "Glidepath", "VisualGlideSlopeIndicator", "VerticalStructure", "DesignatedPoint",
      "Airspace", "GeoBorder", "OrganisationAuthority", "Unit", "RadioCommunicationChannel",
      messageMetadata
    ]
  ).union(navaidEquipment.keys).union(serviceFeatures)

  private let effectiveDate: Date
  let report: (any Error) -> Void

  private var identifiersByLocalID = [String: String]()
  private var airportRecords = [AirportRecord]()
  private var runwayRecords = [RunwayRecord]()
  private var directionRecords = [DirectionRecord]()
  private var pointRecords = [PointRecord]()
  var navaidRecords = [NavaidRecord]()
  var equipmentByID = [String: NavaidEquipmentRecord]()
  private var glidepathsByID = [String: Glidepath]()
  private var visualGlideSlopeRecords = [
    (id: String, direction: Reference, indicator: VisualGlideSlope)
  ]()
  private var obstacles = [Obstacle]()
  var designatedPointRecords = [DesignatedPointRecord]()
  var airspaceRecords = [AirspaceRecord]()
  var bordersByID = [String: [Location]]()
  var stateDesignatorsByOrganisation = [String: String]()
  var unitAirportsByID = [String: Reference]()
  var serviceRecords = [ServiceRecord]()
  var channelsByID = [String: RadioChannel]()
  private var messagePeriod: (begin: Date?, end: Date?) = (nil, nil)

  init(effectiveDate: Date, report: @escaping (any Error) -> Void) {
    self.effectiveDate = effectiveDate
    self.report = report
  }

  static func lengthValue(_ node: XMLNode?) -> Measurement<UnitLength>? {
    guard let node else { return nil }
    return ValueParsing.length(node.value, unit: node.attributes["uom"])
  }

  private static func sequence(of slice: XMLNode) -> (Int, Int) {
    (
      slice.value("sequenceNumber").flatMap(Int.init) ?? 0,
      slice.value("correctionNumber").flatMap(Int.init) ?? 0
    )
  }

  static func elevatedPoint(_ node: XMLNode?) -> Location? {
    guard let node,
      let location = ValueParsing.positions(
        node.value("pos"),
        srsName: node.attributes["srsName"] ?? node.child("pos")?.attributes["srsName"]
      )?.first
    else { return nil }
    return location.with(elevation: lengthValue(node.child("elevation")))
  }

  /// A GML point: a `pos` in the reference system named on the point or the `pos`.
  static func point(_ node: XMLNode?) -> Location? {
    guard let node else { return nil }
    return ValueParsing.positions(
      node.value("pos"),
      srsName: node.child("pos")?.attributes["srsName"] ?? node.attributes["srsName"]
    )?.first
  }

  func consume(_ feature: XMLNode) {
    if feature.name == Self.messageMetadata {
      consumeMessageMetadata(feature)
      return
    }
    guard let id = feature.value("identifier") else {
      report(
        AIXMRecordError.missingValue(
          feature: feature.name,
          id: feature.attributes["id"] ?? "",
          field: "gml:identifier"
        )
      )
      return
    }
    if let localID = feature.attributes["id"] { identifiersByLocalID[localID] = id }
    guard let slice = currentSlice(of: feature) else { return }

    switch feature.name {
      case "AirportHeliport": consumeAirport(id: id, slice: slice)
      case "Runway": consumeRunway(id: id, slice: slice)
      case "RunwayDirection": consumeDirection(id: id, slice: slice)
      case "RunwayCentrelinePoint": consumePoint(id: id, slice: slice)
      case "Navaid": consumeNavaid(id: id, slice: slice)
      case "Glidepath": consumeGlidepath(id: id, slice: slice)
      case "VisualGlideSlopeIndicator": consumeVisualGlideSlope(id: id, slice: slice)
      case "VerticalStructure": consumeObstacle(id: id, slice: slice)
      case "DesignatedPoint": consumeDesignatedPoint(id: id, slice: slice)
      case "Airspace": consumeAirspace(id: id, slice: slice)
      case "GeoBorder": consumeBorder(id: id, slice: slice)
      case "OrganisationAuthority": consumeOrganisation(id: id, slice: slice)
      case "Unit": consumeUnit(id: id, slice: slice)
      case "RadioCommunicationChannel": consumeChannel(id: id, slice: slice)
      case let name where Self.serviceFeatures.contains(name):
        consumeService(feature: name, id: id, slice: slice)
      case let name:
        if let kind = Self.navaidEquipment[name] {
          consumeEquipment(kind: kind, feature: name, id: id, slice: slice)
        }
    }
  }

  func finish() -> ParsedFeatures {
    let airports = linkedAirports()
    let airportCountries = Dictionary(
      airports.compactMap { airport in airport.country.map { (airport.id, $0) } },
      uniquingKeysWith: { first, _ in first }
    )
    return ParsedFeatures(
      airports: airports,
      obstacles: obstacles,
      navaids: navaids(airportCountries: airportCountries),
      designatedPoints: designatedPoints(airportCountries: airportCountries),
      airspaces: airspaces(),
      effectiveFrom: messagePeriod.begin,
      effectiveUntil: messagePeriod.end
    )
  }

  /// The country of a state organisation, by its nationality letters.
  func country(ofOrganisation reference: Reference?) -> Locale.Region? {
    guard let organisationID = identifier(of: reference) else { return nil }
    return NationalityLetters.region(of: stateDesignatorsByOrganisation[organisationID])
  }

  private func linkedAirports() -> [Airport] {
    let directionsByRunway = Dictionary(grouping: linkedDirections()) { $0.runwayID }
    let runwaysByAirport = Dictionary(
      grouping: runwayRecords.compactMap { record -> (airportID: String, runway: Runway)? in
        guard let airportID = resolve(record.airport, from: "Runway", id: record.id) else {
          return nil
        }
        let directions = (directionsByRunway[record.id] ?? []).map(\.direction)
        return (airportID, record.runway(directions: directions))
      },
      by: \.airportID
    )

    let servicesByAirport = radioServicesByAirport()

    return airportRecords.map { record in
      record.airport(
        runways: (runwaysByAirport[record.id] ?? []).map(\.runway)
          .sorted { $0.designator < $1.designator },
        country: NationalityLetters.region(of: record.ICAOIdentifier)
          ?? country(ofOrganisation: record.organisation),
        radioServices: servicesByAirport[record.id] ?? []
      )
    }
  }

  /// The period the message's metadata says its data is effective for.
  private func consumeMessageMetadata(_ metadata: XMLNode) {
    guard
      let period = metadata.descendants(named: "temporalElement").lazy
        .compactMap({ $0.descendants(named: "TimePeriod").first }).first
    else { return }
    messagePeriod = (
      ValueParsing.date(period.value("beginPosition")),
      ValueParsing.date(period.value("endPosition"))
    )
  }

  // MARK: - Time slices

  private func currentSlice(of feature: XMLNode) -> XMLNode? {
    feature.children("timeSlice")
      .compactMap(\.children.first)
      .filter { isCurrent($0) }
      .max { Self.sequence(of: $0) < Self.sequence(of: $1) }
  }

  private func isCurrent(_ slice: XMLNode) -> Bool {
    guard let interpretation = slice.value("interpretation"),
      Self.currentInterpretations.contains(interpretation)
    else { return false }

    if let lifetimeEnd = ValueParsing.date(
      slice.value("featureLifetime", "TimePeriod", "endPosition")
    ), lifetimeEnd <= effectiveDate {
      return false
    }

    guard let period = slice.descendant("validTime", "TimePeriod") else { return true }
    if let begin = ValueParsing.date(period.value("beginPosition")), begin > effectiveDate {
      return false
    }
    if let end = ValueParsing.date(period.value("endPosition")), end <= effectiveDate {
      return false
    }
    return true
  }

  // MARK: - References

  func reference(_ node: XMLNode?) -> Reference? {
    node?.attributes["href"].map(Reference.init)
  }

  /// The feature identifier a reference names, or `nil` without reporting a problem.
  func identifier(of reference: Reference?) -> String? {
    guard let reference else { return nil }
    if reference.href.hasPrefix(Self.uuidPrefix) {
      return String(reference.href.dropFirst(Self.uuidPrefix.count))
    }
    if reference.href.hasPrefix("#") {
      return identifiersByLocalID[String(reference.href.dropFirst())]
    }
    return nil
  }

  func resolve(_ reference: Reference?, from feature: String, id: String) -> String? {
    guard let reference else {
      report(AIXMRecordError.missingValue(feature: feature, id: id, field: "reference"))
      return nil
    }
    if let identifier = identifier(of: reference) { return identifier }
    report(AIXMRecordError.unresolvedReference(feature: feature, id: id, reference: reference.href))
    return nil
  }

  /// The organisation designator of a state, by organisation identifier.
  private func consumeOrganisation(id: String, slice: XMLNode) {
    guard slice.value("type") == Self.stateOrganisation, let designator = slice.value("designator")
    else { return }
    stateDesignatorsByOrganisation[id] = designator
  }

  // MARK: - Features

  private func consumeAirport(id: String, slice: XMLNode) {
    guard let designator = slice.value("designator") else {
      report(AIXMRecordError.missingValue(feature: "AirportHeliport", id: id, field: "designator"))
      return
    }
    airportRecords.append(
      AirportRecord(
        id: id,
        designator: designator,
        ICAOIdentifier: slice.value("locationIndicatorICAO"),
        IATAIdentifier: slice.value("designatorIATA"),
        name: slice.value("name") ?? designator,
        city: slice.value("servedCity", "City", "name"),
        type: code(
          slice,
          "type",
          feature: "AirportHeliport",
          id: id,
          parse: AirportType.init(code:)
        ),
        referencePoint: Self.elevatedPoint(slice.descendant("ARP", "ElevatedPoint"))?
          .with(elevation: Self.lengthValue(slice.child("fieldElevation"))),
        magneticVariation: ValueParsing.degrees(slice.value("magneticVariation")),
        organisation: reference(
          slice.descendant(
            "responsibleOrganisation",
            "AirportHeliportResponsibilityOrganisation",
            "theOrganisationAuthority"
          )
        )
      )
    )
  }

  private func consumeRunway(id: String, slice: XMLNode) {
    guard let designator = slice.value("designator") else {
      report(AIXMRecordError.missingValue(feature: "Runway", id: id, field: "designator"))
      return
    }
    runwayRecords.append(
      RunwayRecord(
        id: id,
        airport: reference(slice.child("associatedAirportHeliport")),
        designator: designator,
        isFixedWing: code(slice, "type", feature: "Runway", id: id, parse: RunwayType.init(code:))
          .map { $0 == .runway } ?? true,
        length: Self.lengthValue(slice.child("nominalLength")),
        width: Self.lengthValue(slice.child("nominalWidth")),
        composition: code(
          slice.descendant("surfaceProperties", "SurfaceCharacteristics"),
          "composition",
          feature: "Runway",
          id: id,
          parse: SurfaceComposition.init(code:)
        )
      )
    )
  }

  private func consumeDirection(id: String, slice: XMLNode) {
    guard let designator = slice.value("designator") else {
      report(AIXMRecordError.missingValue(feature: "RunwayDirection", id: id, field: "designator"))
      return
    }
    directionRecords.append(
      DirectionRecord(
        id: id,
        runway: reference(slice.child("usedRunway")),
        designator: designator,
        trueBearing: ValueParsing.degrees(slice.value("trueBearing")),
        magneticBearing: ValueParsing.degrees(slice.value("magneticBearing")),
        touchdownZoneElevation: Self.lengthValue(slice.child("elevationTDZ"))
      )
    )
  }

  /// Each declared distance can carry several scheduled values; the longest is the one
  /// available without restriction.
  private func consumePoint(id: String, slice: XMLNode) {
    let distances = slice.children("associatedDeclaredDistance")
      .compactMap { $0.child("RunwayDeclaredDistance") }
      .compactMap { distance -> (DeclaredDistanceType, Measurement<UnitLength>)? in
        let values = distance.children("declaredValue").compactMap {
          Self.lengthValue($0.descendant("RunwayDeclaredDistanceValue", "distance"))
        }
        guard
          let type = code(
            distance,
            "type",
            feature: "RunwayCentrelinePoint",
            id: id,
            parse: DeclaredDistanceType.init(code:)
          ),
          let longest = values.max()
        else { return nil }
        return (type, longest)
      }

    pointRecords.append(
      PointRecord(
        id: id,
        direction: reference(slice.child("onRunway")),
        role: code(
          slice,
          "role",
          feature: "RunwayCentrelinePoint",
          id: id,
          parse: RunwayPointRole.init(code:)
        ),
        point: Self.elevatedPoint(slice.descendant("location", "ElevatedPoint")),
        declaredDistances: Dictionary(distances, uniquingKeysWith: { first, _ in first })
      )
    )
  }

  private func consumeGlidepath(id: String, slice: XMLNode) {
    glidepathsByID[id] = Glidepath(
      angle: ValueParsing.degrees(slice.value("slope")),
      referenceDatumHeight: Self.lengthValue(slice.child("rdh"))
    )
  }

  private func consumeVisualGlideSlope(id: String, slice: XMLNode) {
    for direction in slice.children("runwayDirection").compactMap({ reference($0) }) {
      visualGlideSlopeRecords.append(
        (
          id,
          direction,
          VisualGlideSlope(
            angle: ValueParsing.degrees(slice.value("slopeAngle")),
            minimumEyeHeightOverThreshold: Self.lengthValue(
              slice.child("minimumEyeHeightOverThreshold")
            )
          )
        )
      )
    }
  }

  private func consumeObstacle(id: String, slice: XMLNode) {
    let parts = slice.children("part")
      .compactMap { $0.child("VerticalStructurePart") }
      .compactMap { obstaclePart($0, obstacleID: id) }
    guard !parts.isEmpty else {
      report(AIXMRecordError.missingValue(feature: "VerticalStructure", id: id, field: "part"))
      return
    }
    obstacles.append(
      Obstacle(
        id: id,
        name: slice.value("name"),
        type: code(
          slice,
          "type",
          feature: "VerticalStructure",
          id: id,
          parse: ObstacleType.init(code:)
        ),
        isLighted: code(
          slice,
          "lighted",
          feature: "VerticalStructure",
          id: id,
          parse: YesNo.init(code:)
        )?.answer,
        parts: parts
      )
    )
  }

  private func obstaclePart(_ part: XMLNode, obstacleID: String) -> ObstaclePart? {
    let height = Self.lengthValue(part.child("verticalExtent"))

    if let point = part.descendant("horizontalProjection_location", "ElevatedPoint") {
      guard let location = Self.elevatedPoint(point) else {
        report(
          AIXMRecordError.invalidValue(
            feature: "VerticalStructure",
            id: obstacleID,
            field: "horizontalProjection_location",
            value: point.value("pos") ?? ""
          )
        )
        return nil
      }
      return ObstaclePart(
        geometry: .point(location.with(elevation: nil)),
        topElevation: location.elevation,
        height: height
      )
    }

    if let curve = part.descendant("horizontalProjection_linearExtent", "ElevatedCurve") {
      return extentPart(curve, height: height, makeGeometry: ObstacleGeometry.line)
    }
    if let surface = part.descendant("horizontalProjection_surfaceExtent", "ElevatedSurface") {
      return extentPart(surface, height: height, makeGeometry: ObstacleGeometry.surface)
    }
    return nil
  }

  private func extentPart(
    _ extent: XMLNode,
    height: Measurement<UnitLength>?,
    makeGeometry: ([Location]) -> ObstacleGeometry
  ) -> ObstaclePart? {
    let srsName = extent.attributes["srsName"]
    let locations = (extent.descendants(named: "posList") + extent.descendants(named: "pos"))
      .flatMap {
        ValueParsing.positions($0.value, srsName: $0.attributes["srsName"] ?? srsName) ?? []
      }
    guard !locations.isEmpty else { return nil }
    return ObstaclePart(
      geometry: makeGeometry(locations),
      topElevation: Self.lengthValue(extent.child("elevation")),
      height: height
    )
  }

  // MARK: - Linking

  /// The aerodrome of each runway direction, through its runway, by direction identifier.
  func airportsByDirection() -> [String: String] {
    let airportsByRunway = Dictionary(
      runwayRecords.compactMap { runway in identifier(of: runway.airport).map { (runway.id, $0) } },
      uniquingKeysWith: { first, _ in first }
    )
    return Dictionary(
      directionRecords.compactMap { direction in
        identifier(of: direction.runway).flatMap { airportsByRunway[$0] }.map { (direction.id, $0) }
      },
      uniquingKeysWith: { first, _ in first }
    )
  }

  private func linkedDirections() -> [(runwayID: String, direction: RunwayDirection)] {
    let pointsByDirection = Dictionary(
      grouping: pointRecords.compactMap { record -> (String, PointRecord)? in
        resolve(record.direction, from: "RunwayCentrelinePoint", id: record.id).map { ($0, record) }
      },
      by: \.0
    ).mapValues { $0.map(\.1) }
    let glidepaths = glidepathsByDirection()
    let visualGlideSlopes = Dictionary(
      visualGlideSlopeRecords.compactMap { record -> (String, VisualGlideSlope)? in
        resolve(record.direction, from: "VisualGlideSlopeIndicator", id: record.id).map {
          ($0, record.indicator)
        }
      },
      uniquingKeysWith: { first, _ in first }
    )

    return directionRecords.compactMap { record in
      guard let runwayID = resolve(record.runway, from: "RunwayDirection", id: record.id) else {
        return nil
      }
      return (
        runwayID,
        record.direction(
          points: pointsByDirection[record.id] ?? [],
          glidepath: glidepaths[record.id],
          visualGlideSlope: visualGlideSlopes[record.id]
        )
      )
    }
  }

  private func glidepathsByDirection() -> [String: Glidepath] {
    var glidepaths = [String: Glidepath]()
    for navaid in navaidRecords {
      let glidepath = navaid.equipment.lazy
        .compactMap { self.resolve($0, from: "Navaid", id: navaid.id) }
        .compactMap { self.glidepathsByID[$0] }
        .first
      guard let glidepath else { continue }
      for direction in navaid.directions {
        guard let directionID = resolve(direction, from: "Navaid", id: navaid.id) else { continue }
        glidepaths[directionID] = glidepath
      }
    }
    return glidepaths
  }
}

// MARK: - Intermediate records

/// An unresolved `xlink:href`.
struct Reference {
  let href: String
}

private struct AirportRecord {
  let id: String
  let designator: String
  let ICAOIdentifier: String?
  let IATAIdentifier: String?
  let name: String
  let city: String?
  let type: AirportType?
  let referencePoint: Location?
  let magneticVariation: Measurement<UnitAngle>?
  let organisation: Reference?

  func airport(
    runways: [Runway],
    country: Locale.Region?,
    radioServices: [RadioService]
  ) -> Airport {
    Airport(
      id: id,
      designator: designator,
      ICAOIdentifier: ICAOIdentifier,
      IATAIdentifier: IATAIdentifier,
      name: name,
      city: city,
      type: type,
      referencePoint: referencePoint,
      magneticVariation: magneticVariation,
      runways: runways,
      country: country,
      radioServices: radioServices
    )
  }
}

private struct RunwayRecord {
  let id: String
  let airport: Reference?
  let designator: String
  let isFixedWing: Bool
  let length: Measurement<UnitLength>?
  let width: Measurement<UnitLength>?
  let composition: SurfaceComposition?

  func runway(directions: [RunwayDirection]) -> Runway {
    Runway(
      id: id,
      designator: designator,
      isFixedWing: isFixedWing,
      length: length,
      width: width,
      composition: composition,
      directions: directions.sorted { $0.designator < $1.designator }
    )
  }
}

private struct DirectionRecord {
  /// Centre-line point roles whose declared distances apply to the whole direction, in
  /// order of preference.
  private static let declaredDistanceRoles: [RunwayPointRole] = [.threshold, .displacedThreshold]

  let id: String
  let runway: Reference?
  let designator: String
  let trueBearing: Measurement<UnitAngle>?
  let magneticBearing: Measurement<UnitAngle>?
  let touchdownZoneElevation: Measurement<UnitLength>?

  /**
   The declared distances for the full length of the direction.

   Distances on the threshold points come first. Some data sets instead attach them to
   points with no role and no position, alongside the distances for takeoffs from
   intersections. Those never exceed the full-length distances, so the longest of each
   type is taken.
   */
  private static func declaredDistances(
    _ points: [PointRecord]
  ) -> [DeclaredDistanceType: Measurement<UnitLength>] {
    let thresholdDistances =
      declaredDistanceRoles
      .flatMap { role in points.filter { $0.role == role } }
      .reduce(into: [DeclaredDistanceType: Measurement<UnitLength>]()) { merged, point in
        merged.merge(point.declaredDistances) { existing, _ in existing }
      }
    let otherDistances =
      points
      .filter { point in !declaredDistanceRoles.contains { $0 == point.role } }
      .reduce(into: [DeclaredDistanceType: Measurement<UnitLength>]()) { merged, point in
        merged.merge(point.declaredDistances) { Swift.max($0, $1) }
      }
    return thresholdDistances.merging(otherDistances) { threshold, _ in threshold }
  }

  func direction(
    points: [PointRecord],
    glidepath: Glidepath?,
    visualGlideSlope: VisualGlideSlope?
  ) -> RunwayDirection {
    func point(_ role: RunwayPointRole) -> Location? {
      points.first { $0.role == role }?.point
    }
    let distances = Self.declaredDistances(points)

    return RunwayDirection(
      id: id,
      designator: designator,
      trueBearing: trueBearing,
      magneticBearing: magneticBearing,
      threshold: point(.threshold),
      displacedThreshold: point(.displacedThreshold),
      end: point(.end),
      touchdownZoneElevation: touchdownZoneElevation,
      declaredDistances: DeclaredDistances(
        TORA: distances[.TORA],
        TODA: distances[.TODA],
        ASDA: distances[.ASDA],
        LDA: distances[.LDA],
        thresholdDisplacement: distances[.thresholdDisplacement]
      ),
      glidepath: glidepath,
      visualGlideSlope: visualGlideSlope
    )
  }
}

private struct PointRecord {
  let id: String
  let direction: Reference?
  let role: RunwayPointRole?
  let point: Location?
  let declaredDistances: [DeclaredDistanceType: Measurement<UnitLength>]
}
