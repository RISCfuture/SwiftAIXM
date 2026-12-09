import Foundation

/// An `Airspace` feature, before its borders and contributing airspaces are resolved.
struct AirspaceRecord {
  let id: String
  let type: AirspaceType?
  let airspaceClass: AirspaceClass?
  let designator: String?
  let name: String?
  let components: [AirspaceComponent]
  let activations: [AirspaceActivation]
}

/// One volume of an airspace's geometry.
struct AirspaceComponent {
  let upperLimit: VerticalLimit?
  let lowerLimit: VerticalLimit?
  let shape: Shape

  /// Where a volume's lateral extent comes from.
  enum Shape {

    /// Rings drawn by the volume itself.
    case rings([[BoundaryPiece]])

    /// Another airspace's lateral extent, and its vertical limits too when `fullGeometry` is
    /// set.
    case contributor(Reference, fullGeometry: Bool)
  }
}

/// The resolved lateral extent and vertical limits of an airspace.
private struct AirspaceGeometry {
  let rings: [[Location]]
  let upperLimit: VerticalLimit?
  let lowerLimit: VerticalLimit?
}

/// GML segment and curve element names.
private enum GML {
  static let positionSegments: Set<String> = ["GeodesicString", "LineStringSegment", "LineString"]
  static let arc = "ArcByCenterPoint"
  static let circle = "CircleByCenterPoint"
}

/// Placeholder text some data sets put in notes that have nothing to say.
private let placeholderNote = "OTHER"

extension AIXM51Builder {
  private static let feature = "Airspace"
  private static let supportedOperations: Set<String> = ["BASE", "UNION"]
  private static let fullGeometry = "FULL_GEOMETRY"

  /// The positions of a GML point, given as a `pos` or a `pointProperty`.
  private static func center(of segment: XMLNode) -> Location? {
    if let position = segment.child("pos") {
      return ValueParsing.positions(position.value, srsName: position.attributes["srsName"])?.first
    }
    return point(segment.descendant("pointProperty", "Point"))
  }

  /// The positions of a segment drawn as positions joined by lines.
  private static func positions(of segment: XMLNode) -> [Location]? {
    if let list = segment.child("posList") {
      return ValueParsing.positions(
        list.value,
        srsName: list.attributes["srsName"] ?? segment.attributes["srsName"]
      )
    }
    let points = segment.children.compactMap { child -> Location? in
      switch child.name {
        case "pos":
          ValueParsing.positions(child.value, srsName: child.attributes["srsName"])?.first
        case "pointProperty": point(child.child("Point"))
        default: nil
      }
    }
    return points.isEmpty ? nil : points
  }

  private static func radius(of segment: XMLNode) -> Measurement<UnitLength>? {
    ValueParsing.length(segment.value("radius"), unit: segment.child("radius")?.attributes["uom"])
  }

  /// The union of an airspace's volumes, which must share their vertical limits.
  private static func combined(
    _ parts: [AirspaceGeometry],
    id: String
  ) throws(AIXMRecordError) -> AirspaceGeometry {
    guard let first = parts.first else {
      throw .missingValue(feature: feature, id: id, field: "geometryComponent")
    }
    if let differing = parts.first(where: {
      $0.upperLimit != first.upperLimit || $0.lowerLimit != first.lowerLimit
    }) {
      throw .invalidValue(
        feature: feature,
        id: id,
        field: "geometryComponent",
        value: "\(first.lowerLimit.limitDescription)–\(first.upperLimit.limitDescription), "
          + "\(differing.lowerLimit.limitDescription)–\(differing.upperLimit.limitDescription)"
      )
    }
    return AirspaceGeometry(
      rings: parts.flatMap(\.rings),
      upperLimit: first.upperLimit,
      lowerLimit: first.lowerLimit
    )
  }

  // MARK: Consuming

  func consumeAirspace(id: String, slice: XMLNode) {
    let classes = Set(
      slice.children("class").compactMap { layer in
        code(
          layer.child("AirspaceLayerClass"),
          "classification",
          feature: Self.feature,
          id: id,
          parse: AirspaceClass.init(code:)
        )
      }
    )
    let type = code(slice, "type", feature: Self.feature, id: id, parse: AirspaceType.init(code:))
    if slice.value("type") == nil {
      report(AIXMRecordError.missingValue(feature: Self.feature, id: id, field: "type"))
    }

    do {
      airspaceRecords.append(
        AirspaceRecord(
          id: id,
          type: type,
          airspaceClass: classes.count == 1 ? classes.first : nil,
          designator: slice.value("designator"),
          name: slice.value("name"),
          components: try components(of: slice, id: id),
          activations: slice.children("activation")
            .compactMap { $0.child("AirspaceActivation") }
            .map { activation($0, id: id) }
        )
      )
    } catch {
      report(error)
    }
  }

  func consumeBorder(id: String, slice: XMLNode) {
    let segments = slice.descendant("border", "Curve", "segments")?.children ?? []
    let positions = segments.flatMap { Self.positions(of: $0) ?? [] }
    guard !positions.isEmpty else {
      report(AIXMRecordError.missingValue(feature: "GeoBorder", id: id, field: "border"))
      return
    }
    bordersByID[id] = positions
  }

  private func components(
    of slice: XMLNode,
    id: String
  ) throws(AIXMRecordError) -> [AirspaceComponent] {
    let components = slice.children("geometryComponent")
      .compactMap { $0.child("AirspaceGeometryComponent") }
      .sorted {
        Int($0.value("operationSequence") ?? "") ?? 0 < Int($1.value("operationSequence") ?? "")
          ?? 0
      }
    var result = [AirspaceComponent]()
    for component in components {
      if let operation = component.value("operation"),
        !Self.supportedOperations.contains(operation)
      {
        throw .invalidValue(feature: Self.feature, id: id, field: "operation", value: operation)
      }
      guard let volume = component.descendant("theAirspaceVolume", "AirspaceVolume") else {
        throw .missingValue(feature: Self.feature, id: id, field: "theAirspaceVolume")
      }
      result.append(try self.component(volume, id: id))
    }
    return result
  }

  private func component(
    _ volume: XMLNode,
    id: String
  ) throws(AIXMRecordError) -> AirspaceComponent {
    let shape: AirspaceComponent.Shape
    if let projection = volume.child("horizontalProjection"),
      projection.descendant("Surface", "patches")?.children.isEmpty == false
    {
      shape = .rings(try rings(of: projection, id: id))
    } else if let dependency = volume.descendant("contributorAirspace", "AirspaceVolumeDependency"),
      let airspace = reference(dependency.child("theAirspace"))
    {
      shape = .contributor(
        airspace,
        fullGeometry: dependency.value("dependency") == Self.fullGeometry
      )
    } else {
      throw .missingValue(feature: Self.feature, id: id, field: "horizontalProjection")
    }
    return AirspaceComponent(
      upperLimit: limit(volume, "upperLimit", id: id),
      lowerLimit: limit(volume, "lowerLimit", id: id),
      shape: shape
    )
  }

  private func limit(_ volume: XMLNode, _ field: String, id: String) -> VerticalLimit? {
    guard let node = volume.child(field), let text = node.value else { return nil }
    switch text {
      case "UNL": return .unlimited
      case "GND": return .surface
      default: break
    }
    let referenceField = "\(field)Reference"
    let reference = volume.value(referenceField)
    let datum = code(
      volume,
      referenceField,
      feature: Self.feature,
      id: id,
      parse: VerticalDatum.init(code:)
    )
    guard reference == nil || datum != nil else { return nil }
    guard let unit = node.attributes["uom"], let value = Double(text),
      let limit = VerticalLimit(value: value, unit: unit, datum: datum)
    else {
      let written = [reference, text, node.attributes["uom"]].compactMap(\.self)
      report(
        AIXMRecordError.invalidValue(
          feature: Self.feature,
          id: id,
          field: field,
          value: written.joined(separator: " ")
        )
      )
      return nil
    }
    return limit
  }

  private func activation(_ node: XMLNode, id: String) -> AirspaceActivation {
    let timesheets = node.children("timeInterval")
      .compactMap { $0.child("Timesheet") }
      .compactMap { timesheet($0, fields: .AIXM51, feature: Self.feature, id: id) }
    let notes = node.children("annotation")
      .compactMap { $0.child("Note") }
      .flatMap { $0.children("translatedNote") }
      .compactMap { $0.value("LinguisticNote", "note") }
      .filter { $0 != placeholderNote }
    return AirspaceActivation(
      activity: code(
        node,
        "activity",
        feature: Self.feature,
        id: id,
        parse: AirspaceActivity.init(code:)
      ),
      status: code(
        node,
        "status",
        feature: Self.feature,
        id: id,
        parse: AirspaceActivationStatus.init(code:)
      ),
      hours: timesheets.isEmpty ? nil : .timetable(timesheets),
      remarks: notes.isEmpty ? nil : notes.joined(separator: "\n")
    )
  }

  // MARK: Geometry

  private func rings(
    of projection: XMLNode,
    id: String
  ) throws(AIXMRecordError) -> [[BoundaryPiece]] {
    let patches = projection.child("Surface")?.child("patches")?.children ?? []
    guard !patches.isEmpty else {
      throw .missingValue(feature: Self.feature, id: id, field: "horizontalProjection")
    }
    var rings = [[BoundaryPiece]]()
    for patch in patches {
      if patch.child("interior") != nil {
        throw .invalidValue(feature: Self.feature, id: id, field: "interior", value: patch.name)
      }
      guard let exterior = patch.child("exterior")?.children.first else {
        throw .missingValue(feature: Self.feature, id: id, field: "exterior")
      }
      rings.append(try pieces(of: exterior, id: id))
    }
    return rings
  }

  /// The pieces of a `Ring` or `LinearRing`.
  private func pieces(of ring: XMLNode, id: String) throws(AIXMRecordError) -> [BoundaryPiece] {
    if ring.name == "LinearRing" {
      guard let positions = Self.positions(of: ring) else {
        throw .missingValue(feature: Self.feature, id: id, field: "posList")
      }
      return [.positions(positions)]
    }
    var pieces = [BoundaryPiece]()
    for member in ring.children("curveMember") {
      if let border = member.attributes["href"] {
        pieces.append(.border(key: border))
        continue
      }
      guard let curve = member.children.first else {
        throw .missingValue(feature: Self.feature, id: id, field: "curveMember")
      }
      let segments = curve.child("segments")?.children ?? [curve]
      for segment in segments {
        pieces.append(try piece(segment, id: id))
      }
    }
    return pieces
  }

  private func piece(_ segment: XMLNode, id: String) throws(AIXMRecordError) -> BoundaryPiece {
    switch segment.name {
      case let name where GML.positionSegments.contains(name):
        guard let positions = Self.positions(of: segment) else {
          throw .missingValue(feature: Self.feature, id: id, field: "pos")
        }
        return .positions(positions)

      case GML.arc:
        guard let center = Self.center(of: segment),
          let radius = Self.radius(of: segment),
          let start = Double(segment.value("startAngle") ?? ""),
          let end = Double(segment.value("endAngle") ?? "")
        else {
          throw .invalidValue(
            feature: Self.feature,
            id: id,
            field: segment.name,
            value: segment.text
          )
        }
        return .arc(center: center, radius: radius, startBearing: start, sweep: end - start)

      case GML.circle:
        guard let center = Self.center(of: segment), let radius = Self.radius(of: segment)
        else {
          throw .invalidValue(
            feature: Self.feature,
            id: id,
            field: segment.name,
            value: segment.text
          )
        }
        return .circle(center: center, radius: radius)

      default:
        throw .invalidValue(feature: Self.feature, id: id, field: "segments", value: segment.name)
    }
  }

  // MARK: Linking

  func airspaces() -> [Airspace] {
    let recordsByID = Dictionary(
      airspaceRecords.map { ($0.id, $0) },
      uniquingKeysWith: { first, _ in first }
    )
    let resolver = RingResolver { [bordersByID] href in
      self.identifier(of: Reference(href: href)).flatMap { bordersByID[$0] }
    }
    return airspaceRecords.compactMap { record in
      do {
        let geometry = try geometry(of: record, in: recordsByID, resolver: resolver, visited: [])
        return Airspace(
          id: record.id,
          type: record.type,
          airspaceClass: record.airspaceClass,
          designator: record.designator,
          name: record.name,
          upperLimit: geometry.upperLimit,
          lowerLimit: geometry.lowerLimit,
          boundary: geometry.rings,
          activations: record.activations
        )
      } catch {
        report(error)
        return nil
      }
    }
  }

  private func geometry(
    of record: AirspaceRecord,
    in recordsByID: [String: AirspaceRecord],
    resolver: RingResolver,
    visited: Set<String>
  ) throws(AIXMRecordError) -> AirspaceGeometry {
    var parts = [AirspaceGeometry]()
    for component in record.components {
      switch component.shape {
        case .rings(let rings):
          parts.append(
            AirspaceGeometry(
              rings: try rings.map { pieces throws(AIXMRecordError) in
                try ring(pieces, resolver: resolver, id: record.id)
              },
              upperLimit: component.upperLimit,
              lowerLimit: component.lowerLimit
            )
          )

        case let .contributor(reference, fullGeometry):
          guard let contributorID = identifier(of: reference),
            let contributor = recordsByID[contributorID], !visited.contains(contributorID)
          else {
            throw .unresolvedReference(
              feature: Self.feature,
              id: record.id,
              reference: reference.href
            )
          }
          let geometry = try geometry(
            of: contributor,
            in: recordsByID,
            resolver: resolver,
            visited: visited.union([record.id])
          )
          parts.append(
            fullGeometry
              ? geometry
              : AirspaceGeometry(
                rings: geometry.rings,
                upperLimit: component.upperLimit,
                lowerLimit: component.lowerLimit
              )
          )
      }
    }
    return try Self.combined(parts, id: record.id)
  }

  private func ring(
    _ pieces: [BoundaryPiece],
    resolver: RingResolver,
    id: String
  ) throws(AIXMRecordError) -> [Location] {
    do {
      return try resolver.ring(pieces)
    } catch .missingBorder(let href) {
      throw .unresolvedReference(feature: Self.feature, id: id, reference: href)
    } catch {
      throw .invalidValue(
        feature: Self.feature,
        id: id,
        field: "horizontalProjection",
        value: pieces.map(\.description).joined(separator: ", ")
      )
    }
  }
}

extension BoundaryPiece: CustomStringConvertible {
  var description: String {
    switch self {
      case .positions(let positions) where positions.count == 1: "1 position"
      case .positions(let positions): "\(positions.count) positions"
      case .arc: GML.arc
      case .arcToNext: "arc"
      case .circle: GML.circle
      case .border(let key): "border \(key)"
    }
  }
}

extension VerticalLimit? {
  /// The limit as written in an error report.
  fileprivate var limitDescription: String {
    switch self {
      case .none: "none"
      case .surface: "SFC"
      case .unlimited: "UNL"
      case .flightLevel(let level): "FL\(level)"
      case .aboveGroundLevel(let height): "\(height.value) \(height.unit.symbol) AGL"
      case .aboveMeanSeaLevel(let altitude): "\(altitude.value) \(altitude.unit.symbol) MSL"
      case .aboveEllipsoid(let height): "\(height.value) \(height.unit.symbol) W84"
    }
  }
}
