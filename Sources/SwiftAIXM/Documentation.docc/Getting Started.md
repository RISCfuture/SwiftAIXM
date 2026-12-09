# Getting Started

Find, download, and read a data set, and work with what it holds.

## Overview

Add SwiftAIXM to your package's dependencies:

```swift
dependencies: [
  .package(url: "https://github.com/RISCfuture/SwiftAIXM", from: "1.1.0")
]
```

and to the dependencies of the target that uses it:

```swift
.target(name: "YourTarget", dependencies: ["SwiftAIXM"])
```

### Reading a Data Set

Create an ``AIXMDataset`` from a file or from data in memory. SwiftAIXM recognizes the format
from the document's root element, so the same call reads an AIXM 5.1 message and an open
flightmaps OFMX snapshot:

```swift
import SwiftAIXM

let dataset = try AIXMDataset(url: URL(filePath: "EG_AIP_DS_FULL_20261029.xml"))
print(dataset.format)  // AIXM51
```

AIXM 5.1 data sets describe how each feature changes over time. Pass the AIRAC cycle the
data set was published for, and SwiftAIXM reads the data in effect when the cycle starts:

```swift
let cycle = AIRACCycle(identifier: "2612")!
let dataset = try AIXMDataset(url: fileURL, cycle: cycle)
print(dataset.effectiveFrom, dataset.effectiveUntil)
```

Pass an `effectiveDate` as well to read the data in effect on another date.

A document that can't be read at all throws ``AIXMError``. A record that can't be read in full
is passed to the error callback and skipped, or read without the value at fault; reading
continues either way:

```swift
var problems = [any Error]()
let dataset = try AIXMDataset(url: fileURL, cycle: cycle) { problems.append($0) }
```

See <doc:Working-with-Data-Sets> for how each format is read and what the errors mean.

### Finding and Downloading Data Sets

An ``AIXMSource`` names a data set published for every cycle: the NATS UK AIP and obstacle
data sets, and the open flightmaps snapshot of each ``OpenFlightmapsRegion``. An
``AIXMDownloader`` finds a cycle's release of a source from its HTTP headers alone, so you can
tell whether it has changed before downloading it:

```swift
let downloader = AIXMDownloader()
do {
  let release = try await downloader.release(of: .UKAIP, for: .current.next)
  if release.entityTag != storedTag || release.lastModified != storedDate {
    try await downloader.download(release, to: fileURL)
  }
} catch .notPublished {
  // NATS hasn't published the next cycle yet.
}
```

``AIXMDownloader/download(_:to:)`` unpacks the NATS archives, so the file is always the XML
document, ready to read. A downloader limits how many requests it makes at once; share one
across your tasks.

### Aerodromes and Runways

``AIXMDataset/airports`` holds each aerodrome with its ``Runway``s, and each runway with a
``RunwayDirection`` for each end it can be used from:

```swift
guard let southend = dataset.airports.first(where: { $0.ICAOIdentifier == "EGMC" }) else {
  return
}
for runway in southend.runways where runway.isFixedWing {
  for direction in runway.directions {
    let distances = direction.declaredDistances
    print(direction.designator, distances.TORA ?? "–", distances.LDA ?? "–")
  }
}
```

Lengths, elevations, and angles are `Measurement`s, so convert them to the unit you need:

```swift
if let lda = direction.declaredDistances.LDA {
  print(lda.converted(to: .feet).formatted())
}
```

### Obstacles

``AIXMDataset/obstacles`` holds each ``Obstacle`` with one or more ``ObstaclePart``s. A part's
``ObstaclePart/geometry`` is a point, a line, or a surface, and its
``ObstaclePart/topElevation`` is the elevation of its highest point above mean sea level:

```swift
let tallest = dataset.obstacles
  .flatMap(\.parts)
  .compactMap(\.topElevation)
  .max()
```

### Navaids, Points, and Airspace

``AIXMDataset/navaids`` holds each VOR, DME, NDB, TACAN, their combinations, and in AIXM 5.1
the localizers of instrument landing systems. ``AIXMDataset/designatedPoints`` holds
waypoints and visual reporting points, and ``AIXMDataset/airspaces`` holds each airspace with
its limits and its boundary as closed rings of positions:

```swift
for airspace in dataset.airspaces where airspace.type == .CTR {
  print(airspace.name ?? "–", airspace.lowerLimit ?? .surface, airspace.upperLimit ?? .unlimited)
  for ring in airspace.boundary {
    print("  \(ring.count) positions")
  }
}
```

An aerodrome's ``Airport/radioServices`` list its tower, ATIS, and other services with their
frequencies:

```swift
for service in southend.radioServices {
  print(service.callSign ?? "–", service.channels.map(\.frequency))
}
```

### Storing What You Read

Every model type is `Codable`. Large data sets take a moment to read, so you may want to read
one once, keep the records you need, and store them:

```swift
let paved = dataset.airports.filter { airport in
  airport.runways.contains { $0.composition?.isPaved == true }
}
let data = try JSONEncoder().encode(paved)
```
