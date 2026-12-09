import Foundation
import Testing

@testable import SwiftAIXM

@Suite
struct `AIRAC cycles` {
  private static func date(_ text: String) throws -> Date {
    try Date(text, strategy: .iso8601)
  }

  @Test(arguments: [
    ("2001", "2020-01-02T00:00:00Z"),
    ("2013", "2020-12-03T00:00:00Z"),
    ("2014", "2020-12-31T00:00:00Z"),
    ("2101", "2021-01-28T00:00:00Z"),
    ("2612", "2026-11-26T00:00:00Z"),
    ("2613", "2026-12-24T00:00:00Z"),
    ("2701", "2027-01-21T00:00:00Z")
  ])
  func `takes effect 28 days after the cycle before`(identifier: String, effective: String) throws {
    let cycle = try #require(AIRACCycle(identifier: identifier))
    #expect(cycle.effectiveDate == (try Self.date(effective)))
    #expect(cycle.identifier == identifier)
    #expect(cycle.next.previous == cycle)
  }

  @Test
  func `numbers cycles within their year`() throws {
    let last = try #require(AIRACCycle(identifier: "2613"))
    #expect(last.next.identifier == "2701")
    #expect(last.year == 2026)
    #expect(last.number == 13)
    #expect(last.compactEffectiveDate == "20261224")
  }

  @Test(arguments: ["2614", "2700", "2015", "26", "26AB"])
  func `rejects an identifier no cycle has`(identifier: String) {
    #expect(AIRACCycle(identifier: identifier) == nil)
  }

  @Test
  func `contains the instants from its effective date until the next cycle's`() throws {
    let cycle = try #require(AIRACCycle(identifier: "2612"))
    #expect(AIRACCycle(containing: cycle.effectiveDate) == cycle)
    #expect(AIRACCycle(containing: cycle.expirationDate.addingTimeInterval(-1)) == cycle)
    #expect(AIRACCycle(containing: cycle.expirationDate) == cycle.next)
    #expect(cycle.contains(try Self.date("2026-12-01T12:00:00Z")))
  }

  @Test
  func `encodes as its identifier`() throws {
    let cycle = try #require(AIRACCycle(identifier: "2612"))
    let data = try JSONEncoder().encode([cycle])
    #expect(String(bytes: data, encoding: .utf8) == #"["2612"]"#)
    #expect(try JSONDecoder().decode([AIRACCycle].self, from: data) == [cycle])
  }
}
