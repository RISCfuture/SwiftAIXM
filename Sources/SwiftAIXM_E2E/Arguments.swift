public import ArgumentParser
import SwiftAIXM

extension AIRACCycle: ExpressibleByArgument {
  init?(argument: String) {
    switch argument.lowercased() {
      case "effective": self = .current
      case "next": self = Self.current.next
      default: self.init(identifier: argument)
    }
  }
}

extension AIXMSource {

  /// Whether the source is selected by a `--source` filter: its name, or the part of its name
  /// before the slash.
  func matches(_ filter: String) -> Bool {
    name == filter || name.hasPrefix("\(filter)/")
  }

  /// The name the source's data set is saved under for the given cycle.
  func filename(cycle: AIRACCycle) -> String {
    switch self {
      case .openFlightmaps(let region): "ofmx_\(region.rawValue).ofmx"
      case .UKAIP: "EG_AIP_DS_FULL_\(cycle.compactEffectiveDate).xml"
      case .UKObstacles: "EG_OBS_DS_AREA1_FULL_\(cycle.compactEffectiveDate).xml"
    }
  }
}
