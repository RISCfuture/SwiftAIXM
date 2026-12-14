import Foundation

/**
 Builds model records from an open flightmaps OFMX snapshot.

 OFMX is a dialect of AIXM 4.5. Features identify each other by natural keys nested in
 their `…Uid` elements: an aerodrome by its code, a runway by its aerodrome and
 designator, and a runway direction by its runway and designator.

 OFMX places a runway direction's coordinates at its displaced threshold when the
 threshold is displaced (a `DPLM` declared distance) and at the threshold otherwise, so
 the point lands in ``RunwayDirection/displacedThreshold`` or
 ``RunwayDirection/threshold`` accordingly.
 */
final class OFMXBuilder: FeatureBuilder {

  /// Declared-distance day periods, in order of preference: all day, then daytime.
  private static let dayPeriods = ["A", "D"]

  /// Every declared-distance day period OFMX defines.
  private static let knownDayPeriods: Set<String> = ["A", "D", "N", "OTHER"]

  /// AIXM 4.5 yes/no codes.
  private static let yesNoCodes = ["Y": true, "N": false]

  let featureNames: Set<String> = [
    "Ahp", "Rwy", "Rdn", "Rdd", "Obs", "Vor", "Dme", "Tcn", "Ndb", "Dpn", "Ase", "Abd", "Adg",
    "Gbr", "Uni", "Ser", "Fqy"
  ]

  let report: (any Error) -> Void

  private var airportNodes = [XMLNode]()
  private var runwayNodes = [XMLNode]()
  private var directionNodes = [XMLNode]()
  private var distancesByDirection = [
    String: [DeclaredDistanceType: (period: String, value: Measurement<UnitLength>)]
  ]()
  private var obstacles = [Obstacle]()
  var navaidRecords = [OFMXNavaidRecord]()
  var designatedPointRecords = [(airportKey: String?, point: DesignatedPoint)]()
  var airspaceNodes = [XMLNode]()
  var boundaryNodes = [String: XMLNode]()
  var sameExtents = [String: String]()
  var bordersByName = [String: [Location]]()
  var unitAirports = [String: String]()
  var serviceRecords = [OFMXServiceRecord]()
  var channelsByService = [String: [RadioChannel]]()

  init(report: @escaping (any Error) -> Void) {
    self.report = report
  }

  static func airportKey(_ uid: XMLNode?) -> String? {
    uid?.value("codeId")
  }

  private static func runwayKey(_ uid: XMLNode?) -> String? {
    guard let uid, let airport = airportKey(uid.child("AhpUid")),
      let designator = uid.value("txtDesig")
    else { return nil }
    return "\(airport)|\(designator)"
  }

  private static func directionKey(_ uid: XMLNode?) -> String? {
    guard let uid, let runway = runwayKey(uid.child("RwyUid")),
      let designator = uid.value("txtDesig")
    else { return nil }
    return "\(runway)|\(designator)"
  }

  static func length(_ node: XMLNode, value: String, unit: String) -> Measurement<
    UnitLength
  >? {
    ValueParsing.length(node.value(value), unit: node.value(unit))
  }

  /// Why a declared distance can't be read: its value when that isn't a number, and its
  /// unit otherwise.
  private static func unreadableDistance(_ node: XMLNode, id: String) -> AIXMRecordError {
    let field = node.value("valDist").flatMap(Double.init) == nil ? "valDist" : "uomDist"
    guard let text = node.value(field) else {
      return .missingValue(feature: "Rdd", id: id, field: field)
    }
    return .invalidValue(feature: "Rdd", id: id, field: field, value: text)
  }

  static func location(_ node: XMLNode) -> Location? {
    guard let latitude = ValueParsing.hemisphereCoordinate(node.value("geoLat")),
      let longitude = ValueParsing.hemisphereCoordinate(node.value("geoLong"))
    else { return nil }
    return Location(latitudeDeg: latitude, longitudeDeg: longitude)
  }

  func consume(_ feature: XMLNode) {
    switch feature.name {
      case "Ahp": airportNodes.append(feature)
      case "Rwy": runwayNodes.append(feature)
      case "Rdn": directionNodes.append(feature)
      case "Rdd": consumeDeclaredDistance(feature)
      case "Obs": consumeObstacle(feature)
      case "Vor", "Dme", "Tcn", "Ndb": consumeNavaid(feature)
      case "Dpn": consumeDesignatedPoint(feature)
      case "Ase": airspaceNodes.append(feature)
      case "Abd": consumeBoundary(feature)
      case "Adg": consumeAirspaceGroup(feature)
      case "Gbr": consumeBorder(feature)
      case "Uni": consumeUnit(feature)
      case "Ser": consumeService(feature)
      case "Fqy": consumeFrequency(feature)
      default: break
    }
  }

  func finish() -> ParsedFeatures {
    let airportKeys = Set(airportNodes.compactMap { Self.airportKey($0.child("AhpUid")) })
    let runwayKeys = Set(runwayNodes.compactMap { Self.runwayKey($0.child("RwyUid")) })

    let directions = directionNodes.compactMap(direction).filter {
      resolves($0.runwayKey, in: runwayKeys, from: "Rdn", id: $0.direction.id)
    }
    let directionsByRunway = Dictionary(grouping: directions) { $0.runwayKey }
    let directionsOfRunway = { (key: String) in directionsByRunway[key]?.map(\.direction) ?? [] }
    let runways =
      runwayNodes
      .compactMap { runway($0, directions: directionsOfRunway) }
      .filter { resolves($0.airportKey, in: airportKeys, from: "Rwy", id: $0.runway.id) }
    let runwaysByAirport = Dictionary(grouping: runways) { $0.airportKey }

    let servicesByAirport = radioServicesByAirport()
    let airports = airportNodes.compactMap { node in
      airport(
        node,
        runways: { runwaysByAirport[$0]?.map(\.runway) ?? [] },
        radioServices: { servicesByAirport[$0] ?? [] }
      )
    }
    return ParsedFeatures(
      airports: airports,
      obstacles: obstacles,
      navaids: navaids(),
      designatedPoints: designatedPoints(airports: airports),
      airspaces: airspaces()
    )
  }

  /// Whether `key` names one of `keys`, reporting the record that refers to it when it doesn't.
  private func resolves(_ key: String, in keys: Set<String>, from feature: String, id: String)
    -> Bool
  {
    guard !keys.contains(key) else { return true }
    report(AIXMRecordError.unresolvedReference(feature: feature, id: id, reference: key))
    return false
  }

  // MARK: - Features

  private func airport(
    _ node: XMLNode,
    runways: (String) -> [Runway],
    radioServices: (String) -> [RadioService]
  ) -> Airport? {
    guard let key = Self.airportKey(node.child("AhpUid")) else {
      report(
        AIXMRecordError.missingValue(
          feature: "Ahp",
          id: node.child("AhpUid")?.attributes["mid"] ?? "",
          field: "codeId"
        )
      )
      return nil
    }
    return Airport(
      id: node.child("AhpUid")?.attributes["mid"] ?? key,
      designator: key,
      ICAOIdentifier: node.value("codeIcao"),
      IATAIdentifier: node.value("codeIata"),
      name: node.value("txtName") ?? key,
      city: node.value("txtNameCitySer"),
      type: code(node, "codeType", feature: "Ahp", id: key, parse: AirportType.init(code:)),
      referencePoint: Self.location(node)?
        .with(elevation: Self.length(node, value: "valElev", unit: "uomDistVer")),
      magneticVariation: ValueParsing.degrees(node.value("valMagVar")),
      runways: runways(key).sorted { $0.designator < $1.designator },
      country: NationalityLetters.region(of: node.value("codeIcao")),
      radioServices: radioServices(key)
    )
  }

  private func runway(
    _ node: XMLNode,
    directions: (String) -> [RunwayDirection]
  ) -> (airportKey: String, runway: Runway)? {
    guard let uid = node.child("RwyUid"), let key = Self.runwayKey(uid),
      let airportKey = Self.airportKey(uid.child("AhpUid")), let designator = uid.value("txtDesig")
    else {
      report(
        AIXMRecordError.missingValue(
          feature: "Rwy",
          id: node.child("RwyUid")?.attributes["mid"] ?? "",
          field: "RwyUid"
        )
      )
      return nil
    }
    let runway = Runway(
      id: uid.attributes["mid"] ?? key,
      designator: designator,
      isFixedWing: true,
      length: Self.length(node, value: "valLen", unit: "uomDimRwy"),
      width: Self.length(node, value: "valWid", unit: "uomDimRwy"),
      composition: code(
        node,
        "codeComposition",
        feature: "Rwy",
        id: key,
        parse: SurfaceComposition.init(code:)
      ),
      directions: directions(key).sorted { $0.designator < $1.designator }
    )
    return (airportKey, runway)
  }

  private func direction(_ node: XMLNode) -> (runwayKey: String, direction: RunwayDirection)? {
    guard let uid = node.child("RdnUid"), let key = Self.directionKey(uid),
      let runwayKey = Self.runwayKey(uid.child("RwyUid")), let designator = uid.value("txtDesig")
    else {
      report(
        AIXMRecordError.missingValue(
          feature: "Rdn",
          id: node.child("RdnUid")?.attributes["mid"] ?? "",
          field: "RdnUid"
        )
      )
      return nil
    }

    let distances = (distancesByDirection[key] ?? [:]).mapValues(\.value)
    let point = Self.location(node)
    let isDisplaced = (distances[.thresholdDisplacement]?.value ?? 0) > 0
    let visualGlideSlope = ValueParsing.degrees(node.value("valSlopeAngleGpVasis")).map {
      VisualGlideSlope(
        angle: $0,
        minimumEyeHeightOverThreshold: Self.length(node, value: "valMeht", unit: "uomMeht")
      )
    }

    let direction = RunwayDirection(
      id: uid.attributes["mid"] ?? key,
      designator: designator,
      trueBearing: ValueParsing.degrees(node.value("valTrueBrg")),
      magneticBearing: ValueParsing.degrees(node.value("valMagBrg")),
      threshold: isDisplaced ? nil : point,
      displacedThreshold: isDisplaced ? point : nil,
      end: nil,
      touchdownZoneElevation: Self.length(node, value: "valElevTdz", unit: "uomElevTdz"),
      declaredDistances: DeclaredDistances(
        TORA: distances[.TORA],
        TODA: distances[.TODA],
        ASDA: distances[.ASDA],
        LDA: distances[.LDA],
        thresholdDisplacement: distances[.thresholdDisplacement]
      ),
      glidepath: nil,
      visualGlideSlope: visualGlideSlope
    )
    return (runwayKey, direction)
  }

  private func consumeDeclaredDistance(_ node: XMLNode) {
    guard let uid = node.child("RddUid"), let key = Self.directionKey(uid.child("RdnUid")),
      let type = code(
        uid,
        "codeType",
        feature: "Rdd",
        id: key,
        parse: DeclaredDistanceType.init(code:)
      ),
      let period = code(
        uid,
        "codeDayPeriod",
        feature: "Rdd",
        id: key,
        parse: { Self.knownDayPeriods.contains($0) ? $0 : nil }
      ),
      let rank = Self.dayPeriods.firstIndex(of: period)
    else { return }
    guard let value = Self.length(node, value: "valDist", unit: "uomDist") else {
      report(Self.unreadableDistance(node, id: key))
      return
    }

    if let existing = distancesByDirection[key]?[type],
      let existingRank = Self.dayPeriods.firstIndex(of: existing.period),
      existingRank <= rank
    {
      return
    }
    distancesByDirection[key, default: [:]][type] = (period, value)
  }

  private func consumeObstacle(_ node: XMLNode) {
    guard let uid = node.child("ObsUid"), let location = Self.location(uid) else {
      report(
        AIXMRecordError.missingValue(
          feature: "Obs",
          id: node.child("ObsUid")?.attributes["mid"] ?? "",
          field: "ObsUid"
        )
      )
      return
    }
    obstacles.append(
      Obstacle(
        id: uid.attributes["mid"] ?? "\(location.latitudeDeg),\(location.longitudeDeg)",
        name: node.value("txtName"),
        type: code(
          node,
          "codeType",
          feature: "Obs",
          id: uid.attributes["mid"] ?? "",
          parse: ObstacleType.init(code:)
        ),
        isLighted: code(
          node,
          "codeLgt",
          feature: "Obs",
          id: uid.attributes["mid"] ?? "",
          parse: { Self.yesNoCodes[$0] }
        ),
        parts: [
          ObstaclePart(
            geometry: .point(location),
            topElevation: Self.length(node, value: "valElev", unit: "uomDistVer"),
            height: Self.length(node, value: "valHgt", unit: "uomDistVer")
          )
        ]
      )
    )
  }
}
