import Foundation
import Testing

@testable import SwiftAIXM

@Suite
struct `AIXM 5.1 airspace records` {
  private typealias Doc = AIXM51Document

  private static let square = Doc.projection(
    Doc.line("51.0 -1.0", "51.0 0.0", "50.0 0.0", "50.0 -1.0", "51.0 -1.0")
  )

  private static func airspaces(_ features: String...) throws -> ([Airspace], [RecordProblem]) {
    let (dataset, problems) = try Fixtures.dataset(document: Doc.message(features: features))
    return (dataset.airspaces, problems)
  }

  @Test(arguments: [
    (("195", "FL", "MSL"), "MSL 195 FL"),
    (("5000", "FT", "STD"), "STD 5000 FT")
  ])
  func `reports a limit whose unit contradicts its reference`(
    upper: (value: String, uom: String, reference: String),
    written: String
  ) throws {
    let (airspaces, problems) = try Self.airspaces(
      Doc.airspace(
        uuid: "ase",
        components: [
          Doc.component(upper: upper, lower: ("0", "FT", "SFC"), extent: Self.square)
        ]
      )
    )
    #expect(
      problems == [.invalid(feature: "Airspace", id: "ase", field: "upperLimit", value: written)]
    )
    let airspace = try #require(airspaces.only)
    #expect(airspace.upperLimit == nil)
    #expect(airspace.lowerLimit == .surface)
  }

  @Test
  func `skips an airspace that subtracts a volume`() throws {
    let (airspaces, problems) = try Self.airspaces(
      Doc.airspace(
        uuid: "ase",
        components: [
          Doc.component(extent: Self.square),
          Doc.component(operation: "SUBTR", sequence: 2, extent: Self.square)
        ]
      )
    )
    #expect(airspaces.isEmpty)
    #expect(
      problems == [.invalid(feature: "Airspace", id: "ase", field: "operation", value: "SUBTR")]
    )
  }

  @Test
  func `joins volumes into one ring each`() throws {
    let other = Doc.projection(Doc.line("53.0 -1.0", "53.0 0.0", "52.0 0.0", "53.0 -1.0"))
    let (airspaces, problems) = try Self.airspaces(
      Doc.airspace(
        uuid: "ase",
        components: [
          Doc.component(extent: Self.square),
          Doc.component(operation: "UNION", sequence: 2, extent: other)
        ]
      )
    )
    #expect(problems.isEmpty)
    #expect(airspaces.only?.boundary.map(\.count) == [5, 4])
  }

  @Test
  func `skips an airspace whose border is not in the data set`() throws {
    let (airspaces, problems) = try Self.airspaces(
      Doc.airspace(
        uuid: "ase",
        components: [
          Doc.component(
            extent: Doc.projection(
              Doc.line("51.0 -1.0", "51.0 0.0"),
              Doc.border("urn:uuid:coast"),
              Doc.line("50.0 -1.0", "51.0 -1.0")
            )
          )
        ]
      )
    )
    #expect(airspaces.isEmpty)
    #expect(
      problems == [.unresolved(feature: "Airspace", id: "ase", reference: "urn:uuid:coast")]
    )
  }

  @Test
  func `follows a border against the direction it is drawn in`() throws {
    let (airspaces, problems) = try Self.airspaces(
      Doc.geoBorder(uuid: "coast", "49.9 -1.0", "50.4 -0.6", "50.6 -0.4", "51.1 0.0"),
      Doc.airspace(
        uuid: "ase",
        components: [
          Doc.component(
            extent: Doc.projection(
              Doc.line("51.0 -1.0", "51.0 0.0"),
              Doc.border("urn:uuid:coast"),
              Doc.line("50.0 -1.0", "51.0 -1.0")
            )
          )
        ]
      )
    )
    #expect(problems.isEmpty)
    #expect(
      airspaces.only?.boundary == [
        [
          Location(latitudeDeg: 51, longitudeDeg: -1),
          Location(latitudeDeg: 51, longitudeDeg: 0),
          Location(latitudeDeg: 50.6, longitudeDeg: -0.4),
          Location(latitudeDeg: 50.4, longitudeDeg: -0.6),
          Location(latitudeDeg: 50, longitudeDeg: -1),
          Location(latitudeDeg: 51, longitudeDeg: -1)
        ]
      ]
    )
  }
}
