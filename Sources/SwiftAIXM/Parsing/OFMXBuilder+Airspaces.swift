import Foundation

extension OFMXBuilder {
  private static let feature = "Ase"
  private static let clockwiseArc = "CWA"

  /// `Avx` vertex types that are joined to the next vertex by a line.
  private static let lineVertices: Set<String> = ["GRC", "RHL"]

  /// `Avx` vertex types that are joined to the next vertex by an arc.
  private static let arcVertices: Set<String> = ["CWA", "CCA"]

  private static let borderVertex = "FNT"
  private static let circleVertex = "CIR"

  private static func airspaceKey(_ uid: XMLNode?) -> String? {
    guard let uid, let identifier = uid.value("codeId") else { return nil }
    return "\(uid.value("codeType") ?? "")|\(identifier)"
  }

  private static func arcCenter(_ vertex: XMLNode) -> Location? {
    guard let latitude = ValueParsing.hemisphereCoordinate(vertex.value("geoLatArc")),
      let longitude = ValueParsing.hemisphereCoordinate(vertex.value("geoLongArc"))
    else { return nil }
    return Location(latitudeDeg: latitude, longitudeDeg: longitude)
  }

  // MARK: Consuming

  func consumeBoundary(_ node: XMLNode) {
    guard let key = Self.airspaceKey(node.descendant("AbdUid", "AseUid")) else {
      report(
        AIXMRecordError.missingValue(
          feature: "Abd",
          id: node.child("AbdUid")?.attributes["mid"] ?? "",
          field: "AseUid"
        )
      )
      return
    }
    boundaryNodes[key] = node
  }

  func consumeAirspaceGroup(_ node: XMLNode) {
    let id = node.child("AdgUid")?.attributes["mid"] ?? ""
    guard let key = Self.airspaceKey(node.descendant("AdgUid", "AseUid")) else {
      report(AIXMRecordError.missingValue(feature: "Adg", id: id, field: "AseUid"))
      return
    }
    guard let sameExtent = Self.airspaceKey(node.child("AseUidSameExtent")) else {
      report(AIXMRecordError.missingValue(feature: "Adg", id: id, field: "AseUidSameExtent"))
      return
    }
    sameExtents[key] = sameExtent
  }

  func consumeBorder(_ node: XMLNode) {
    let id = node.child("GbrUid")?.attributes["mid"] ?? ""
    guard let name = node.value("GbrUid", "txtName") else {
      report(AIXMRecordError.missingValue(feature: "Gbr", id: id, field: "txtName"))
      return
    }
    let vertices = node.children("Gbv").compactMap { Self.location($0) }
    guard !vertices.isEmpty else {
      report(AIXMRecordError.missingValue(feature: "Gbr", id: id, field: "Gbv"))
      return
    }
    bordersByName[name] = vertices
  }

  // MARK: Linking

  func airspaces() -> [Airspace] {
    let resolver = RingResolver { [bordersByName] name in bordersByName[name] }
    return airspaceNodes.compactMap { airspace($0, resolver: resolver) }
  }

  private func airspace(_ node: XMLNode, resolver: RingResolver) -> Airspace? {
    guard let uid = node.child("AseUid"), let key = Self.airspaceKey(uid) else {
      report(
        AIXMRecordError.missingValue(
          feature: Self.feature,
          id: node.child("AseUid")?.attributes["mid"] ?? "",
          field: "AseUid"
        )
      )
      return nil
    }
    let id = uid.attributes["mid"] ?? key
    if uid.value("codeType") == nil {
      report(AIXMRecordError.missingValue(feature: Self.feature, id: id, field: "codeType"))
    }

    do {
      let ring = try ring(of: sameExtents[key] ?? key, resolver: resolver, id: id)
      return Airspace(
        id: id,
        type: code(uid, "codeType", feature: Self.feature, id: id, parse: AirspaceType.init(code:)),
        airspaceClass: code(
          node,
          "codeClass",
          feature: Self.feature,
          id: id,
          parse: AirspaceClass.init(code:)
        ),
        designator: uid.value("codeId"),
        name: node.value("txtName"),
        upperLimit: limit(node, "Upper", id: id),
        lowerLimit: limit(node, "Lower", id: id),
        boundary: [ring],
        activations: activation(node.child("Att"), id: id).map { [$0] } ?? []
      )
    } catch {
      report(error)
      return nil
    }
  }

  private func ring(
    of key: String,
    resolver: RingResolver,
    id: String
  ) throws(AIXMRecordError) -> [Location] {
    guard let boundary = boundaryNodes[key] else {
      throw .missingValue(feature: Self.feature, id: id, field: "Abd")
    }
    let pieces = try pieces(of: boundary, id: id)
    do {
      return try resolver.ring(pieces)
    } catch .missingBorder(let name) {
      throw .invalidValue(feature: "Abd", id: id, field: "GbrUid", value: name)
    } catch {
      throw .invalidValue(
        feature: "Abd",
        id: id,
        field: "Avx",
        value: pieces.map(\.description).joined(separator: ", ")
      )
    }
  }

  private func pieces(of boundary: XMLNode, id: String) throws(AIXMRecordError) -> [BoundaryPiece] {
    var pieces = [BoundaryPiece]()
    for vertex in boundary.children("Avx") {
      guard let type = vertex.value("codeType") else {
        throw .missingValue(feature: "Abd", id: id, field: "codeType")
      }
      if type == Self.circleVertex {
        guard let center = Self.arcCenter(vertex),
          let radius = Self.length(vertex, value: "valRadiusArc", unit: "uomRadiusArc")
        else { throw .missingValue(feature: "Abd", id: id, field: "valRadiusArc") }
        pieces.append(.circle(center: center, radius: radius))
        continue
      }

      guard let position = Self.location(vertex) else {
        throw .missingValue(feature: "Abd", id: id, field: "geoLat")
      }
      pieces.append(.positions([position]))
      switch type {
        case let type where Self.lineVertices.contains(type):
          break
        case let type where Self.arcVertices.contains(type):
          guard let center = Self.arcCenter(vertex) else {
            throw .missingValue(feature: "Abd", id: id, field: "geoLatArc")
          }
          pieces.append(.arcToNext(center: center, clockwise: type == Self.clockwiseArc))
        case Self.borderVertex:
          guard let border = vertex.value("GbrUid", "txtName") else {
            throw .missingValue(feature: "Abd", id: id, field: "GbrUid")
          }
          pieces.append(.border(key: border))
        default:
          throw .invalidValue(feature: "Abd", id: id, field: "codeType", value: type)
      }
    }
    return pieces
  }

  private func limit(_ node: XMLNode, _ side: String, id: String) -> VerticalLimit? {
    let field = "valDistVer\(side)"
    guard let text = node.value(field) else { return nil }
    let datumCode = node.value("codeDistVer\(side)")
    let unit = node.value("uomDistVer\(side)")
    let datum = datumCode.flatMap { VerticalDatum(code: $0) }
    guard datumCode == nil || datum != nil, let unit, let value = Double(text),
      let limit = VerticalLimit(value: value, unit: unit, datum: datum)
    else {
      report(
        AIXMRecordError.invalidValue(
          feature: Self.feature,
          id: id,
          field: field,
          value: [datumCode, text, unit].compactMap(\.self).joined(separator: " ")
        )
      )
      return nil
    }
    return limit
  }

  private func activation(_ node: XMLNode?, id: String) -> AirspaceActivation? {
    guard let node else { return nil }
    let remarks = node.value("txtRmkWorkHr")
    let hours: OperatingHours?
    switch node.value("codeWorkHr") {
      case nil:
        hours = nil
      case OperatingHours.OFMXTimetableCode:
        let timesheets = node.children("Timsh")
          .compactMap { timesheet($0, fields: .OFMX, feature: Self.feature, id: id) }
        hours = timesheets.isEmpty ? nil : .timetable(timesheets)
      case let code?:
        hours = OperatingHours.OFMXCodes[code]
        if hours == nil {
          report(
            AIXMRecordError.invalidValue(
              feature: Self.feature,
              id: id,
              field: "codeWorkHr",
              value: code
            )
          )
        }
    }
    guard hours != nil || remarks != nil else { return nil }
    return AirspaceActivation(activity: nil, status: nil, hours: hours, remarks: remarks)
  }
}
