import Foundation

/// The level a vertical distance is measured from.
enum VerticalDatum {
  case ground, meanSeaLevel, ellipsoid, standardPressure

  /// AIXM 5.1 `CodeVerticalReferenceType` values and their AIXM 4.5 and OFMX equivalents.
  private static let codes: [String: Self] = [
    "SFC": .ground, "HEI": .ground, "QFE": .ground,
    "MSL": .meanSeaLevel, "ALT": .meanSeaLevel, "QNH": .meanSeaLevel,
    "W84": .ellipsoid,
    "STD": .standardPressure
  ]

  init?(code: String) {
    guard let datum = Self.codes[code] else { return nil }
    self = datum
  }
}

extension VerticalLimit {
  private static let flightLevelUnit = "FL"

  /**
   A limit from a value, its unit of measure, and its datum, or `nil` when the unit and datum
   contradict each other: a flight level measured from anything but standard pressure, or a
   length measured from standard pressure.
   */
  init?(value: Double, unit: String, datum: VerticalDatum?) {
    if unit.uppercased() == Self.flightLevelUnit {
      guard datum == nil || datum == .standardPressure, value >= 0, value == value.rounded()
      else { return nil }
      self = .flightLevel(UInt(value))
      return
    }
    guard let lengthUnit = ValueParsing.lengthUnit(unit), let datum else { return nil }
    let length = Measurement(value: value, unit: lengthUnit)
    switch datum {
      case .ground: self = value == 0 ? .surface : .aboveGroundLevel(length)
      case .meanSeaLevel: self = .aboveMeanSeaLevel(length)
      case .ellipsoid: self = .aboveEllipsoid(length)
      case .standardPressure: return nil
    }
  }
}

extension Timesheet {
  private static let UTC = "UTC"

  /// The offset from UTC of an AIXM 5.1 `timeReference` such as `UTC` or `UTC+1`.
  static func UTCOffsetHours(_ code: String?) -> Int? {
    guard let code else { return 0 }
    guard code.hasPrefix(Self.UTC) else { return nil }
    let offset = code.dropFirst(Self.UTC.count)
    return offset.isEmpty ? 0 : Int(offset)
  }
}

extension FeatureBuilder {

  /// A timesheet from its fields, reporting any that can't be read.
  func timesheet(
    _ node: XMLNode,
    fields: TimesheetFields,
    feature: String,
    id: String
  ) -> Timesheet? {
    func dateOrTime(
      _ field: String,
      _ parse: (String?) -> DateComponents?
    ) throws(AIXMRecordError) -> DateComponents? {
      guard let text = node.value(field) else { return nil }
      guard let value = parse(text) else {
        throw .invalidValue(feature: feature, id: id, field: field, value: text)
      }
      return value
    }

    do {
      let timeReference = node.value(fields.timeReference)
      let offset = fields.parseOffset(timeReference)
      guard let offset else {
        throw AIXMRecordError.invalidValue(
          feature: feature,
          id: id,
          field: fields.timeReference,
          value: timeReference ?? ""
        )
      }
      return Timesheet(
        UTCOffsetHours: offset.hours,
        followsSummerTime: offset.followsSummerTime
          || fields.daylightSaving.map { node.value($0) == "YES" } == true,
        startDate: try dateOrTime(fields.startDate, ValueParsing.dayAndMonth),
        endDate: try dateOrTime(fields.endDate, ValueParsing.dayAndMonth),
        day: code(node, fields.day, feature: feature, id: id, parse: Timesheet.Day.init(code:)),
        endDay: code(
          node,
          fields.endDay,
          feature: feature,
          id: id,
          parse: Timesheet.Day.init(code:)
        ),
        startTime: try dateOrTime(fields.startTime, ValueParsing.timeOfDay),
        startEvent: code(
          node,
          fields.startEvent,
          feature: feature,
          id: id,
          parse: Timesheet.SolarEvent.init(code:)
        ),
        endTime: try dateOrTime(fields.endTime, ValueParsing.timeOfDay),
        endEvent: code(
          node,
          fields.endEvent,
          feature: feature,
          id: id,
          parse: Timesheet.SolarEvent.init(code:)
        ),
        isExcluded: fields.excluded.map { node.value($0) == "YES" } == true
      )
    } catch {
      report(error)
      return nil
    }
  }
}

/// The element names a format gives a timesheet's fields.
struct TimesheetFields {
  static let AIXM51 = Self(
    timeReference: "timeReference",
    startDate: "startDate",
    endDate: "endDate",
    day: "day",
    endDay: "dayTil",
    startTime: "startTime",
    startEvent: "startEvent",
    endTime: "endTime",
    endEvent: "endEvent",
    daylightSaving: "daylightSavingAdjust",
    excluded: "excluded"
  ) { code in Timesheet.UTCOffsetHours(code).map { ($0, false) } }

  static let OFMX = Self(
    timeReference: "codeTimeRef",
    startDate: "dateValidWef",
    endDate: "dateValidTil",
    day: "codeDay",
    endDay: "codeDayTil",
    startTime: "timeWef",
    startEvent: "codeEventWef",
    endTime: "timeTil",
    endEvent: "codeEventTil",
    daylightSaving: nil,
    excluded: nil
  ) { code in
    switch code {
      case nil, "UTC": (0, false)
      case "UTCW": (0, true)
      default: nil
    }
  }

  let timeReference: String
  let startDate: String
  let endDate: String
  let day: String
  let endDay: String
  let startTime: String
  let startEvent: String
  let endTime: String
  let endEvent: String
  let daylightSaving: String?
  let excluded: String?

  /// The UTC offset in hours of a time reference code, and whether it follows summer time.
  let parseOffset: @Sendable (String?) -> (hours: Int, followsSummerTime: Bool)?
}
