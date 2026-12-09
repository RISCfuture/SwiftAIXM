import Foundation

/**
 The country an ICAO location indicator belongs to, from its nationality letters (ICAO
 Doc 7910).

 Indicators in Europe, Africa, the Middle East, North America, and Australia are known.
 Territories that share their state's letters but are regions of their own, such as the
 Crown Dependencies under `EG`, are matched by their full indicator first.
 */
enum NationalityLetters {
  private static let indicatorLength = 4

  /// Aerodromes whose region differs from the one their nationality letters name.
  private static let indicators: [String: String] = [
    "EGJJ": "JE", "EGJA": "GG", "EGJB": "GG", "EGNS": "IM", "EGYP": "FK", "EKVG": "FO",
    "ENSB": "SJ", "LXGB": "GI", "LYPG": "ME", "LYTV": "ME", "LYBR": "ME", "LYNK": "ME",
    "FMEE": "RE", "FMEP": "RE", "FMCZ": "YT", "FHAW": "SH", "FHSH": "SH", "LFVP": "PM",
    "LFVM": "PM"
  ]

  private static let twoLetters: [String: String] = [
    // Europe (B, E, L)
    "BG": "GL", "BI": "IS", "BK": "XK",
    "EB": "BE", "ED": "DE", "ET": "DE", "EE": "EE", "EF": "FI", "EG": "GB", "EH": "NL",
    "EI": "IE", "EK": "DK", "EL": "LU", "EN": "NO", "EP": "PL", "ES": "SE", "EV": "LV",
    "EY": "LT",
    "LA": "AL", "LB": "BG", "LC": "CY", "LD": "HR", "LE": "ES", "LF": "FR", "LG": "GR",
    "LH": "HU", "LI": "IT", "LJ": "SI", "LK": "CZ", "LL": "IL", "LM": "MT", "LN": "MC",
    "LO": "AT", "LP": "PT", "LQ": "BA", "LR": "RO", "LS": "CH", "LT": "TR", "LU": "MD",
    "LV": "PS", "LW": "MK", "LX": "GI", "LY": "RS", "LZ": "SK",
    // Africa (D, F, G, H)
    "DA": "DZ", "DB": "BJ", "DF": "BF", "DG": "GH", "DI": "CI", "DN": "NG", "DR": "NE",
    "DT": "TN", "DX": "TG",
    "FA": "ZA", "FB": "BW", "FC": "CG", "FD": "SZ", "FE": "CF", "FG": "GQ", "FI": "MU",
    "FJ": "IO", "FK": "CM", "FL": "ZM", "FM": "MG", "FN": "AO", "FO": "GA", "FP": "ST",
    "FQ": "MZ", "FS": "SC", "FT": "TD", "FV": "ZW", "FW": "MW", "FX": "LS", "FY": "NA",
    "FZ": "CD",
    "GA": "ML", "GB": "GM", "GC": "ES", "GE": "ES", "GF": "SL", "GG": "GW", "GL": "LR",
    "GM": "MA", "GO": "SN", "GQ": "MR", "GS": "EH", "GU": "GN", "GV": "CV",
    "HA": "ET", "HB": "BI", "HC": "SO", "HD": "DJ", "HE": "EG", "HH": "ER", "HJ": "SS",
    "HK": "KE", "HL": "LY", "HR": "RW", "HS": "SD", "HT": "TZ", "HU": "UG",
    // Middle East (O)
    "OA": "AF", "OB": "BH", "OE": "SA", "OI": "IR", "OJ": "JO", "OK": "KW", "OL": "LB",
    "OM": "AE", "OO": "OM", "OP": "PK", "OR": "IQ", "OS": "SY", "OT": "QA", "OY": "YE",
    // North America (P)
    "PA": "US", "PH": "US"
  ]

  private static let oneLetter: [String: String] = ["C": "CA", "K": "US", "Y": "AU"]

  /// The region of the aerodrome or state with the given ICAO location indicator, or its
  /// nationality letters alone, or `nil` if the letters aren't known.
  static func region(of indicator: String?) -> Locale.Region? {
    guard let indicator = indicator?.uppercased(), !indicator.isEmpty,
      indicator.count <= indicatorLength, indicator.allSatisfy(\.isLetter)
    else { return nil }
    let code =
      indicators[indicator] ?? twoLetters[String(indicator.prefix(2))]
      ?? oneLetter[String(indicator.prefix(1))]
    return code.map { Locale.Region($0) }
  }
}
