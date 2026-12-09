public import Foundation

/// An air traffic or information service an aerodrome is served by, with the radio channels
/// it is provided on.
public struct RadioService: Sendable, Codable, Hashable, Identifiable {

  /// The record's identifier, the same from one cycle to the next: the AIXM 5.1 service
  /// feature's `gml:identifier` UUID, or the `mid` of the open flightmaps `SerUid`.
  public let id: String

  /// The kind of service.
  public let type: RadioServiceType?

  /// The call sign the service answers to, such as `"GATWICK TOWER"`.
  public let callSign: String?

  /// The channels the service is provided on.
  public let channels: [RadioChannel]

  /// Creates a radio service record.
  public init(
    id: String,
    type: RadioServiceType?,
    callSign: String?,
    channels: [RadioChannel]
  ) {
    self.id = id
    self.type = type
    self.callSign = callSign
    self.channels = channels
  }
}

/// A radio frequency a ``RadioService`` is provided on.
public struct RadioChannel: Sendable, Codable, Hashable, Identifiable {

  /// The record's identifier, the same from one cycle to the next: the AIXM 5.1
  /// `RadioCommunicationChannel` feature's `gml:identifier` UUID, or the `mid` of the open
  /// flightmaps `FqyUid`.
  public let id: String

  /// The frequency the service transmits on.
  public let frequency: Measurement<UnitFrequency>

  /// The frequency the service listens on, where it differs from ``frequency``.
  public let receptionFrequency: Measurement<UnitFrequency>?

  /// The channel as dialled on the radio, such as `"132.005"` for the 8.33 kHz channel on
  /// 132.000 MHz.
  public let channel: String?

  /// The radio band or mode.
  public let mode: CommunicationMode?

  /// The call sign used on this channel, where the data set gives one per channel.
  public let callSign: String?

  /// Creates a radio channel record.
  public init(
    id: String,
    frequency: Measurement<UnitFrequency>,
    receptionFrequency: Measurement<UnitFrequency>?,
    channel: String?,
    mode: CommunicationMode?,
    callSign: String?
  ) {
    self.id = id
    self.frequency = frequency
    self.receptionFrequency = receptionFrequency
    self.channel = channel
    self.mode = mode
    self.callSign = callSign
  }
}

/// The radio band or mode a ``RadioChannel`` uses.
public enum CommunicationMode: String, Sendable, Codable, CaseIterable {

  /// High frequency voice.
  case HF

  /// Very high frequency voice, on 25 kHz channel spacing.
  case VHF

  /// Very high frequency voice, on 8.33 kHz channel spacing.
  case VHF_833

  /// Ultra high frequency voice.
  case UHF

  /// VHF data link mode 1.
  case VDL1

  /// VHF data link mode 2.
  case VDL2

  /// VHF data link mode 4.
  case VDL4

  /// Aeronautical mobile satellite service.
  case AMSS

  /// Automatic dependent surveillance–broadcast.
  case ADS_B

  /// ADS-B over VHF data link.
  case ADS_B_VDL

  /// HF data link.
  case HFDL

  /// A mode the data set describes as `OTHER`.
  case other = "OTHER"

  /// Reads a code as written in an AIXM 5.1 data set.
  init?(code: String) {
    guard let value = Self(rawValue: code) ?? Self(otherCode: code) else { return nil }
    self = value
  }
}
