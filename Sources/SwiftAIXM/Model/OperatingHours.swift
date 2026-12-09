public import Foundation

/// The hours something is available or active.
public enum OperatingHours: Sendable, Codable, Hashable {

  /// Continuously, day and night (`H24`).
  case continuous

  /// From sunrise to sunset (`HJ`).
  case daylight

  /// From sunset to sunrise (`HN`).
  case night

  /// No specific hours (`HX`).
  case unspecified

  /// As operational requirements dictate (`HO`).
  case operationalRequirements

  /// As published by NOTAM.
  case byNOTAM

  /// During the periods of a timetable.
  case timetable([Timesheet])

  /// A schedule the data set describes as `OTHER`.
  case other

  /// OFMX `codeWorkHr` values that stand for a schedule on their own; `TIMSH` stands for the
  /// timetable that follows it.
  static let OFMXCodes: [String: Self] = [
    "H24": .continuous,
    "HJ": .daylight,
    "HN": .night,
    "HX": .unspecified,
    "HO": .operationalRequirements,
    "NOTAM": .byNOTAM,
    "OTHER": .other
  ]

  /// The OFMX `codeWorkHr` value for a timetable.
  static let OFMXTimetableCode = "TIMSH"
}

/**
 One period of a timetable: the days, dates, and times it covers.

 Days and dates are inclusive. A time may be given by the clock or by sunrise or sunset, and
 in UTC or in UTC adjusted for summer time.
 */
public struct Timesheet: Sendable, Codable, Hashable {

  /// The offset of the timesheet's times from UTC, in hours.
  public let UTCOffsetHours: Int

  /// Whether the times are an hour earlier while summer time is in effect.
  public let followsSummerTime: Bool

  /// The first date of the year the period applies, as a month and day.
  public let startDate: DateComponents?

  /// The last date of the year the period applies, as a month and day.
  public let endDate: DateComponents?

  /// The day the period applies, or the first of a range of days.
  public let day: Day?

  /// The last day of a range of days.
  public let endDay: Day?

  /// The time of day the period starts, as an hour and minute.
  public let startTime: DateComponents?

  /// The event the period starts at, when it starts at sunrise or sunset.
  public let startEvent: SolarEvent?

  /// The time of day the period ends, as an hour and minute. `24:00` is the end of the day.
  public let endTime: DateComponents?

  /// The event the period ends at, when it ends at sunrise or sunset.
  public let endEvent: SolarEvent?

  /// Whether the period is excluded from the timetable rather than included in it.
  public let isExcluded: Bool

  /// Creates a timesheet.
  public init(
    UTCOffsetHours: Int,
    followsSummerTime: Bool,
    startDate: DateComponents?,
    endDate: DateComponents?,
    day: Day?,
    endDay: Day?,
    startTime: DateComponents?,
    startEvent: SolarEvent?,
    endTime: DateComponents?,
    endEvent: SolarEvent?,
    isExcluded: Bool
  ) {
    self.UTCOffsetHours = UTCOffsetHours
    self.followsSummerTime = followsSummerTime
    self.startDate = startDate
    self.endDate = endDate
    self.day = day
    self.endDay = endDay
    self.startTime = startTime
    self.startEvent = startEvent
    self.endTime = endTime
    self.endEvent = endEvent
    self.isExcluded = isExcluded
  }

  /// A day a ``Timesheet`` applies.
  public enum Day: String, Sendable, Codable, CaseIterable {

    /// Monday.
    case monday = "MON"

    /// Tuesday.
    case tuesday = "TUE"

    /// Wednesday.
    case wednesday = "WED"

    /// Thursday.
    case thursday = "THU"

    /// Friday.
    case friday = "FRI"

    /// Saturday.
    case saturday = "SAT"

    /// Sunday.
    case sunday = "SUN"

    /// A working day.
    case workingDay = "WORK_DAY"

    /// The day before a working day.
    case beforeWorkingDay = "BEF_WORK_DAY"

    /// The day after a working day.
    case afterWorkingDay = "AFT_WORK_DAY"

    /// A public holiday.
    case holiday = "HOL"

    /// The day before a public holiday.
    case beforeHoliday = "BEF_HOL"

    /// The day after a public holiday.
    case afterHoliday = "AFT_HOL"

    /// Any day.
    case any = "ANY"

    /// A Friday with heavy traffic.
    case busyFriday = "BUSY_FRI"

    /// A day the data set describes as `OTHER`.
    case other = "OTHER"

    /// AIXM 4.5 and OFMX spellings of AIXM 5.1 codes.
    private static let AIXM45Codes: [String: Self] = [
      "WD": .workingDay,
      "PWD": .beforeWorkingDay,
      "AWD": .afterWorkingDay,
      "LH": .holiday,
      "PLH": .beforeHoliday,
      "ALH": .afterHoliday
    ]

    /// Reads a code as written in an AIXM 5.1 or OFMX data set.
    init?(code: String) {
      guard let value = Self(rawValue: code) ?? Self.AIXM45Codes[code] ?? Self(otherCode: code)
      else { return nil }
      self = value
    }
  }

  /// Sunrise or sunset.
  public enum SolarEvent: String, Sendable, Codable, CaseIterable {

    /// Sunrise.
    case sunrise = "SR"

    /// Sunset.
    case sunset = "SS"

    /// An event the data set describes as `OTHER`.
    case other = "OTHER"

    /// Reads a code as written in an AIXM 5.1 data set.
    init?(code: String) {
      guard let value = Self(rawValue: code) ?? Self(otherCode: code) else { return nil }
      self = value
    }
  }
}
