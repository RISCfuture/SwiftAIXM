/// Writes small AIXM 5.1 messages, so a test can state exactly the features it reads.
enum AIXM51Document {

  /// A message holding the given features.
  static func message(_ features: String...) -> String {
    message(features: features)
  }

  /// A message holding the given features.
  static func message(features: [String]) -> String {
    """
    <?xml version="1.0" encoding="UTF-8"?>
    <message:AIXMBasicMessage xmlns:aixm="http://www.aixm.aero/schema/5.1"
        xmlns:gml="http://www.opengis.net/gml/3.2"
        xmlns:message="http://www.aixm.aero/schema/5.1/message"
        xmlns:xlink="http://www.w3.org/1999/xlink"
        xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"
        gml:id="message">
    \(features.map { "<message:hasMember>\($0)</message:hasMember>" }.joined(separator: "\n"))
    </message:AIXMBasicMessage>
    """
  }

  /// A feature with one `BASELINE` time slice, valid since 2020, holding the given properties.
  static func feature(
    _ name: String,
    uuid: String?,
    localID: String? = nil,
    _ properties: String...
  ) -> String {
    feature(name, uuid: uuid, localID: localID, slices: [slice(name, properties: properties)])
  }

  /// A feature with the given time slices.
  static func feature(
    _ name: String,
    uuid: String?,
    localID: String? = nil,
    slices: [String]
  ) -> String {
    let identifier = uuid.map { #"<gml:identifier codeSpace="urn:uuid:">\#($0)</gml:identifier>"# }
    return """
      <aixm:\(name)\(localID.map { #" gml:id="\#($0)""# } ?? "")>
        \(identifier ?? "")
        \(slices.map { "<aixm:timeSlice>\($0)</aixm:timeSlice>" }.joined())
      </aixm:\(name)>
      """
  }

  /// A time slice of the named feature. Without either end of its valid time, the slice has no
  /// valid time at all.
  static func slice(
    _ feature: String,
    interpretation: String = "BASELINE",
    sequence: Int = 1,
    correction: Int = 0,
    validFrom: String? = "2020-01-01T00:00:00Z",
    validUntil: String? = nil,
    lifetimeEnd: String? = nil,
    properties: [String]
  ) -> String {
    let validTime =
      validFrom == nil && validUntil == nil
      ? ""
      : """
      <gml:validTime><gml:TimePeriod>
        \(validFrom.map { "<gml:beginPosition>\($0)</gml:beginPosition>" } ?? "")
        \
      \(validUntil.map { "<gml:endPosition>\($0)</gml:endPosition>" }
            ?? #"<gml:endPosition indeterminatePosition="unknown"/>"#)
      </gml:TimePeriod></gml:validTime>
      """
    let lifetime = lifetimeEnd.map {
      """
      <aixm:featureLifetime><gml:TimePeriod>
        <gml:beginPosition>2020-01-01T00:00:00Z</gml:beginPosition>
        <gml:endPosition>\($0)</gml:endPosition>
      </gml:TimePeriod></aixm:featureLifetime>
      """
    }
    return """
      <aixm:\(feature)TimeSlice>
        \(validTime)
        <aixm:interpretation>\(interpretation)</aixm:interpretation>
        <aixm:sequenceNumber>\(sequence)</aixm:sequenceNumber>
        <aixm:correctionNumber>\(correction)</aixm:correctionNumber>
        \(lifetime ?? "")
        \(properties.joined(separator: "\n"))
      </aixm:\(feature)TimeSlice>
      """
  }

  /// A property with a text value and, optionally, a unit of measure.
  static func value(_ property: String, _ text: String, uom: String? = nil) -> String {
    "<aixm:\(property)\(uom.map { #" uom="\#($0)""# } ?? "")>\(text)</aixm:\(property)>"
  }

  /// A property referring to another feature.
  static func reference(_ property: String, _ href: String) -> String {
    #"<aixm:\#(property) xlink:href="\#(href)"/>"#
  }

  /// A property holding an `aixm:ElevatedPoint`.
  static func elevatedPoint(
    _ property: String,
    _ position: String,
    srsName: String = "urn:ogc:def:crs:EPSG::4326",
    elevation: String? = nil
  ) -> String {
    """
    <aixm:\(property)><aixm:ElevatedPoint srsName="\(srsName)">
      <gml:pos>\(position)</gml:pos>
      \(elevation.map { #"<aixm:elevation uom="FT">\#($0)</aixm:elevation>"# } ?? "")
    </aixm:ElevatedPoint></aixm:\(property)>
    """
  }

  /// A runway centre-line point's declared distance, with each of its scheduled values.
  static func declaredDistance(_ type: String, meters values: Double...) -> String {
    let declaredValues = values.map { value in
      """
      <aixm:declaredValue><aixm:RunwayDeclaredDistanceValue>
        <aixm:distance uom="M">\(value)</aixm:distance>
      </aixm:RunwayDeclaredDistanceValue></aixm:declaredValue>
      """
    }
    return """
      <aixm:associatedDeclaredDistance><aixm:RunwayDeclaredDistance>
        <aixm:type>\(type)</aixm:type>
        \(declaredValues.joined())
      </aixm:RunwayDeclaredDistance></aixm:associatedDeclaredDistance>
      """
  }
}

// MARK: - Aerodrome features

extension AIXM51Document {

  /// An `AirportHeliport`, identified by `uuid` and locally by `gml:id` `ahp-<uuid>`.
  static func airport(uuid: String = "ahp", designator: String? = "XXAA", _ properties: String...)
    -> String
  {
    feature(
      "AirportHeliport",
      uuid: uuid,
      localID: "ahp-\(uuid)",
      slices: [
        slice(
          "AirportHeliport",
          properties: (designator.map { [value("designator", $0)] } ?? []) + properties
        )
      ]
    )
  }

  /// A `Runway` of the aerodrome `airport` refers to.
  static func runway(
    uuid: String = "rwy",
    airport: String? = "urn:uuid:ahp",
    designator: String? = "09/27",
    _ properties: String...
  ) -> String {
    feature(
      "Runway",
      uuid: uuid,
      slices: [
        slice(
          "Runway",
          properties: (designator.map { [value("designator", $0)] } ?? [])
            + (airport.map { [reference("associatedAirportHeliport", $0)] } ?? []) + properties
        )
      ]
    )
  }

  /// A `RunwayDirection` of the runway `runway` refers to.
  static func direction(
    uuid: String,
    runway: String = "urn:uuid:rwy",
    designator: String?,
    _ properties: String...
  ) -> String {
    feature(
      "RunwayDirection",
      uuid: uuid,
      slices: [
        slice(
          "RunwayDirection",
          properties: (designator.map { [value("designator", $0)] } ?? [])
            + [reference("usedRunway", runway)] + properties
        )
      ]
    )
  }

  /// A `RunwayCentrelinePoint` on the runway direction `direction` refers to.
  static func centrelinePoint(
    uuid: String,
    direction: String,
    role: String?,
    _ properties: String...
  ) -> String {
    centrelinePoint(uuid: uuid, direction: direction, role: role, properties: properties)
  }

  /// A `RunwayCentrelinePoint` on the runway direction `direction` refers to.
  static func centrelinePoint(
    uuid: String,
    direction: String,
    role: String?,
    properties: [String]
  ) -> String {
    feature(
      "RunwayCentrelinePoint",
      uuid: uuid,
      slices: [
        slice(
          "RunwayCentrelinePoint",
          properties: (role.map { [value("role", $0)] } ?? [])
            + [reference("onRunway", direction)] + properties
        )
      ]
    )
  }
}

// MARK: - Airspace features

extension AIXM51Document {

  /// An `Airspace` of the given type, made of the given geometry components.
  static func airspace(
    uuid: String,
    type: String = "R",
    components: [String],
    _ properties: String...
  ) -> String {
    feature(
      "Airspace",
      uuid: uuid,
      slices: [
        slice(
          "Airspace",
          properties: [value("type", type)] + properties
            + components.map { "<aixm:geometryComponent>\($0)</aixm:geometryComponent>" }
        )
      ]
    )
  }

  /// An `AirspaceGeometryComponent` whose volume has the given limits and lateral extent.
  static func component(
    operation: String = "BASE",
    sequence: Int = 1,
    upper: (value: String, uom: String, reference: String)? = nil,
    lower: (value: String, uom: String, reference: String)? = nil,
    extent: String
  ) -> String {
    func limit(_ name: String, _ limit: (value: String, uom: String, reference: String)?) -> String
    {
      guard let limit else { return "" }
      return value("\(name)Limit", limit.value, uom: limit.uom)
        + value("\(name)LimitReference", limit.reference)
    }
    return """
      <aixm:AirspaceGeometryComponent>
        <aixm:operation>\(operation)</aixm:operation>
        <aixm:operationSequence>\(sequence)</aixm:operationSequence>
        <aixm:theAirspaceVolume><aixm:AirspaceVolume>
          \(limit("upper", upper))\(limit("lower", lower))\(extent)
        </aixm:AirspaceVolume></aixm:theAirspaceVolume>
      </aixm:AirspaceGeometryComponent>
      """
  }

  /// A `horizontalProjection` with one ring made of the given curve members.
  static func projection(_ curveMembers: String...) -> String {
    """
    <aixm:horizontalProjection><aixm:Surface><gml:patches><gml:PolygonPatch><gml:exterior><gml:Ring>
      \(curveMembers.joined())
    </gml:Ring></gml:exterior></gml:PolygonPatch></gml:patches></aixm:Surface></aixm:horizontalProjection>
    """
  }

  /// A curve member holding a geodesic string through the given `latitude longitude` positions.
  static func line(_ positions: String...) -> String {
    let points = positions.map {
      "<gml:pointProperty><aixm:Point><gml:pos>\($0)</gml:pos></aixm:Point></gml:pointProperty>"
    }
    return """
      <gml:curveMember><aixm:Curve><gml:segments><gml:GeodesicString>
        \(points.joined())
      </gml:GeodesicString></gml:segments></aixm:Curve></gml:curveMember>
      """
  }

  /// A curve member that follows the `GeoBorder` `href` refers to.
  static func border(_ href: String) -> String {
    #"<gml:curveMember xlink:href="\#(href)"/>"#
  }

  /// A `GeoBorder` through the given `latitude longitude` positions.
  static func geoBorder(uuid: String, _ positions: String...) -> String {
    let points = positions.map {
      "<gml:pointProperty><aixm:Point><gml:pos>\($0)</gml:pos></aixm:Point></gml:pointProperty>"
    }
    return feature(
      "GeoBorder",
      uuid: uuid,
      """
      <aixm:border><aixm:Curve><gml:segments><gml:GeodesicString>
        \(points.joined())
      </gml:GeodesicString></gml:segments></aixm:Curve></aixm:border>
      """
    )
  }
}
