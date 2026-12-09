import Foundation

/// The kind of ``Airspace``.
public enum AirspaceType: String, Sendable, Codable, CaseIterable {

  /// A national airspace system.
  case nationalAirspaceSystem = "NAS"

  /// Part of a national airspace system.
  case nationalAirspaceSystemPart = "NAS_P"

  /// A flight information region.
  case FIR

  /// Part of a flight information region.
  case FIRPart = "FIR_P"

  /// An upper flight information region.
  case UIR

  /// Part of an upper flight information region.
  case UIRPart = "UIR_P"

  /// A control area.
  case CTA

  /// Part of a control area.
  case CTAPart = "CTA_P"

  /// An oceanic control area.
  case OCA

  /// Part of an oceanic control area.
  case OCAPart = "OCA_P"

  /// An upper control area.
  case UTA

  /// Part of an upper control area.
  case UTAPart = "UTA_P"

  /// A terminal control area.
  case TMA

  /// Part of a terminal control area.
  case TMAPart = "TMA_P"

  /// A control zone.
  case CTR

  /// Part of a control zone.
  case CTRPart = "CTR_P"

  /// An aerodrome traffic zone.
  case ATZ

  /// Part of an aerodrome traffic zone.
  case ATZPart = "ATZ_P"

  /// A helicopter traffic zone.
  case HTZ

  /// An oceanic transition area.
  case OTA

  /// A control sector.
  case sector = "SECTOR"

  /// A consolidated control sector.
  case consolidatedSector = "SECTOR_C"

  /// A temporary segregated area.
  case TSA

  /// A temporary reserved area.
  case TRA

  /// A cross-border area.
  case CBA

  /// A reduced coordination area.
  case RCA

  /// Regulated airspace not otherwise covered.
  case regulatedAirspace = "RAS"

  /// An airway corridor.
  case airway = "AWY"

  /// A military training route.
  case militaryTrainingRoute = "MTR"

  /// A prohibited area.
  case prohibited = "P"

  /// A restricted area.
  case restricted = "R"

  /// A danger area.
  case danger = "D"

  /// An area of dangerous activity that is not a danger area.
  case dangerousActivity = "D_OTHER"

  /// An air defence identification zone.
  case ADIZ

  /// Airspace for which no flight information region is defined.
  case noFIR = "NO_FIR"

  /// Part of an airspace.
  case part = "PART"

  /// Airspace of a given class.
  case classAirspace = "CLASS"

  /// A political area.
  case political = "POLITICAL"

  /// An alert area.
  case alert = "A"

  /// A warning area.
  case warning = "W"

  /// An area protected from specific air traffic.
  case protected = "PROTECT"

  /// A minimum altitude area.
  case minimumAltitudeArea = "AMA"

  /// An altimeter setting region.
  case altimeterSettingRegion = "ASR"

  /// An advisory area.
  case advisory = "ADV"

  /// An upper advisory area.
  case upperAdvisory = "UADV"

  /// A restricted area managed through airspace management cells (OFMX).
  case manageableRestricted = "R-AMC"

  /// A danger area managed through airspace management cells (OFMX).
  case manageableDanger = "D-AMC"

  /// A transponder mandatory zone (OFMX).
  case TMZ

  /// A radio mandatory zone (OFMX).
  case RMZ

  /// A nature reserve or other area to be overflown with care (OFMX).
  case natureReserve = "NRA"

  /// An area where unmanned aircraft are restricted (OFMX).
  case droneRestriction = "DRA"

  /// A glider flying area (OFMX).
  case gliding = "GLDR"

  /// A hang glider and paraglider flying area (OFMX).
  case hangGliding = "HPGLDR"

  /// An ultralight flying area (OFMX).
  case ultralight = "ULM"

  /// An aerobatics area (OFMX).
  case aerobatics = "ACRO"

  /// A parachuting area (OFMX).
  case parachuting = "PARA"

  /// A model aircraft flying area (OFMX).
  case modelFlying = "MODEL"

  /// A helicopter training area (OFMX).
  case helicopterTraining = "HTA"

  /// A helicopter protection zone (OFMX).
  case helicopterProtection = "HPZ"

  /// A low flying area (OFMX).
  case lowFlying = "LFA"

  /// A flight information zone (OFMX).
  case FIZ

  /// A traffic information zone (OFMX).
  case TIZ

  /// A volcanic ash sector (OFMX).
  case volcanicAshSector = "VAS"

  /// A sector for flights under visual flight rules (OFMX).
  case visualFlightSector = "VFR-SECTOR"

  /// An area open flightmaps codes `AWA`, published around aerodromes (OFMX).
  case AWA

  /// An airspace open flightmaps publishes as a draft (OFMX).
  case draft = "DRAFT"

  /// A kind the data set describes as `OTHER`.
  case other = "OTHER"

  /// AIXM 4.5 and OFMX write the AIXM 5.1 codes with hyphens where AIXM 5.1 has underscores.
  private static let hyphenatedSeparator = "-"
  private static let separator = "_"

  /// Reads a code as written in an AIXM 5.1 or OFMX data set.
  init?(code: String) {
    let underscored = code.replacingOccurrences(of: Self.hyphenatedSeparator, with: Self.separator)
    guard let value = Self(rawValue: code) ?? Self(rawValue: underscored) ?? Self(otherCode: code)
    else { return nil }
    self = value
  }
}
