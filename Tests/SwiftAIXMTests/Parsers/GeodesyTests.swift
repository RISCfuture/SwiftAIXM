import Foundation
import Testing

@testable import SwiftAIXM

@Suite
struct `Geodesics` {
  /// Vincenty's own worked example, from Flinders Peak to Buninyong.
  private static let flindersPeak = Location(
    latitudeDeg: -37.951_033_42,
    longitudeDeg: 144.424_867_89
  )
  private static let buninyong = Location(latitudeDeg: -37.652_821_14, longitudeDeg: 143.926_495_53)
  private static let distance = 54_972.271
  private static let bearing = 306.0 + 52.0 / 60 + 5.37 / 3600

  @Test
  func `finds the distance and bearing between two positions`() throws {
    let inverse = try #require(Geodesy.inverse(from: Self.flindersPeak, to: Self.buninyong))
    #expect(abs(inverse.distance.converted(to: .meters).value - Self.distance) < 0.001)
    #expect(abs(inverse.bearing - Self.bearing) < 1e-5)
  }

  @Test
  func `finds the position a distance away on a bearing`() {
    let destination = Geodesy.destination(
      from: Self.flindersPeak,
      bearing: Self.bearing,
      distance: Measurement(value: Self.distance, unit: .meters)
    )
    #expect(abs(destination.latitudeDeg - Self.buninyong.latitudeDeg) < 1e-8)
    #expect(abs(destination.longitudeDeg - Self.buninyong.longitudeDeg) < 1e-8)
  }
}

@Suite
struct `ICAO nationality letters` {
  @Test(arguments: [
    ("EGLL", "GB"), ("EGJJ", "JE"), ("EGNS", "IM"), ("EBBR", "BE"), ("ELLX", "LU"),
    ("LJLJ", "SI"), ("FAOR", "ZA"), ("KJFK", "US"), ("CYYZ", "CA"), ("YSSY", "AU")
  ])
  func `names the country of a location indicator`(indicator: String, region: String) {
    #expect(NationalityLetters.region(of: indicator) == Locale.Region(region))
  }

  @Test(arguments: ["ZBAA", "", "EG-1", "EGLLX"])
  func `names no country for letters it does not know`(indicator: String) {
    #expect(NationalityLetters.region(of: indicator) == nil)
  }
}
