public import Foundation

/**
 A 28-day AIRAC cycle, identified as ICAO does by the last two digits of its year and its
 number within that year, such as `2613`.

 Each cycle takes effect at 00:00 UTC on its effective date and remains in effect until the
 next one takes effect. A cycle is encoded as its identifier.
 */
public struct AIRACCycle: Sendable, Hashable, Comparable, CustomStringConvertible {

  /// Cycle 2001 took effect on 2 January 2020; every cycle since follows 28 days after the last.
  private static let datum = Date(timeIntervalSince1970: 1_577_923_200)
  private static let daysPerCycle = 28
  private static let secondsPerDay = 86_400
  private static let secondsPerCycle = TimeInterval(daysPerCycle * secondsPerDay)
  private static let identifierLength = 4
  private static let centuryStart = 2000
  private static let yearDigits = 100
  private static let twoDigitThreshold = 10

  private static let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    return calendar
  }()

  /// The cycle in effect now.
  public static var current: Self { Self(containing: .now) }

  /// Cycles since cycle 2001.
  private let index: Int

  /// The instant the cycle takes effect: 00:00 UTC on its effective date.
  public var effectiveDate: Date {
    Self.datum.addingTimeInterval(Double(index) * Self.secondsPerCycle)
  }

  /// The instant the cycle stops being in effect, which is when the next cycle takes effect.
  public var expirationDate: Date { next.effectiveDate }

  /// The period the cycle is in effect.
  public var dateInterval: DateInterval {
    DateInterval(start: effectiveDate, end: expirationDate)
  }

  /// The year the cycle takes effect in, such as `2026`.
  public var year: Int { Self.calendar.component(.year, from: effectiveDate) }

  /// The cycle's number within its year, starting at 1.
  public var number: Int { index - Self.firstIndex(ofYear: year) + 1 }

  /// The four-digit identifier, such as `"2613"`.
  public var identifier: String {
    Self.twoDigits(year % Self.yearDigits) + Self.twoDigits(number)
  }

  /// The effective date as `YYYYMMDD`, as NATS writes it in data set file names.
  public var compactEffectiveDate: String {
    effectiveDate.formatted(.iso8601.year().month().day().dateSeparator(.omitted))
  }

  /// The cycle that follows this one.
  public var next: Self { Self(index: index + 1) }

  /// The cycle before this one.
  public var previous: Self { Self(index: index - 1) }

  /// The cycle's identifier.
  public var description: String { identifier }

  private init(index: Int) {
    self.index = index
  }

  /// The cycle in effect at the given instant.
  public init(containing date: Date) {
    index = Int((date.timeIntervalSince(Self.datum) / Self.secondsPerCycle).rounded(.down))
  }

  /// The cycle with the given four-digit identifier, such as `"2613"`, or `nil` if no cycle
  /// has it.
  public init?(identifier: String) {
    guard identifier.count == Self.identifierLength, identifier.allSatisfy(\.isASCII),
      let yearPart = Int(identifier.prefix(2)), let number = Int(identifier.suffix(2)), number >= 1
    else { return nil }

    let year = Self.centuryStart + yearPart
    let cycle = Self(index: Self.firstIndex(ofYear: year) + number - 1)
    guard cycle.year == year else { return nil }
    self = cycle
  }

  /// The index of the first cycle to take effect in the given year.
  private static func firstIndex(ofYear year: Int) -> Int {
    guard let newYear = calendar.date(from: DateComponents(year: year, month: 1, day: 1)) else {
      preconditionFailure("Every year has a first of January")
    }
    let containing = Self(containing: newYear)
    return containing.effectiveDate < newYear ? containing.index + 1 : containing.index
  }

  private static func twoDigits(_ value: Int) -> String {
    value < twoDigitThreshold ? "0\(value)" : String(value)
  }

  public static func < (lhs: Self, rhs: Self) -> Bool { lhs.index < rhs.index }

  /// Whether the cycle is in effect at the given instant.
  public func contains(_ date: Date) -> Bool {
    dateInterval.start <= date && date < dateInterval.end
  }
}

extension AIRACCycle: Codable {
  public init(from decoder: any Decoder) throws {
    let container = try decoder.singleValueContainer()
    let identifier = try container.decode(String.self)
    guard let cycle = Self(identifier: identifier) else {
      throw DecodingError.dataCorruptedError(
        in: container,
        debugDescription: "“\(identifier)” is not an AIRAC cycle identifier."
      )
    }
    self = cycle
  }

  public func encode(to encoder: any Encoder) throws {
    var container = encoder.singleValueContainer()
    try container.encode(identifier)
  }
}
