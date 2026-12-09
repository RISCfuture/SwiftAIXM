import Foundation
import Testing

@testable import SwiftAIXM

@Suite
struct `OFMX airspace and navaid records` {
  private typealias Doc = OFMXDocument

  private static let square = Doc.boundary(
    type: "TMA",
    id: "SQUARE",
    Doc.vertex("GRC", "51.00000000N", "001.00000000W"),
    Doc.vertex("GRC", "51.00000000N", "000.00000000E"),
    Doc.vertex("GRC", "50.00000000N", "000.00000000E"),
    Doc.vertex("GRC", "50.00000000N", "001.00000000W")
  )

  private static func read(_ features: String...) throws -> (AIXMDataset, [RecordProblem]) {
    try Fixtures.dataset(document: Doc.snapshot(features: features))
  }

  @Test
  func `gives a class airspace the extent of the airspace it shares`() throws {
    let (dataset, problems) = try Self.read(
      Doc.airspace(type: "TMA", id: "SQUARE"),
      Self.square,
      Doc.airspace(type: "CLASS", id: "SQUARE_D", Doc.value("codeClass", "D")),
      """
      <Adg><AdgUid \
      mid="adg">\(Doc.airspaceUID(type: "CLASS", id: "SQUARE_D"))</AdgUid>\(Doc.airspaceUID("AseUidSameExtent", type: "TMA", id: "SQUARE"))</Adg>
      """
    )
    #expect(problems.isEmpty)
    let byType = Dictionary(uniqueKeysWithValues: dataset.airspaces.map { ($0.type, $0) })
    let classD = try #require(byType[.classAirspace])
    #expect(classD.airspaceClass == .D)
    #expect(classD.boundary == byType[.TMA]?.boundary)
    #expect(classD.boundary.only?.count == 5)
  }

  @Test
  func `follows a border from either end`() throws {
    let border = Doc.border(
      "COAST",
      ("49.90000000N", "001.00000000W"),
      ("50.40000000N", "000.60000000W"),
      ("50.60000000N", "000.40000000W"),
      ("51.10000000N", "000.00000000E")
    )
    let (dataset, problems) = try Self.read(
      border,
      Doc.airspace(type: "D", id: "COASTAL"),
      Doc.boundary(
        type: "D",
        id: "COASTAL",
        Doc.vertex("GRC", "51.00000000N", "001.00000000W"),
        Doc.vertex(
          "FNT",
          "51.00000000N",
          "000.00000000E",
          #"<GbrUid mid="gbr-COAST"><txtName>COAST</txtName></GbrUid>"#
        ),
        Doc.vertex("GRC", "50.00000000N", "001.00000000W")
      )
    )
    #expect(problems.isEmpty)
    #expect(
      dataset.airspaces.only?.boundary.only?.dropFirst(2).prefix(2) == [
        Location(latitudeDeg: 50.6, longitudeDeg: -0.4),
        Location(latitudeDeg: 50.4, longitudeDeg: -0.6)
      ]
    )
  }

  @Test
  func `draws a lone arc vertex as a circle`() throws {
    let (dataset, problems) = try Self.read(
      Doc.airspace(type: "CTR", id: "CIRCLE"),
      Doc.boundary(
        type: "CTR",
        id: "CIRCLE",
        Doc.vertex(
          "CWA",
          "51.10000000N",
          "000.00000000E",
          "<geoLatArc>51.00000000N</geoLatArc><geoLongArc>000.00000000E</geoLongArc>"
        )
      )
    )
    #expect(problems.isEmpty)
    let ring = try #require(dataset.airspaces.only?.boundary.only)
    #expect(ring.count == 181)
    let center = Location(latitudeDeg: 51, longitudeDeg: 0)
    let radius = try #require(Geodesy.inverse(from: center, to: ring[0])).distance
    for position in ring {
      let distance = try #require(Geodesy.inverse(from: center, to: position)).distance
      #expect(abs(distance.converted(to: .meters).value - radius.converted(to: .meters).value) < 1)
    }
  }

  @Test
  func `reads a timetable and remarks`() throws {
    let (dataset, problems) = try Self.read(
      Doc.airspace(
        type: "TMA",
        id: "SQUARE",
        """
        <Att><codeWorkHr>TIMSH</codeWorkHr><Timsh><codeTimeRef>UTCW</codeTimeRef><dateValidWef>01-04</dateValidWef><dateValidTil>31-10</dateValidTil><codeDay>WD</codeDay><codeDayTil>FRI</codeDayTil><timeWef>08:00</timeWef><timeTil>24:00</timeTil></Timsh><txtRmkWorkHr>Summer \
        only.</txtRmkWorkHr></Att>
        """
      ),
      Self.square
    )
    #expect(problems.isEmpty)
    let activation = try #require(dataset.airspaces.only?.activations.only)
    #expect(activation.remarks == "Summer only.")
    #expect(
      activation.hours
        == .timetable([
          Timesheet(
            UTCOffsetHours: 0,
            followsSummerTime: true,
            startDate: DateComponents(month: 4, day: 1),
            endDate: DateComponents(month: 10, day: 31),
            day: .workingDay,
            endDay: .friday,
            startTime: DateComponents(hour: 8, minute: 0),
            startEvent: nil,
            endTime: DateComponents(hour: 24, minute: 0),
            endEvent: nil,
            isExcluded: false
          )
        ])
    )
  }

  @Test
  func `reports a flight level measured in feet and keeps the airspace`() throws {
    let (dataset, problems) = try Self.read(
      Doc.airspace(
        type: "TMA",
        id: "SQUARE",
        Doc.value("codeDistVerUpper", "STD"),
        Doc.value("valDistVerUpper", "95"),
        Doc.value("uomDistVerUpper", "FT")
      ),
      Self.square
    )
    #expect(
      problems == [
        .invalid(feature: "Ase", id: "ase-SQUARE", field: "valDistVerUpper", value: "STD 95 FT")
      ]
    )
    #expect(dataset.airspaces.only?.upperLimit == nil)
  }

  @Test
  func `joins a TACAN to its VOR and keeps a DME whose VOR is missing`() throws {
    let (dataset, problems) = try Self.read(
      Doc.navaid("Vor", id: "ABC", latitude: "51.00000000N", longitude: "001.00000000E"),
      Doc.navaid(
        "Tcn",
        id: "ABC",
        latitude: "51.00000000N",
        longitude: "001.00000000E",
        Doc.VORUID(id: "ABC", latitude: "51.00000000N", longitude: "001.00000000E"),
        Doc.value("codeChannel", "112X")
      ),
      Doc.navaid(
        "Dme",
        id: "XYZ",
        latitude: "52.00000000N",
        longitude: "001.00000000E",
        Doc.VORUID(id: "XYZ", latitude: "52.00000000N", longitude: "001.00000000E"),
        Doc.value("codeChannel", "40Y")
      )
    )
    #expect(problems.isEmpty)
    #expect(dataset.navaids.map(\.type) == [.VORTAC, .DME])
    #expect(
      dataset.navaids.map(\.DMEChannel) == [
        DMEChannel(number: 112, band: .X), DMEChannel(number: 40, band: .Y)
      ]
    )
  }
}
