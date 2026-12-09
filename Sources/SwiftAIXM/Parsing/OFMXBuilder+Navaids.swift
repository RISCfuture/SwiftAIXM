import Foundation

/// An OFMX `Vor`, `Dme`, `Tcn`, or `Ndb`, before DMEs and TACANs are joined to the VORs they
/// are collocated with.
struct OFMXNavaidRecord {

  /// The key of the VOR this navaid is, or is collocated with.
  let VORKey: String?
  let navaid: Navaid
}

/// An OFMX `Ser`, before its channels and aerodrome are resolved.
struct OFMXServiceRecord {
  let key: String
  let unitKey: String
  let id: String
  let type: RadioServiceType?
}

extension OFMXBuilder {
  private static let VORCodes: Set<String> = ["VOR", "DVOR"]

  private static func VORKey(_ uid: XMLNode?) -> String? {
    guard let uid, let identifier = uid.value("codeId"), let latitude = uid.value("geoLat"),
      let longitude = uid.value("geoLong")
    else { return nil }
    return "\(identifier)|\(latitude)|\(longitude)"
  }

  private static func unitKey(_ uid: XMLNode?) -> String? {
    guard let uid, let name = uid.value("txtName") else { return nil }
    return "\(name)|\(uid.value("codeType") ?? "")"
  }

  private static func serviceKey(_ uid: XMLNode?) -> String? {
    guard let uid, let unit = unitKey(uid.child("UniUid")) else { return nil }
    return "\(unit)|\(uid.value("codeType") ?? "")|\(uid.value("noSeq") ?? "")"
  }

  // MARK: Navaids

  func consumeNavaid(_ node: XMLNode) {
    let feature = node.name
    guard let uid = node.child("\(feature)Uid"), let identifier = uid.value("codeId"),
      let location = Self.location(uid)
    else {
      report(
        AIXMRecordError.missingValue(
          feature: feature,
          id: node.child("\(feature)Uid")?.attributes["mid"] ?? "",
          field: "\(feature)Uid"
        )
      )
      return
    }
    let id = uid.attributes["mid"] ?? Self.VORKey(uid) ?? identifier
    guard let type = navaidType(node, id: id) else { return }

    navaidRecords.append(
      OFMXNavaidRecord(
        VORKey: type == .VOR ? Self.VORKey(uid) : Self.VORKey(node.child("VorUid")),
        navaid: Navaid(
          id: id,
          type: type,
          identifier: identifier,
          name: node.value("txtName"),
          location: location.with(
            elevation: Self.length(node, value: "valElev", unit: "uomDistVer")
          ),
          frequency: ValueParsing.frequency(node.value("valFreq"), unit: node.value("uomFreq")),
          DMEChannel: code(
            node,
            "codeChannel",
            feature: feature,
            id: id,
            parse: DMEChannel.init(code:)
          ),
          magneticVariation: ValueParsing.degrees(node.value("valMagVar")),
          country: nil,
          airportID: nil
        )
      )
    )
  }

  private func navaidType(_ node: XMLNode, id: String) -> NavaidType? {
    switch node.name {
      case "Vor":
        guard let type = node.value("codeType") else { return .VOR }
        guard Self.VORCodes.contains(type) else {
          report(
            AIXMRecordError.invalidValue(feature: "Vor", id: id, field: "codeType", value: type)
          )
          return nil
        }
        return .VOR
      case "Dme": return .DME
      case "Tcn": return .TACAN
      default: return .NDB
    }
  }

  /// The navaids, with each DME or TACAN collocated with a VOR joined to it as a VOR/DME or
  /// VORTAC. A DME or TACAN whose VOR is not in the snapshot stands on its own.
  func navaids() -> [Navaid] {
    let VORs = Set(navaidRecords.filter { $0.navaid.type == .VOR }.compactMap(\.VORKey))
    var DMEs = [String: Navaid](), TACANs = [String: Navaid]()
    for record in navaidRecords {
      guard let VOR = record.VORKey else { continue }
      switch record.navaid.type {
        case .DME: DMEs[VOR] = DMEs[VOR] ?? record.navaid
        case .TACAN: TACANs[VOR] = TACANs[VOR] ?? record.navaid
        default: break
      }
    }

    return navaidRecords.compactMap { record in
      guard let VOR = record.VORKey else { return record.navaid }
      switch record.navaid.type {
        case .VOR:
          if let TACAN = TACANs[VOR] { return record.navaid.joined(with: TACAN, as: .VORTAC) }
          if let DME = DMEs[VOR] { return record.navaid.joined(with: DME, as: .VOR_DME) }
          return record.navaid
        default:
          return VORs.contains(VOR) ? nil : record.navaid
      }
    }
  }

  // MARK: Designated points

  func consumeDesignatedPoint(_ node: XMLNode) {
    let id = node.child("DpnUid")?.attributes["mid"] ?? ""
    guard let uid = node.child("DpnUid"), let identifier = uid.value("codeId"),
      let location = Self.location(uid)
    else {
      report(AIXMRecordError.missingValue(feature: "Dpn", id: id, field: "DpnUid"))
      return
    }
    designatedPointRecords.append(
      (
        Self.airportKey(node.child("AhpUidAssoc")),
        DesignatedPoint(
          id: uid.attributes["mid"]
            ?? "\(identifier)|\(location.latitudeDeg)|\(location.longitudeDeg)",
          identifier: identifier,
          name: node.value("txtName"),
          type: code(
            node,
            "codeType",
            feature: "Dpn",
            id: id,
            parse: DesignatedPointType.init(code:)
          ),
          location: location,
          country: nil,
          airportID: nil
        )
      )
    )
  }

  func designatedPoints(airports: [Airport]) -> [DesignatedPoint] {
    let airportsByKey = Dictionary(
      airports.map { ($0.designator, $0) },
      uniquingKeysWith: { first, _ in first }
    )
    return designatedPointRecords.map { airportKey, point in
      guard let airportKey, let airport = airportsByKey[airportKey] else { return point }
      return DesignatedPoint(
        id: point.id,
        identifier: point.identifier,
        name: point.name,
        type: point.type,
        location: point.location,
        country: airport.country,
        airportID: airport.id
      )
    }
  }

  // MARK: Radio services

  func consumeUnit(_ node: XMLNode) {
    guard let key = Self.unitKey(node.child("UniUid")),
      let airport = Self.airportKey(node.child("AhpUid"))
    else { return }
    unitAirports[key] = airport
  }

  func consumeService(_ node: XMLNode) {
    guard let uid = node.child("SerUid"), let key = Self.serviceKey(uid),
      let unitKey = Self.unitKey(uid.child("UniUid"))
    else {
      report(
        AIXMRecordError.missingValue(
          feature: "Ser",
          id: node.child("SerUid")?.attributes["mid"] ?? "",
          field: "SerUid"
        )
      )
      return
    }
    let id = uid.attributes["mid"] ?? key
    serviceRecords.append(
      OFMXServiceRecord(
        key: key,
        unitKey: unitKey,
        id: id,
        type: code(uid, "codeType", feature: "Ser", id: id, parse: RadioServiceType.init(code:))
      )
    )
  }

  func consumeFrequency(_ node: XMLNode) {
    let id = node.child("FqyUid")?.attributes["mid"] ?? ""
    guard let uid = node.child("FqyUid"), let service = Self.serviceKey(uid.child("SerUid")) else {
      report(AIXMRecordError.missingValue(feature: "Fqy", id: id, field: "FqyUid"))
      return
    }
    guard
      let frequency = ValueParsing.frequency(uid.value("valFreqTrans"), unit: node.value("uomFreq"))
    else {
      report(
        AIXMRecordError.invalidValue(
          feature: "Fqy",
          id: id,
          field: "valFreqTrans",
          value: [uid.value("valFreqTrans"), node.value("uomFreq")].compactMap(\.self)
            .joined(separator: " ")
        )
      )
      return
    }
    channelsByService[service, default: []].append(
      RadioChannel(
        id: uid.attributes["mid"] ?? "\(service)|\(frequency.value)",
        frequency: frequency,
        receptionFrequency: ValueParsing.frequency(
          node.value("valFreqRec"),
          unit: node.value("uomFreq")
        ),
        channel: nil,
        mode: nil,
        callSign: node.children("Cdl").lazy.compactMap { $0.value("txtCallSign") }.first
      )
    )
  }

  /// The radio services of each aerodrome, by aerodrome code: those provided by a unit at the
  /// aerodrome. Services with no frequency are left out.
  func radioServicesByAirport() -> [String: [RadioService]] {
    var servicesByAirport = [String: [RadioService]]()
    for record in serviceRecords {
      guard let airport = unitAirports[record.unitKey],
        let channels = channelsByService[record.key], !channels.isEmpty
      else { continue }
      servicesByAirport[airport, default: []].append(
        RadioService(
          id: record.id,
          type: record.type,
          callSign: channels.lazy.compactMap(\.callSign).first,
          channels: channels.sorted { $0.frequency < $1.frequency }
        )
      )
    }
    return servicesByAirport
  }
}

extension Navaid {

  /// A VOR joined with the DME or TACAN collocated with it.
  fileprivate func joined(with distanceEquipment: Self, as type: NavaidType) -> Self {
    Self(
      id: id,
      type: type,
      identifier: identifier,
      name: name ?? distanceEquipment.name,
      location: location,
      frequency: frequency,
      DMEChannel: distanceEquipment.DMEChannel,
      magneticVariation: magneticVariation,
      country: country,
      airportID: airportID
    )
  }
}
