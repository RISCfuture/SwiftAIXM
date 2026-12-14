# Change Log

## [1.1.1] - 2026-12-13

- An OFMX runway whose aerodrome, or runway direction whose runway, is not in the snapshot is
  reported as `AIXMRecordError.unresolvedReference` instead of being dropped silently

## [1.1.0] - 2026-12-09

Adds navaids, designated points, airspace, and aerodrome radio services; AIRAC cycles; and
the discovery and download of the data sets SwiftAIXM reads.

- `AIRACCycle` finds the cycle containing a date or named by its identifier, gives its
  effective and expiration dates, and steps to the next and previous cycles
- `AIXMSource` names each data set published for every cycle: the NATS UK AIP and obstacle
  data sets, and the open flightmaps snapshot of each `OpenFlightmapsRegion`, with stable
  names and the countries each covers
- `AIXMDownloader` finds a cycle's `AIXMRelease` of a source from its HTTP headers alone —
  its URL, entity tag, last-modified date, and size — choosing the latest NATS correction,
  and downloads it to a file, unpacking NATS archives. Requests are limited to a set number
  at once. A cycle the publisher hasn't published throws
  `AIXMDownloadError.notPublished`
- `AIXMDataset` reads for an `AIRACCycle`, and gives the period it is effective for as
  `effectiveFrom` and `effectiveUntil`: from an AIXM 5.1 message's metadata where it states
  one, otherwise from the cycle. `effectiveDate` still reads another date's data
- `Airport.country`, from the ICAO nationality letters of its location indicator, or in
  AIXM 5.1 the state organisation responsible for it
- `Navaid`s from AIXM 5.1 `Navaid` features and their equipment, and from OFMX `Vor`, `Dme`,
  `Tcn`, and `Ndb` features. A DME or TACAN at a VOR is joined to it as a VOR/DME or
  VORTAC; AIXM 5.1 ILS and localizer navaids carry their localizer frequency, DME channel,
  course, aerodrome, and runway direction
- `DesignatedPoint`s from AIXM 5.1 `DesignatedPoint` and OFMX `Dpn` features, with the
  aerodrome they belong to
- `Airspace`s from AIXM 5.1 `Airspace` and OFMX `Ase` features, with their type, class,
  `VerticalLimit`s, activations, and `OperatingHours`, and their lateral boundary as closed
  rings. Arcs and circles are drawn on the WGS-84 ellipsoid, stretches that follow a
  `GeoBorder` or `Gbr` take the border's positions, and volumes that take their extent from
  another airspace get its rings. A boundary that can't be resolved exactly, and a limit
  whose unit contradicts its reference, are reported rather than simplified or guessed
- `Airport.radioServices`: AIXM 5.1 air traffic, information, and ground services and OFMX
  `Ser` services, with their `RadioChannel`s
- Every record's `id` is stable across cycles: the AIXM 5.1 `gml:identifier` or the OFMX
  `mid`
- Data sets encoded by 1.0 decode, with the new records empty
- `SwiftAIXM_E2E` downloads through `AIXMDownloader` and counts the new record kinds in its
  report

## [1.0.0] - 2026-10-31

Initial release.

Reads aerodromes, runways, runway directions (thresholds, declared distances, glide
paths, visual glide slope indicators), and obstacles from AIXM 5.1 and 5.1.1
`AIXMBasicMessage` documents and from open flightmaps OFMX snapshots, into one model.
Documents are streamed, AIXM 5.1 time slices are resolved for an effective date, and
records that can't be read in full are reported through an error callback.

- `AIXMDataset` detects the format from the root element and throws `AIXMError` for a
  missing file, malformed or truncated XML, or a document that is not a data set
- AIXM 5.1 time slices: the `BASELINE` or `SNAPSHOT` slice in effect on the effective date,
  taking the highest sequence and correction number; features whose lifetime has ended are
  dropped. GML times without a time zone, and dates without a time, are read as UTC
- AIXM 5.1 references, by `urn:uuid:` or local `#` reference, are resolved once the whole
  message is read; a reference that names no feature is reported
- Declared distances are taken from the threshold, then the displaced threshold, then the
  longest value across other centre-line points and scheduled values. OFMX distances prefer
  all-day values to daytime ones
- OFMX places a runway direction's position at its displaced threshold when the threshold
  is displaced, and at the threshold otherwise
- Obstacles have point, line, or surface parts, with each part's top elevation and height.
  Positions are read in their reference system's axis order, so CRS84 (longitude first) and
  EPSG:4326 (latitude first) both read correctly
- Code lists are domain-restricted: `AirportType`, `SurfaceComposition`, and `ObstacleType`
  read `OTHER` and `OTHER:<text>` as `other`, and a code outside the list is reported as
  `AIXMRecordError.invalidValue` rather than accepted. An obstacle's lighting given as
  `OTHER` reads as unknown
- DocC documentation, with articles on getting started and on how each format is read
- `SwiftAIXM_E2E` downloads the live open flightmaps and NATS data sets for an AIRAC
  cycle, or reads local files, and writes a JSON report of record counts and grouped record
  errors that can be compared with an earlier cycle's
