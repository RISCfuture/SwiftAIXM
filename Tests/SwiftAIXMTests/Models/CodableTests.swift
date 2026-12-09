import Foundation
import Testing

@testable import SwiftAIXM

@Suite
struct `Encoded data sets` {
  @Test
  func `round-trips every record kind`() throws {
    let dataset = try AIXMDataset(
      url: Fixtures.url(Fixtures.aerodrome),
      cycle: AIRACCycle(identifier: "2612")
    )
    let decoded = try JSONDecoder().decode(
      AIXMDataset.self,
      from: JSONEncoder().encode(dataset)
    )
    #expect(decoded.airports == dataset.airports)
    #expect(decoded.navaids == dataset.navaids)
    #expect(decoded.designatedPoints == dataset.designatedPoints)
    #expect(decoded.airspaces == dataset.airspaces)
    #expect(decoded.effectiveFrom == dataset.effectiveFrom)
    #expect(decoded.effectiveUntil == dataset.effectiveUntil)
  }

  @Test
  func `decodes a data set encoded before it had navaids, airspace, or radio services`() throws {
    let json = """
      {"format": "AIXM51", "obstacles": [], "airports": [{
        "id": "ahp", "designator": "XXAA", "name": "TEST FIELD", "runways": []
      }]}
      """
    let dataset = try JSONDecoder().decode(AIXMDataset.self, from: Data(json.utf8))
    #expect(dataset.airports.only?.radioServices.isEmpty == true)
    #expect(dataset.airports.only?.country == nil)
    #expect(dataset.navaids.isEmpty)
    #expect(dataset.airspaces.isEmpty)
    #expect(dataset.effectiveFrom == nil)
  }
}
