import Foundation

/// One part of an airspace boundary as a data set describes it, before arcs and borders are
/// resolved into positions.
enum BoundaryPiece {

  /// Positions joined by straight lines.
  case positions([Location])

  /// An arc whose start and sweep are given.
  case arc(center: Location, radius: Measurement<UnitLength>, startBearing: Double, sweep: Double)

  /// An arc from the previous position to the start of the next piece.
  case arcToNext(center: Location, clockwise: Bool)

  /// A full circle, which is the whole ring.
  case circle(center: Location, radius: Measurement<UnitLength>)

  /// The stretch of a border between the previous position and the start of the next piece.
  case border(key: String)
}

/// Why a boundary could not be resolved into a ring.
enum BoundaryFailure: Error {

  /// A border the boundary follows is not in the data set.
  case missingBorder(String)

  /// The pieces don't form a ring: a circle alongside other pieces, two pieces in a row that
  /// both depend on their neighbours, or no positions at all.
  case malformed
}

/// Resolves the pieces of a boundary into a closed ring of positions.
struct RingResolver {

  /// The fewest positions a closed ring has: three corners and the first repeated.
  private static let minimumRingPositions = 4

  /// How close, in meters, an arc's end must be to its start for the arc to be a full circle.
  private static let fullCircleTolerance = 1.0

  /// How close an arc's computed end must be to the position next to it, as a share of the
  /// arc's radius, for that position to stand in for it.
  private static let arcEndTolerance = 0.02

  /// How close, in degrees, consecutive positions must be to count as one: about a meter.
  private static let samePositionTolerance = 1e-5

  /// The positions of a border, by the key boundary pieces refer to it by.
  let border: (String) -> [Location]?

  /**
   Where along a border a position falls: the index of the border segment nearest to it, plus
   the fraction of the way along that segment its nearest point lies. Distances are compared in
   degrees, scaled for latitude, which is exact enough over the length of one segment.
   */
  private static func offset(along border: [Location], of location: Location) -> Double {
    guard border.count > 1 else { return 0 }
    let scale = cos(location.latitudeDeg * .pi / 180)
    func planar(_ point: Location) -> (x: Double, y: Double) {
      (
        (point.longitudeDeg - location.longitudeDeg) * scale,
        point.latitudeDeg - location.latitudeDeg
      )
    }
    var best = (distance: Double.infinity, offset: 0.0)
    for index in 0..<(border.count - 1) {
      let (start, end) = (planar(border[index]), planar(border[index + 1]))
      let (dx, dy) = (end.x - start.x, end.y - start.y)
      let lengthSquared = dx * dx + dy * dy
      let fraction =
        lengthSquared == 0 ? 0 : min(1, max(0, -(start.x * dx + start.y * dy) / lengthSquared))
      let (x, y) = (start.x + fraction * dx, start.y + fraction * dy)
      let distance = x * x + y * y
      if distance < best.distance { best = (distance, Double(index) + fraction) }
    }
    return best.offset
  }

  /// Whether an arc's computed end is close enough to a neighbouring position for the position
  /// to stand in for it.
  private static func isNear(
    _ arcEnd: Location,
    _ position: Location,
    radius: Measurement<UnitLength>
  ) -> Bool {
    guard let distance = Geodesy.inverse(from: arcEnd, to: position)?.distance else { return false }
    return distance < radius * arcEndTolerance
  }

  private static func isSame(_ first: Location, _ second: Location) -> Bool {
    abs(first.latitudeDeg - second.latitudeDeg) < samePositionTolerance
      && abs(first.longitudeDeg - second.longitudeDeg) < samePositionTolerance
  }

  /// The ring without consecutive repeated positions, ending where it starts.
  private static func closed(_ ring: [Location]) -> [Location] {
    var ring = ring.reduce(into: [Location]()) { ring, location in
      if ring.last.map({ !isSame($0, location) }) ?? true { ring.append(location) }
    }
    if let first = ring.first, let last = ring.last, isSame(first, last) { ring.removeLast() }
    if let first = ring.first { ring.append(first) }
    return ring
  }

  /// Where a piece starts, for the piece before it that ends there.
  private static func start(of piece: BoundaryPiece) -> Location? {
    switch piece {
      case .positions(let positions): positions.first
      case let .arc(center, radius, startBearing, _):
        Geodesy.destination(from: center, bearing: startBearing, distance: radius)
      case .arcToNext, .circle, .border: nil
    }
  }

  /// Whether a piece needs the positions of its neighbours to be resolved.
  private static func dependsOnNeighbours(_ piece: BoundaryPiece) -> Bool {
    switch piece {
      case .arcToNext, .border: true
      case .positions, .arc, .circle: false
    }
  }

  /// The ring the pieces describe.
  func ring(_ pieces: [BoundaryPiece]) throws(BoundaryFailure) -> [Location] {
    if pieces.count == 1, case let .circle(center, radius) = pieces[0] {
      return Self.closed(Geodesy.circle(center: center, radius: radius))
    }
    // Start from a piece that stands on its own, so every dependent piece has a predecessor.
    guard let first = pieces.firstIndex(where: { !Self.dependsOnNeighbours($0) }) else {
      throw .malformed
    }
    let ordered = Array(pieces[first...] + pieces[..<first])

    var ring = [Location]()
    for (index, piece) in ordered.enumerated() {
      let next = index + 1 < ordered.count ? Self.start(of: ordered[index + 1]) : ring.first
      try append(piece, next: next, to: &ring)
    }
    let closed = Self.closed(ring)
    guard closed.count >= Self.minimumRingPositions else { throw .malformed }
    return closed
  }

  private func append(
    _ piece: BoundaryPiece,
    next: Location?,
    to ring: inout [Location]
  ) throws(BoundaryFailure) {
    switch piece {
      case .positions(let positions):
        ring += positions

      case let .arc(center, radius, startBearing, sweep):
        var positions = Geodesy.arc(
          center: center,
          radius: radius,
          startBearing: startBearing,
          sweep: sweep
        )
        if let previous = ring.last, Self.isNear(positions[0], previous, radius: radius) {
          positions.removeFirst()
        }
        if let next, let last = positions.last, Self.isNear(last, next, radius: radius) {
          positions.removeLast()
        }
        ring += positions

      case let .arcToNext(center, clockwise):
        guard let start = ring.last, let next else { throw .malformed }
        ring += arc(center: center, from: start, to: next, clockwise: clockwise)

      case .circle:
        throw .malformed

      case .border(let key):
        guard let border = border(key), !border.isEmpty else { throw .missingBorder(key) }
        guard let start = ring.last, let next else { throw .malformed }
        ring += stretch(of: border, from: start, to: next)
    }
  }

  /// An arc from one position to another around a centre. Its radius changes evenly from the
  /// start's distance from the centre to the end's, so it meets both even when the data set
  /// puts them at slightly different distances. An arc that ends where it starts is a full
  /// circle.
  private func arc(
    center: Location,
    from start: Location,
    to end: Location,
    clockwise: Bool
  ) -> [Location] {
    guard let toStart = Geodesy.inverse(from: center, to: start),
      let toEnd = Geodesy.inverse(from: center, to: end)
    else { return [start, end] }
    let isFullCircle =
      (Geodesy.inverse(from: start, to: end)?.distance.converted(to: .meters).value ?? 0)
      < Self.fullCircleTolerance
    let sweep =
      isFullCircle
      ? Geodesy.fullCircle * (clockwise ? 1 : -1)
      : Geodesy.sweep(from: toStart.bearing, to: toEnd.bearing, clockwise: clockwise)
    return Geodesy.arc(
      center: center,
      radius: toStart.distance,
      endRadius: toEnd.distance,
      startBearing: toStart.bearing,
      sweep: sweep
    ) + [end]
  }

  /// The vertices of a border that lie between the points on it nearest two positions, in
  /// the direction from the first to the second.
  private func stretch(
    of border: [Location],
    from start: Location,
    to end: Location
  ) -> [Location] {
    let from = Self.offset(along: border, of: start)
    let to = Self.offset(along: border, of: end)
    let (low, high) = (min(from, to), max(from, to))
    let inner = border.indices.filter { Double($0) > low && Double($0) < high }
    let vertices = inner.map { border[$0] }
    return from <= to ? vertices : vertices.reversed()
  }
}
