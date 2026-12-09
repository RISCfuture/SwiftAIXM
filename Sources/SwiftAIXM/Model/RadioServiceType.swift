/// The kind of service a ``RadioService`` provides.
public enum RadioServiceType: String, Sendable, Codable, CaseIterable {

  /// Area control.
  case areaControl = "ACS"

  /// Upper area control.
  case upperAreaControl = "UAC"

  /// Oceanic area control.
  case oceanicAreaControl = "OACS"

  /// Approach control.
  case approach = "APP"

  /// Arrival control (OFMX).
  case arrival = "APP-ARR"

  /// Departure control (OFMX).
  case departure = "APP-DEP"

  /// Aerodrome control tower.
  case tower = "TWR"

  /// Ground: surface movement control.
  case ground = "SMC"

  /// Surface movement services, such as ground, apron, and delivery (OFMX).
  case surface = "SFC"

  /// Clearance delivery (OFMX).
  case delivery = "DEL"

  /// Apron management (OFMX).
  case apron = "APN"

  /// Surface movement guidance and control.
  case surfaceMovementGuidance = "SMGCS"

  /// Taxi control.
  case taxi = "TAXI"

  /// Air traffic advisory service.
  case advisory = "ADVS"

  /// En-route flight advisory service.
  case enRouteFlightAdvisory = "EFAS"

  /// A common traffic advisory frequency.
  case commonTrafficAdvisory = "CTAF"

  /// Aerodrome flight information service.
  case aerodromeFlightInformation = "AFIS"

  /// Flight information service.
  case flightInformation = "FIS"

  /// Automated flight information service (OFMX).
  case automatedFlightInformation = "FISA"

  /// Automatic terminal information service.
  case ATIS

  /// Arrival ATIS (OFMX).
  case arrivalATIS = "ATIS-ARR"

  /// Departure ATIS (OFMX).
  case departureATIS = "ATIS-DEP"

  /// Operational flight information broadcast on VHF.
  case VHFOperationalFlightInformation = "OFIS_VHF"

  /// Operational flight information broadcast on HF.
  case HFOperationalFlightInformation = "OFIS_HF"

  /// An information service.
  case information = "INFO"

  /// Aeronautical information service.
  case aeronauticalInformation = "AIS"

  /// Pre-flight briefing.
  case briefing = "BRIEFING"

  /// NOTAM service.
  case NOTAM

  /// Regional area forecast.
  case areaForecast = "RAF"

  /// Routine aerodrome weather reports.
  case METAR

  /// Significant meteorological information.
  case SIGMET

  /// Transcribed weather broadcast.
  case TWEB

  /// Terminal aerodrome forecasts.
  case TAF

  /// Meteorological information for aircraft in flight.
  case VOLMET

  /// Altimeter setting.
  case altimeterSetting = "ALTIMETER"

  /// Automated surface observing system.
  case ASOS

  /// Automated weather observing system.
  case AWOS

  /// A radio station (OFMX).
  case radio = "RDO"

  /// Radar service (OFMX).
  case radar = "RADAR"

  /// Precision approach radar.
  case precisionApproachRadar = "PAR"

  /// Surveillance radar approach (OFMX).
  case surveillanceRadarApproach = "SRA"

  /// Ground-controlled approach (OFMX).
  case groundControlledApproach = "GCA"

  /// Terminal area surveillance radar (OFMX).
  case terminalAreaRadar = "TAR"

  /// Secondary surveillance radar (OFMX).
  case secondarySurveillanceRadar = "SSR"

  /// Surface movement radar (OFMX).
  case surfaceMovementRadar = "SMR"

  /// Automatic dependent surveillance (OFMX).
  case automaticDependentSurveillance = "ADS"

  /// VHF direction finding (OFMX).
  case VHFDirectionFinding = "VDF"

  /// UHF direction finding (OFMX).
  case UHFDirectionFinding = "UDF"

  /// Doppler VHF direction finding (OFMX).
  case dopplerDirectionFinding = "DVDF"

  /// Flight plan processing.
  case flightPlan = "FPL"

  /// Flight plan validation.
  case flightPlanValidation = "FPLV"

  /// Air traffic flow management.
  case ATFM

  /// Clearance processing.
  case clearance = "CLEARANCE"

  /// Slot scheduling.
  case schedule = "SCHED"

  /// Alerting service.
  case alerting = "ALRS"

  /// Search and rescue.
  case searchAndRescue = "SAR"

  /// A rescue coordination centre.
  case rescueCoordination = "RCC"

  /// Air traffic control (OFMX).
  case airTrafficControl = "ATC"

  /// Air traffic management (OFMX).
  case airTrafficManagement = "ATM"

  /// Air traffic services (OFMX).
  case airTrafficServices = "ATS"

  /// An air route traffic control centre (OFMX).
  case ARTCC

  /// A flight service station (OFMX).
  case flightServiceStation = "FSS"

  /// Aeronautical fixed service (OFMX).
  case aeronauticalFixed = "AFS"

  /// Aeronautical mobile service (OFMX).
  case aeronauticalMobile = "AMS"

  /// Aeronautical mobile satellite service (OFMX).
  case aeronauticalMobileSatellite = "AMSS"

  /// A briefing office (OFMX).
  case briefingOffice = "BOF"

  /// Broadcasting service (OFMX).
  case broadcasting = "BS"

  /// Communications (OFMX).
  case communications = "COM"

  /// Forecasting (OFMX).
  case forecasting = "FCST"

  /// Meteorological service (OFMX).
  case meteorology = "MET"

  /// A NOTAM office (OFMX).
  case NOTAMOffice = "NOF"

  /// Rules of the air and air traffic services (OFMX).
  case rulesOfTheAir = "RAC"

  /// A VOR test facility (OFMX).
  case VORTest = "VOT"

  /// Overflight (OFMX).
  case overflight = "OVERFLT"

  /// Entry (OFMX).
  case entry = "ENTRY"

  /// Exit (OFMX).
  case exit = "EXIT"

  /// A service the data set describes as `OTHER`.
  case other = "OTHER"

  /// OFMX spellings of AIXM 5.1 codes.
  private static let OFMXCodes: [String: Self] = ["OAC": .oceanicAreaControl]

  /// Reads a code as written in an AIXM 5.1 or OFMX data set.
  init?(code: String) {
    guard let value = Self(rawValue: code) ?? Self.OFMXCodes[code] ?? Self(otherCode: code) else {
      return nil
    }
    self = value
  }
}
