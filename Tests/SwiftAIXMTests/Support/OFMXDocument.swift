/// Writes small OFMX snapshots, so a test can state exactly the features it reads.
enum OFMXDocument {

  /// A snapshot holding the given features.
  static func snapshot(_ features: String...) -> String {
    snapshot(features: features)
  }

  /// A snapshot holding the given features.
  static func snapshot(features: [String]) -> String {
    """
    <?xml version="1.0" encoding="utf-8"?>
    <OFMX-Snapshot version="0.1" effective="2026-10-23T20:15:34Z">
    \(features.joined(separator: "\n"))
    </OFMX-Snapshot>
    """
  }

  /// An aerodrome's `AhpUid`, its natural key.
  static func airportUID(_ code: String?) -> String {
    #"<AhpUid mid="ahp-\#(code ?? "")">\#(code.map { "<codeId>\($0)</codeId>" } ?? "")</AhpUid>"#
  }

  /// A runway's `RwyUid`: its aerodrome and its designator.
  static func runwayUID(_ airport: String, _ designator: String?) -> String {
    """
    <RwyUid \
    mid="rwy-\(airport)-\(designator ?? "")">\(airportUID(airport))\(designator.map { "<txtDesig>\($0)</txtDesig>" } ?? "")</RwyUid>
    """
  }

  /// A runway direction's `RdnUid`: its runway and its designator.
  static func directionUID(_ airport: String, _ runway: String, _ designator: String?) -> String {
    """
    <RdnUid \
    mid="rdn-\(airport)-\(designator ?? "")">\(runwayUID(airport, runway))\(designator.map { "<txtDesig>\($0)</txtDesig>" } ?? "")</RdnUid>
    """
  }

  /// An aerodrome.
  static func airport(_ code: String?, _ properties: String...) -> String {
    "<Ahp>\(airportUID(code))\(properties.joined())</Ahp>"
  }

  /// A runway.
  static func runway(_ airport: String, _ designator: String?, _ properties: String...) -> String {
    "<Rwy>\(runwayUID(airport, designator))\(properties.joined())</Rwy>"
  }

  /// A runway direction.
  static func direction(
    _ airport: String,
    _ runway: String,
    _ designator: String?,
    _ properties: String...
  ) -> String {
    "<Rdn>\(directionUID(airport, runway, designator))\(properties.joined())</Rdn>"
  }

  /// A declared distance.
  static func declaredDistance(
    _ airport: String,
    _ runway: String,
    _ direction: String,
    type: String,
    period: String = "A",
    value: String,
    unit: String = "M"
  ) -> String {
    """
    <Rdd><RddUid>\(directionUID(airport, runway, direction))<codeType>\(type)</codeType><codeDayPeriod>\(period)</codeDayPeriod></RddUid><valDist>\(value)</valDist><uomDist>\(unit)</uomDist></Rdd>
    """
  }

  /// An obstacle at the given position.
  static func obstacle(
    mid: String,
    latitude: String?,
    longitude: String?,
    _ properties: String...
  ) -> String {
    """
    <Obs><ObsUid \
    mid="\(mid)">\(latitude.map { "<geoLat>\($0)</geoLat>" } ?? "")\(longitude.map { "<geoLong>\($0)</geoLong>" } ?? "")</ObsUid>\(properties.joined())</Obs>
    """
  }

  /// An element with a text value.
  static func value(_ element: String, _ text: String) -> String {
    "<\(element)>\(text)</\(element)>"
  }
}

// MARK: - Airspace and navaid features

extension OFMXDocument {

  /// An `AseUid`, the natural key of an airspace.
  static func airspaceUID(_ element: String = "AseUid", type: String, id: String) -> String {
    #"<\#(element) mid="ase-\#(id)"><codeType>\#(type)</codeType><codeId>\#(id)</codeId></\#(element)>"#
  }

  /// An airspace.
  static func airspace(type: String, id: String, _ properties: String...) -> String {
    "<Ase>\(airspaceUID(type: type, id: id))\(properties.joined())</Ase>"
  }

  /// An airspace's boundary, through the given vertices.
  static func boundary(type: String, id: String, _ vertices: String...) -> String {
    "<Abd><AbdUid mid=\"abd-\(id)\">\(airspaceUID(type: type, id: id))</AbdUid>\(vertices.joined())</Abd>"
  }

  /// A boundary vertex, with the given properties after its position.
  static func vertex(
    _ type: String,
    _ latitude: String,
    _ longitude: String,
    _ properties: String...
  ) -> String {
    """
    <Avx>\(properties.joined())<codeType>\(type)</codeType><geoLat>\(latitude)</geoLat><geoLong>\(longitude)</geoLong></Avx>
    """
  }

  /// A border through the given `(latitude, longitude)` vertices.
  static func border(_ name: String, _ vertices: (String, String)...) -> String {
    let points = vertices.map {
      "<Gbv><codeType>GRC</codeType><geoLat>\($0.0)</geoLat><geoLong>\($0.1)</geoLong></Gbv>"
    }
    return
      "<Gbr><GbrUid mid=\"gbr-\(name)\"><txtName>\(name)</txtName></GbrUid>\(points.joined())</Gbr>"
  }

  /// A navaid of the given OFMX feature, such as `Vor` or `Dme`.
  static func navaid(
    _ feature: String,
    id: String,
    latitude: String,
    longitude: String,
    _ properties: String...
  ) -> String {
    """
    <\(feature)><\(feature)Uid \
    mid="\(feature)-\(id)"><codeId>\(id)</codeId><geoLat>\(latitude)</geoLat><geoLong>\(longitude)</geoLong></\(feature)Uid>\(properties.joined())</\(feature)>
    """
  }

  /// A `VorUid` naming the VOR a DME or TACAN is collocated with.
  static func VORUID(id: String, latitude: String, longitude: String) -> String {
    "<VorUid><codeId>\(id)</codeId><geoLat>\(latitude)</geoLat><geoLong>\(longitude)</geoLong></VorUid>"
  }
}
