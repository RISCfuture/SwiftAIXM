# Working with Data Sets

How SwiftAIXM reads each format, resolves time and references, and reports what it can't
read.

## Overview

An ``AIXMDataset`` reads one document. The document's root element decides how it is read,
and ``AIXMDataset/format`` records which way that was:

| Root element | Format | Published by |
|---|---|---|
| `AIXMBasicMessage` | ``AIXMDataset/Format/AIXM51`` | NATS (UK AIP and obstacle data sets), Austro Control and the Swiss FOCA (obstacle data sets), and other ICAO data set providers |
| `OFMX-Snapshot` | ``AIXMDataset/Format/OFMX`` | open flightmaps, one snapshot per region |

Documents are read as a stream: each feature is captured on its own, turned into an
intermediate record, and discarded, and the records are linked into ``Airport``s,
``Obstacle``s, ``Navaid``s, ``DesignatedPoint``s, and ``Airspace``s once the document has been
read. Only the features SwiftAIXM models are kept, so memory use follows the number of
records rather than the size of the file.

### AIXM 5.1 and OFMX

The two formats describe the same things differently.

**AIXM 5.1** is made of features that refer to each other by `xlink:href`. SwiftAIXM reads
these features:

- Aerodromes: `AirportHeliport`, `Runway`, `RunwayDirection`, `RunwayCentrelinePoint`,
  `Glidepath`, and `VisualGlideSlopeIndicator`.
- Obstacles: `VerticalStructure`.
- Navaids: `Navaid`, with its `VOR`, `DME`, `NDB`, `TACAN`, and `Localizer` equipment.
- `DesignatedPoint`.
- Airspace: `Airspace` and the `GeoBorder`s its boundaries follow.
- Radio services: `AirTrafficControlService`, `InformationService`,
  `GroundTrafficControlService`, `AirTrafficManagementService`, and `SearchRescueService`,
  with their `RadioCommunicationChannel`s and providing `Unit`s.
- `OrganisationAuthority`, for the states responsible for aerodromes and navaids.

A reference is either a `urn:uuid:` identifier or a local `#` reference to another feature's
`gml:id`, and references are resolved after the whole message has been read, so features may
appear in any order.

**OFMX** is AIXM 4.5 as open flightmaps writes it. Features identify each other by natural
keys nested in their `…Uid` elements: an aerodrome (`Ahp`) by its code, a runway (`Rwy`) by
its aerodrome and designator, a runway direction (`Rdn`) by its runway and designator, and a
declared distance (`Rdd`) by its runway direction, type, and day period. SwiftAIXM also reads
obstacles (`Obs`), navaids (`Vor`, `Dme`, `Tcn`, `Ndb`), designated points (`Dpn`), airspaces
(`Ase`) with their boundaries (`Abd`), shared extents (`Adg`), and borders (`Gbr`), and radio
services through their units, services, and frequencies (`Uni`, `Ser`, `Fqy`).

### Record Identifiers

Every record's `id` stays the same from one cycle to the next, so records can be matched
across cycles:

- In AIXM 5.1, it is the feature's `gml:identifier` UUID — not its `gml:id`, which only
  identifies the element within one document.
- In OFMX, it is the `mid` attribute of the feature's `…Uid` element, falling back to the
  feature's natural key where a `…Uid` has no `mid`. A VOR/DME or VORTAC takes the `mid` of
  its VOR.

Some properties exist in only one format:

- OFMX gives one position per runway direction, so ``RunwayDirection/end`` is always `nil`,
  and it carries no glide paths, so ``RunwayDirection/glidepath`` is always `nil`.
- OFMX has no localizers and doesn't link navaids to aerodromes or states, so OFMX navaids
  have no ``Navaid/course``, ``Navaid/airportID``, ``Navaid/runwayDirectionID``, or
  ``Navaid/country``.
- OFMX gives a frequency's call sign on the frequency, so ``RadioChannel/callSign`` is set and
  ``RadioService/callSign`` is the first channel's. AIXM 5.1 gives the call sign on the
  service, so ``RadioChannel/callSign`` is always `nil`. OFMX frequencies have no
  ``RadioChannel/channel`` or ``RadioChannel/mode``.
- OFMX airspace hours have no activity or status, so ``AirspaceActivation/activity`` and
  ``AirspaceActivation/status`` are `nil`, and OFMX timesheets can't exclude a period, so
  ``Timesheet/isExcluded`` is always `false`.
- OFMX snapshots don't state the period they are effective for, so
  ``AIXMDataset/effectiveFrom`` and ``AIXMDataset/effectiveUntil`` come only from the cycle
  you read them for.
- OFMX runways are all runways for aeroplanes; helicopter final approach and takeoff areas
  are separate features SwiftAIXM doesn't read. In AIXM 5.1 they are `Runway` features of
  type `FATO`, read with ``Runway/isFixedWing`` set to `false`.
- AIXM 5.1 joins a glide path to a runway direction through the `Navaid` (an ILS) that has
  both the `Glidepath` as equipment and the `RunwayDirection` it serves.

### Time Slices and the Effective Date

Every AIXM 5.1 feature carries one or more time slices, each describing the feature over a
period. The `effectiveDate` you pass when reading a data set picks one slice per feature:

- Only `BASELINE` and `SNAPSHOT` slices are considered. `TEMPDELTA` and `PERMDELTA` slices
  describe changes relative to a baseline and are ignored.
- A slice is in effect when its valid time began on or before the effective date and ends
  after it. A slice with no valid time is always in effect.
- When several slices are in effect, the one with the highest sequence number wins, then the
  one with the highest correction number.
- A feature whose lifetime ended on or before the effective date is dropped.

Time positions are ISO 8601. One written without a time zone, or a date written without a
time, is read as UTC.

OFMX snapshots have no time slices: a snapshot is the data in effect when it was made, and
the effective date has no bearing on how it is read.

When you read a data set for an ``AIRACCycle``, the cycle's effective date is the effective
date unless you pass another. Pass a date in a later cycle to read that cycle's data early.

``AIXMDataset/effectiveFrom`` and ``AIXMDataset/effectiveUntil`` give the period the data set
is effective for. An AIXM 5.1 message states it in its metadata, as the temporal extent of its
data identification; where the message doesn't, or leaves an end indeterminate, the dates
come from the cycle you passed. Without a cycle they are `nil`.

### Thresholds

AIXM 5.1 places runway positions on `RunwayCentrelinePoint` features, distinguished by role:
the point with role `THR` becomes ``RunwayDirection/threshold``, `DISTHR` becomes
``RunwayDirection/displacedThreshold``, and `END` becomes ``RunwayDirection/end``. Each
carries its own elevation.

OFMX gives a single position for each runway direction. It is the displaced threshold when
the threshold is displaced — when the direction has a `DPLM` declared distance greater than
zero — and the threshold otherwise, so the position lands in
``RunwayDirection/displacedThreshold`` or ``RunwayDirection/threshold`` accordingly, and the
other is `nil`. OFMX runway direction positions carry no elevation.

### Declared Distances

``RunwayDirection/declaredDistances`` holds the distances available for the full length of
the direction.

In AIXM 5.1, declared distances are attached to centre-line points, and a data set may attach
them to several points of one direction. SwiftAIXM merges them per distance type:

1. Distances on the threshold point come first, then those on the displaced threshold point.
2. A distance type neither has is taken from the other points — usually points with no role,
   which some data sets use for every declared distance, including those for takeoffs from
   intersections. A distance can also list several scheduled values. Neither an intersection
   distance nor a restricted schedule exceeds the full-length distance, so the longest value
   across those points and their scheduled values is the one reported.

In OFMX, each `Rdd` feature gives one distance for one day period. All-day (`A`) distances
are preferred over daytime (`D`) distances; night-time (`N`) and `OTHER` distances are
ignored. The `DPLM` distance is the threshold displacement,
``DeclaredDistances/thresholdDisplacement``.

### Obstacles

An ``Obstacle`` is made of ``ObstaclePart``s: a single structure has one part, while a group
of structures or a line strung between towers has several. Each part has a footprint, its
``ObstaclePart/geometry``:

- ``ObstacleGeometry/point(_:)`` for a mast, building, or tree.
- ``ObstacleGeometry/line(_:)`` for a cable or a power line, one part per span.
- ``ObstacleGeometry/surface(_:)`` for an area such as a wind farm or a stand of trees, with
  the polygon's boundary.

GML lists coordinates in the axis order of the coordinate reference system named by
`srsName`. `EPSG:4326` lists latitude first, while `OGC:1.3:CRS84`, which the Swiss FOCA data
set uses, lists longitude first. SwiftAIXM reads each in its own order, so every ``Location``
holds latitude and longitude the right way round whichever the data set uses.

A part has two vertical measures. ``ObstaclePart/topElevation`` is the elevation of its
highest point above mean sea level — the elevation of the AIXM 5.1 point, curve, or surface,
or the OFMX `valElev` — and is what obstacle clearance is computed against.
``ObstaclePart/height`` is the part's height above the ground beneath it. Positions in
``ObstaclePart/geometry`` carry no elevation of their own.

A part whose footprint can't be read is left out; an obstacle with no part left is reported
and skipped.

### Navaids

A ``Navaid`` combines the equipment at one site. In AIXM 5.1, a `Navaid` feature refers to its
equipment features, and the navaid takes its frequency from the VOR, localizer, or NDB, its
channel from the DME or TACAN, and its position from the `Navaid` feature or, where that has
none, from its equipment. Navaids of types SwiftAIXM doesn't model, such as marker beacons and
MLS, are left out without a report; only a type in no code list is reported.

In OFMX, each piece of equipment is its own feature. A `Dme` or `Tcn` that names a `Vor` in its
`VorUid` is joined to that VOR as a ``NavaidType/VOR_DME`` or ``NavaidType/VORTAC``. One whose
VOR isn't in the snapshot is read on its own.

### Airspace

An ``Airspace`` has its vertical limits, its activations, and its lateral boundary as one or
more closed rings, ``Airspace/boundary``. The airspace is the union of its rings, and rings
have no holes.

Boundaries are resolved into positions:

- Straight segments keep their positions as given.
- Arcs and circles are drawn on the WGS-84 ellipsoid with a position at least every 2° of turn.
  AIXM 5.1 arcs give their radius and start and end bearings from north, and turn clockwise
  when the end bearing is greater than the start. OFMX arcs (`CWA` clockwise, `CCA`
  counterclockwise) run from their vertex to the next around a centre; an arc vertex on its
  own is a full circle.
- A stretch of boundary that follows a border — an AIXM 5.1 `curveMember` referring to a
  `GeoBorder`, or an OFMX `FNT` vertex naming a `Gbr` — is replaced by the border's own
  positions between the points nearest the positions either side of it, in whichever
  direction the boundary runs.
- An AIXM 5.1 volume that takes its extent from another airspace (`contributorAirspace`) gets
  that airspace's rings, and its limits too when the dependency is `FULL_GEOMETRY`. An OFMX
  class airspace whose `Adg` names an `AseUidSameExtent` gets that airspace's ring.
- AIXM 5.1 volumes joined by `BASE` and `UNION` become one ring each.

A boundary SwiftAIXM can't resolve exactly is never simplified. The airspace is reported and
skipped when its boundary follows a border that isn't in the data set, subtracts or
intersects volumes, has an interior ring, uses a segment type SwiftAIXM doesn't draw, or joins
volumes whose vertical limits differ.

#### Vertical Limits

A ``VerticalLimit`` is measured from the datum its reference names:

| AIXM 5.1 reference | OFMX code | Limit |
|---|---|---|
| `SFC` | `HEI` | ``VerticalLimit/surface`` at 0, otherwise ``VerticalLimit/aboveGroundLevel(_:)`` |
| `MSL` | `ALT` | ``VerticalLimit/aboveMeanSeaLevel(_:)`` |
| `W84` | `W84` | ``VerticalLimit/aboveEllipsoid(_:)`` |
| `STD` | `STD` | ``VerticalLimit/flightLevel(_:)``, in `FL` only |

AIXM 5.1 also writes `GND` for the surface and `UNL` for ``VerticalLimit/unlimited``. A limit
whose unit contradicts its reference, such as a flight level above mean sea level or a
standard-pressure limit in feet, is reported as
``AIXMRecordError/invalidValue(feature:id:field:value:)`` with the reference, value, and unit
as written, and the limit is `nil`.

### Radio Services

An aerodrome's ``Airport/radioServices`` are the services provided to it on a radio channel.
In AIXM 5.1, a service belongs to the aerodromes it names as clients, or otherwise to the
aerodrome of the `Unit` that provides it. In OFMX, a service (`Ser`) belongs to the aerodrome
of its unit (`Uni`), and its channels are the frequencies (`Fqy`) that name it. A service with
no channel is left out.

### Countries

``Airport/country`` comes from the nationality letters of the aerodrome's ICAO location
indicator — `EG` for the United Kingdom, `LJ` for Slovenia — with the territories that share
their state's letters, such as Jersey (`EGJJ`) and the Isle of Man (`EGNS`), told apart by
their full indicator. An AIXM 5.1 aerodrome without an indicator takes the country of the
state organisation responsible for it. An OFMX aerodrome without an ICAO code has no
country.

A ``Navaid`` takes the country of the state authority responsible for its equipment, or else
of the aerodrome it serves; a ``DesignatedPoint`` takes the country of the aerodrome it belongs
to.

### Errors

Problems come in two kinds.

A document that can't be read at all throws ``AIXMError``: the file doesn't exist
(``AIXMError/fileNotFound(_:)``), the XML is malformed or ends early
(``AIXMError/malformedXML(reason:line:)``), or the root element is neither an AIXM 5.1
message nor an OFMX snapshot (``AIXMError/unrecognizedFormat(rootElement:)``).

A problem with a single record is passed to the error callback as an ``AIXMRecordError``,
and reading continues:

- ``AIXMRecordError/missingValue(feature:id:field:)``: a value the record can't do without,
  such as a designator, is missing, and the record is skipped.
- ``AIXMRecordError/invalidValue(feature:id:field:value:)``: a value couldn't be parsed. The
  record is read without it, or skipped if it can't do without it.
- ``AIXMRecordError/unresolvedReference(feature:id:reference:)``: a reference names no
  feature in the message, and the record that depends on it is skipped.

#### Domain-Restricted Data

Coded values — aerodrome types, surface compositions, obstacle types, runway point roles,
declared distance types — are read into enums such as ``AirportType``, ``SurfaceComposition``,
and ``ObstacleType``. AIXM lets every code list carry `OTHER`, optionally followed by text
(`OTHER:MAST`); both read as the enum's `other` case.

A code that is in neither the code list nor this form is *not* mapped to `other`. It is
reported as ``AIXMRecordError/invalidValue(feature:id:field:value:)``, with the code as the
value, and the property is `nil`. A new code in a data set is something your code has never
been written to handle, so SwiftAIXM tells you about it rather than passing it along as if it
were understood. Collect the errors to see what a data set contains that SwiftAIXM doesn't
know about:

```swift
var unknownCodes = Set<String>()
let dataset = try AIXMDataset(url: fileURL) { error in
  if case let AIXMRecordError.invalidValue(feature, _, field, value) = error {
    unknownCodes.insert("\(feature).\(field) = \(value)")
  }
}
```
