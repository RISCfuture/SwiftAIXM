import Foundation

/// An air traffic, information, or other service feature, before its aerodromes and channels
/// are resolved.
struct ServiceRecord {
  let id: String
  let feature: String
  let type: RadioServiceType?
  let callSign: String?
  let clientAirports: [Reference]
  let provider: Reference?
  let channels: [Reference]
}

extension AIXM51Builder {

  // MARK: Consuming

  func consumeService(feature: String, id: String, slice: XMLNode) {
    serviceRecords.append(
      ServiceRecord(
        id: id,
        feature: feature,
        type: code(slice, "type", feature: feature, id: id, parse: RadioServiceType.init(code:)),
        callSign: slice.children("call-sign").lazy
          .compactMap { $0.value("CallsignDetail", "callSign") }.first,
        clientAirports: slice.children("clientAirport").compactMap { reference($0) },
        provider: reference(slice.child("serviceProvider")),
        channels: slice.children("radioCommunication").compactMap { reference($0) }
      )
    )
  }

  func consumeUnit(id: String, slice: XMLNode) {
    if let airport = reference(slice.child("airportLocation")) {
      unitAirportsByID[id] = airport
    }
  }

  func consumeChannel(id: String, slice: XMLNode) {
    guard
      let frequency = frequency(
        slice,
        "frequencyTransmission",
        feature: "RadioCommunicationChannel",
        id: id
      )
    else { return }
    channelsByID[id] = RadioChannel(
      id: id,
      frequency: frequency,
      receptionFrequency: slice.value("frequencyReception") == nil
        ? nil
        : self.frequency(slice, "frequencyReception", feature: "RadioCommunicationChannel", id: id),
      channel: slice.value("channel"),
      mode: code(
        slice,
        "mode",
        feature: "RadioCommunicationChannel",
        id: id,
        parse: CommunicationMode.init(code:)
      ),
      callSign: nil
    )
  }

  // MARK: Linking

  /// The radio services of each aerodrome, by aerodrome identifier: those naming it as a
  /// client, or else provided by a unit located at it. Services with no channel are left out.
  func radioServicesByAirport() -> [String: [RadioService]] {
    var servicesByAirport = [String: [RadioService]]()
    for record in serviceRecords {
      let channels = record.channels.compactMap { reference in
        resolve(reference, from: record.feature, id: record.id).flatMap { channelsByID[$0] }
      }
      guard !channels.isEmpty else { continue }
      let service = RadioService(
        id: record.id,
        type: record.type,
        callSign: record.callSign,
        channels: channels.sorted { $0.frequency < $1.frequency }
      )
      for airportID in airports(of: record) {
        servicesByAirport[airportID, default: []].append(service)
      }
    }
    return servicesByAirport
  }

  private func airports(of service: ServiceRecord) -> [String] {
    let clients = service.clientAirports.compactMap { identifier(of: $0) }
    if !clients.isEmpty { return clients }
    return identifier(of: service.provider)
      .flatMap { unitAirportsByID[$0] }
      .flatMap { identifier(of: $0) }
      .map { [$0] } ?? []
  }

  private func frequency(
    _ slice: XMLNode,
    _ field: String,
    feature: String,
    id: String
  ) -> Measurement<UnitFrequency>? {
    guard let node = slice.child(field), let text = node.value else {
      report(AIXMRecordError.missingValue(feature: feature, id: id, field: field))
      return nil
    }
    guard let frequency = ValueParsing.frequency(text, unit: node.attributes["uom"]) else {
      report(AIXMRecordError.invalidValue(feature: feature, id: id, field: field, value: text))
      return nil
    }
    return frequency
  }
}
