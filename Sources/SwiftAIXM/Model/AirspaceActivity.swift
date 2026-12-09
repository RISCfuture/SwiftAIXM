/// What an ``Airspace`` is used for while it is active.
public enum AirspaceActivity: String, Sendable, Codable, CaseIterable {

  /// Aerodrome traffic.
  case aerodromeTraffic = "AD_TFC"

  /// Helicopter traffic.
  case helicopterTraffic = "HELI_TFC"

  /// Flight training.
  case training = "TRAINING"

  /// Aerobatics.
  case aerobatics = "AEROBATICS"

  /// An air show.
  case airshow = "AIRSHOW"

  /// Sport flying.
  case sport = "SPORT"

  /// Ultralight flying.
  case ultralight = "ULM"

  /// Gliding.
  case gliding = "GLIDING"

  /// Paragliding.
  case paragliding = "PARAGLIDER"

  /// Hang gliding.
  case hangGliding = "HANGGLIDING"

  /// Parachuting.
  case parachuting = "PARACHUTE"

  /// Dropping from aircraft.
  case airDrop = "AIR_DROP"

  /// Ballooning.
  case ballooning = "BALLOON"

  /// Radiosonde launches.
  case radiosonde = "RADIOSONDE"

  /// Space flight.
  case spaceFlight = "SPACE_FLIGHT"

  /// Unmanned aircraft.
  case unmannedAircraft = "UAV"

  /// Aerial work.
  case aerialWork = "AERIAL_WORK"

  /// Crop dusting.
  case cropDusting = "CROP_DUSTING"

  /// Fire fighting.
  case fireFighting = "FIRE_FIGHTING"

  /// Military operations.
  case militaryOperations = "MILOPS"

  /// Air-to-air refuelling.
  case refuelling = "REFUEL"

  /// Jet climbing.
  case jetClimbing = "JET_CLIMBING"

  /// A military exercise.
  case exercise = "EXERCISE"

  /// Towing.
  case towing = "TOWING"

  /// A naval exercise.
  case navalExercise = "NAVAL_EXER"

  /// Missile firing.
  case missiles = "MISSILES"

  /// Air-to-air or air-to-ground gunnery.
  case airGun = "AIR_GUN"

  /// Artillery firing.
  case artillery = "ARTILLERY"

  /// Shooting from the ground.
  case shooting = "SHOOTING"

  /// Blasting.
  case blasting = "BLASTING"

  /// Water blasting.
  case waterBlasting = "WATER_BLASTING"

  /// Anti-hail rocket firing.
  case antiHailRockets = "ANTI_HAIL"

  /// Bird hazard.
  case birds = "BIRD"

  /// Bird migration.
  case birdMigration = "BIRD_MIGRATION"

  /// Fireworks.
  case fireworks = "FIREWORK"

  /// High-power radio transmission.
  case highPowerRadio = "HI_RADIO"

  /// High-power lights.
  case highPowerLight = "HI_LIGHT"

  /// Lasers.
  case laser = "LASER"

  /// A nature reserve.
  case natureReserve = "NATURE"

  /// Sensitive fauna.
  case fauna = "FAUNA"

  /// Noise abatement.
  case noiseAbatement = "NO_NOISE"

  /// An accident site.
  case accident = "ACCIDENT"

  /// A populated area.
  case population = "POPULATION"

  /// A very important person.
  case VIP

  /// A head of state.
  case VIPPresident = "VIP_PRES"

  /// A deputy head of state.
  case VIPVicePresident = "VIP_VICE"

  /// An oil installation.
  case oil = "OIL"

  /// A gas installation.
  case gas = "GAS"

  /// A refinery.
  case refinery = "REFINERY"

  /// A chemical installation.
  case chemical = "CHEMICAL"

  /// A nuclear installation.
  case nuclear = "NUCLEAR"

  /// Technical activity.
  case technical = "TECHNICAL"

  /// Air traffic services.
  case airTrafficServices = "ATS"

  /// An instrument procedure.
  case procedure = "PROCEDURE"

  /// Aircraft equipment requirements (OFMX).
  case equipment = "EQUIPMENT"

  /// Reduced vertical separation equipment requirements (OFMX).
  case RVSMEquipment = "EQUIPMENT-RVSM"

  /// Area navigation equipment requirements (OFMX).
  case RNAVEquipment = "EQUIPMENT-RNAV"

  /// 8.33 kHz radio equipment requirements (OFMX).
  case radio833Equipment = "EQUIPMENT-833"

  /// Model aircraft (OFMX).
  case modelAircraft = "AIRMODEL"

  /// Winch launching (OFMX).
  case winchLaunching = "WINCH"

  /// An activity the data set describes as `OTHER`.
  case other = "OTHER"

  /// OFMX spellings of AIXM 5.1 codes.
  private static let OFMXCodes: [String: Self] = [
    "TFC-AD": .aerodromeTraffic,
    "TFC-HELI": .helicopterTraffic,
    "TRG": .training,
    "ACROBAT": .aerobatics,
    "GLIDER": .gliding,
    "HANGGLIDER": .hangGliding,
    "DROP": .airDrop,
    "ASCENT": .radiosonde,
    "SPACEFLT": .spaceFlight,
    "WORK": .aerialWork,
    "DUSTING": .cropDusting,
    "FIRE": .fireFighting,
    "JETCLIMB": .jetClimbing,
    "NAVAL": .navalExercise,
    "AIRGUN": .airGun,
    "ARTILERY": .artillery,
    "SHOOT": .shooting,
    "BLAST": .blasting,
    "WATERBLAST": .waterBlasting,
    "ANTIHAIL": .antiHailRockets,
    "BIRD-MGR": .birdMigration,
    "HI-RADIO": .highPowerRadio,
    "HI-LIGHT": .highPowerLight,
    "NO-NOISE": .noiseAbatement,
    "VIP-PRES": .VIPPresident,
    "VIP-VICE": .VIPVicePresident,
    "GAZ": .gas,
    "IND-OIL": .refinery,
    "IND-CHEM": .chemical,
    "IND-NUCLEAR": .nuclear
  ]

  /// Reads a code as written in an AIXM 5.1 or OFMX data set.
  init?(code: String) {
    guard let value = Self(rawValue: code) ?? Self.OFMXCodes[code] ?? Self(otherCode: code) else {
      return nil
    }
    self = value
  }
}
