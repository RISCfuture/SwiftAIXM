import Foundation
import Testing

@testable import SwiftAIXM

@Suite
struct `AIXM 5.1 navaids, airspace, and radio services` {
  private static let cycle = AIRACCycle(identifier: "2612")!

  private let dataset: AIXMDataset

  private var southend: Airport {
    get throws { try #require(dataset.airports.first { $0.designator == "EGMC" }) }
  }

  init() throws {
    var errors = [any Error]()
    dataset = try AIXMDataset(url: Fixtures.url(Fixtures.aerodrome), cycle: Self.cycle) {
      errors.append($0)
    }
    #expect(errors.isEmpty)
  }

  private func airspace(_ designator: String) throws -> Airspace {
    try #require(dataset.airspaces.first { $0.designator == designator })
  }

  @Test
  func `takes effectivity from the message and the cycle`() throws {
    #expect(dataset.effectiveFrom == Self.cycle.effectiveDate)
    #expect(dataset.effectiveUntil == Self.cycle.expirationDate)

    let withoutCycle = try AIXMDataset(url: Fixtures.url(Fixtures.aerodrome))
    #expect(withoutCycle.effectiveFrom == Self.cycle.effectiveDate)
    #expect(withoutCycle.effectiveUntil == nil)
  }

  @Test
  func `joins an ILS to its equipment and the runway direction it serves`() throws {
    let ILS = try #require(dataset.navaids.first { $0.identifier == "IND" })
    #expect(ILS.type == .ILS_DME)
    #expect(ILS.name == "SOUTHEND")
    #expect(ILS.location == Location(latitudeDeg: 51.564401972, longitudeDeg: 0.679942639))
    #expect(ILS.frequency == Measurement(value: 111.35, unit: .megahertz))
    #expect(ILS.DMEChannel == DMEChannel(number: 50, band: .Y))
    #expect(ILS.country == Locale.Region("GB"))
    #expect(ILS.runwayDirectionID == "756c1b31-7eb6-40c8-93c7-be134ee69300")
    #expect(ILS.airportID == (try southend.id))
  }

  @Test
  func `reads the aerodrome's country and its radio services`() throws {
    let southend = try southend
    #expect(southend.country == Locale.Region("GB"))
    let tower = try #require(southend.radioServices.first { $0.type == .tower })
    #expect(tower.callSign == "SOUTHEND TOWER")
    let channel = try #require(tower.channels.only)
    #expect(channel.frequency == Measurement(value: 127.73, unit: .megahertz))
    #expect(channel.channel == "127.730")
    #expect(channel.mode == .VHF_833)
    #expect(southend.radioServices.map(\.type) == [.tower, .ATIS])
  }

  @Test
  func `reads a designated point and the aerodrome it belongs to`() throws {
    let point = try #require(dataset.designatedPoints.only)
    #expect(point.identifier == "SODVU")
    #expect(point.type == .ICAO)
    #expect(point.location == Location(latitudeDeg: 51.5876333, longitudeDeg: 0.5796667))
    #expect(point.airportID == "03cbf5d9-44c1-46e4-b4a3-0db12dbd4e36")
  }

  @Test
  func `draws a circle around its centre at its radius`() throws {
    let ATZ = try airspace("EGMC001")
    #expect(ATZ.type == .regulatedAirspace)
    #expect(ATZ.airspaceClass == .D)
    #expect(ATZ.lowerLimit == .surface)
    #expect(ATZ.upperLimit == .aboveMeanSeaLevel(Measurement(value: 2058, unit: .feet)))
    #expect(ATZ.activations.map(\.activity) == [.aerodromeTraffic])

    let ring = try #require(ATZ.boundary.only)
    #expect(ring.first == ring.last)
    let center = Location(latitudeDeg: 51.57028, longitudeDeg: 0.69333)
    for position in ring {
      let distance = try #require(Geodesy.inverse(from: center, to: position)).distance
      #expect(abs(distance.converted(to: .nauticalMiles).value - 2.5) < 0.01)
    }
  }

  @Test
  func `follows a border between the points either side of it`() throws {
    let ring = try #require(airspace("EGD401").boundary.only)
    let river = [
      Location(latitudeDeg: 54.2453583, longitudeDeg: -5.8255056),
      Location(latitudeDeg: 54.2466889, longitudeDeg: -5.8250583),
      Location(latitudeDeg: 54.2502139, longitudeDeg: -5.8287417),
      Location(latitudeDeg: 54.2552056, longitudeDeg: -5.8353861)
    ]
    #expect(Array(ring[4..<8]) == river)
    #expect(ring.count == 11)
  }

  @Test
  func `takes a contributing airspace's extent with its own limits`() throws {
    let UIR = try airspace("EGPX002")
    let FIR = try airspace("EGPX001")
    #expect(UIR.boundary == FIR.boundary)
    #expect(UIR.upperLimit == .flightLevel(660))
    #expect(UIR.lowerLimit == .flightLevel(245))
  }

  @Test
  func `reads activation hours from sunrise to sunset`() throws {
    let activation = try #require(airspace("EGVHANG007").activations.only)
    #expect(activation.activity == .hangGliding)
    #expect(activation.status == .active)
    guard case .timetable(let timesheets) = activation.hours else {
      Issue.record("Expected a timetable, not \(String(describing: activation.hours))")
      return
    }
    let timesheet = try #require(timesheets.only)
    #expect(timesheet.startEvent == .sunrise)
    #expect(timesheet.endEvent == .sunset)
    #expect(!timesheet.isExcluded)
  }
}
