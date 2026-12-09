import Foundation

/// Geodesics on the WGS-84 ellipsoid, solved with Vincenty's formulae, and the shapes airspace
/// boundaries are drawn with.
enum Geodesy {
  private static let semiMajorAxis = 6_378_137.0
  private static let flattening = 1 / 298.257_223_563
  private static let semiMinorAxis = semiMajorAxis * (1 - flattening)
  private static let convergence = 1e-12
  private static let maximumIterations = 200
  static let fullCircle = 360.0

  /// The most an arc's direction may turn between consecutive positions, in degrees.
  private static let arcStep = 2.0

  /// Vincenty's series coefficients.
  private static let A1 = 4096.0, A2 = -768.0, A3 = 320.0, A4 = -175.0, A5 = 16_384.0
  private static let B1 = 256.0, B2 = -128.0, B3 = 74.0, B4 = -47.0, B5 = 1024.0
  private static let C1 = 16.0, C2 = 4.0, C3 = 3.0

  private static func radians(_ degrees: Double) -> Double { degrees * .pi / 180 }
  private static func degrees(_ radians: Double) -> Double { radians * 180 / .pi }

  private static func coefficients(_ uSquared: Double) -> (A: Double, B: Double) {
    let A = 1 + uSquared / A5 * (A1 + uSquared * (A2 + uSquared * (A3 + A4 * uSquared)))
    let B = uSquared / B5 * (B1 + uSquared * (B2 + uSquared * (B3 + B4 * uSquared)))
    return (A, B)
  }

  private static func deltaSigma(
    B: Double,
    sinSigma: Double,
    cosSigma: Double,
    cos2SigmaM: Double
  ) -> Double {
    let cos2SigmaMSquared = cos2SigmaM * cos2SigmaM
    return B * sinSigma
      * (cos2SigmaM + B / 4
        * (cosSigma * (-1 + 2 * cos2SigmaMSquared) - B / 6 * cos2SigmaM
          * (-3 + 4 * sinSigma * sinSigma) * (-3 + 4 * cos2SigmaMSquared)))
  }

  private static func C(_ cosSquaredAlpha: Double) -> Double {
    flattening / C1 * cosSquaredAlpha * (C2 + flattening * (C2 - C3 * cosSquaredAlpha))
  }

  /// The position reached by travelling a distance along a geodesic, starting on an initial
  /// bearing (Vincenty's direct formula).
  static func destination(
    from start: Location,
    bearing: Double,
    distance: Measurement<UnitLength>
  ) -> Location {
    let meters = distance.converted(to: .meters).value
    let alpha1 = radians(bearing)
    let (sinAlpha1, cosAlpha1) = (sin(alpha1), cos(alpha1))
    let tanU1 = (1 - flattening) * tan(radians(start.latitudeDeg))
    let cosU1 = 1 / sqrt(1 + tanU1 * tanU1)
    let sinU1 = tanU1 * cosU1
    let sigma1 = atan2(tanU1, cosAlpha1)
    let sinAlpha = cosU1 * sinAlpha1
    let cosSquaredAlpha = 1 - sinAlpha * sinAlpha
    let uSquared =
      cosSquaredAlpha * (semiMajorAxis * semiMajorAxis - semiMinorAxis * semiMinorAxis)
      / (semiMinorAxis * semiMinorAxis)
    let (A, B) = coefficients(uSquared)

    var sigma = meters / (semiMinorAxis * A)
    var (sinSigma, cosSigma, cos2SigmaM) = (0.0, 0.0, 0.0)
    for _ in 0..<maximumIterations {
      cos2SigmaM = cos(2 * sigma1 + sigma)
      (sinSigma, cosSigma) = (sin(sigma), cos(sigma))
      let next =
        meters / (semiMinorAxis * A)
        + deltaSigma(B: B, sinSigma: sinSigma, cosSigma: cosSigma, cos2SigmaM: cos2SigmaM)
      defer { sigma = next }
      if abs(next - sigma) < convergence { break }
    }
    (sinSigma, cosSigma) = (sin(sigma), cos(sigma))
    cos2SigmaM = cos(2 * sigma1 + sigma)

    let x = sinU1 * sinSigma - cosU1 * cosSigma * cosAlpha1
    let latitude = atan2(
      sinU1 * cosSigma + cosU1 * sinSigma * cosAlpha1,
      (1 - flattening) * sqrt(sinAlpha * sinAlpha + x * x)
    )
    let lambda = atan2(sinSigma * sinAlpha1, cosU1 * cosSigma - sinU1 * sinSigma * cosAlpha1)
    let c = C(cosSquaredAlpha)
    let L =
      lambda - (1 - c) * flattening * sinAlpha
      * (sigma + c * sinSigma * (cos2SigmaM + c * cosSigma * (-1 + 2 * cos2SigmaM * cos2SigmaM)))
    return Location(
      latitudeDeg: degrees(latitude),
      longitudeDeg: normalizedLongitude(start.longitudeDeg + degrees(L))
    )
  }

  /// The distance between two positions along a geodesic and the bearing it starts on
  /// (Vincenty's inverse formula), or `nil` for nearly antipodal positions, where the formula
  /// doesn't converge.
  static func inverse(
    from start: Location,
    to end: Location
  ) -> (distance: Measurement<UnitLength>, bearing: Double)? {
    let L = radians(end.longitudeDeg - start.longitudeDeg)
    let U1 = atan((1 - flattening) * tan(radians(start.latitudeDeg)))
    let U2 = atan((1 - flattening) * tan(radians(end.latitudeDeg)))
    let (sinU1, cosU1, sinU2, cosU2) = (sin(U1), cos(U1), sin(U2), cos(U2))

    var lambda = L
    var (sinSigma, cosSigma, sigma, cosSquaredAlpha, cos2SigmaM) = (0.0, 1.0, 0.0, 1.0, 0.0)
    var converged = false
    for _ in 0..<maximumIterations {
      let (sinLambda, cosLambda) = (sin(lambda), cos(lambda))
      sinSigma = sqrt(
        pow(cosU2 * sinLambda, 2) + pow(cosU1 * sinU2 - sinU1 * cosU2 * cosLambda, 2)
      )
      guard sinSigma > 0 else {
        return (Measurement(value: 0, unit: .meters), 0)
      }
      cosSigma = sinU1 * sinU2 + cosU1 * cosU2 * cosLambda
      sigma = atan2(sinSigma, cosSigma)
      let sinAlpha = cosU1 * cosU2 * sinLambda / sinSigma
      cosSquaredAlpha = 1 - sinAlpha * sinAlpha
      cos2SigmaM = cosSquaredAlpha == 0 ? 0 : cosSigma - 2 * sinU1 * sinU2 / cosSquaredAlpha
      let c = C(cosSquaredAlpha)
      let previous = lambda
      lambda =
        L + (1 - c) * flattening * sinAlpha
        * (sigma + c * sinSigma * (cos2SigmaM + c * cosSigma * (-1 + 2 * cos2SigmaM * cos2SigmaM)))
      if abs(lambda - previous) < convergence {
        converged = true
        break
      }
    }
    guard converged else { return nil }

    let uSquared =
      cosSquaredAlpha * (semiMajorAxis * semiMajorAxis - semiMinorAxis * semiMinorAxis)
      / (semiMinorAxis * semiMinorAxis)
    let (A, B) = coefficients(uSquared)
    let meters =
      semiMinorAxis * A
      * (sigma - deltaSigma(B: B, sinSigma: sinSigma, cosSigma: cosSigma, cos2SigmaM: cos2SigmaM))
    let bearing = atan2(cosU2 * sin(lambda), cosU1 * sinU2 - sinU1 * cosU2 * cos(lambda))
    return (Measurement(value: meters, unit: .meters), normalizedBearing(degrees(bearing)))
  }

  /**
   The positions of an arc around a centre, from one bearing to another.

   - Parameters:
     - center: The arc's centre.
     - radius: The arc's radius at its start.
     - endRadius: The arc's radius at its end, approached evenly along the arc. Defaults to
       `radius`.
     - startBearing: The bearing from the centre to the arc's start.
     - sweep: How far the arc turns, in degrees: positive clockwise, negative
       counterclockwise.
   */
  static func arc(
    center: Location,
    radius: Measurement<UnitLength>,
    endRadius: Measurement<UnitLength>? = nil,
    startBearing: Double,
    sweep: Double
  ) -> [Location] {
    let steps = max(1, Int((abs(sweep) / arcStep).rounded(.up)))
    let endRadius = endRadius ?? radius
    return (0...steps).map { step in
      let fraction = Double(step) / Double(steps)
      return destination(
        from: center,
        bearing: startBearing + sweep * fraction,
        distance: radius + (endRadius - radius) * fraction
      )
    }
  }

  /// A closed ring of positions around a centre.
  static func circle(center: Location, radius: Measurement<UnitLength>) -> [Location] {
    arc(center: center, radius: radius, startBearing: 0, sweep: fullCircle)
  }

  /// The sweep from one bearing to another, turning clockwise or counterclockwise.
  static func sweep(from start: Double, to end: Double, clockwise: Bool) -> Double {
    let clockwiseSweep = (end - start).truncatingRemainder(dividingBy: fullCircle)
    let positive = clockwiseSweep < 0 ? clockwiseSweep + fullCircle : clockwiseSweep
    return clockwise ? positive : positive - fullCircle
  }

  private static func normalizedLongitude(_ longitude: Double) -> Double {
    let half = fullCircle / 2
    var value = (longitude + half).truncatingRemainder(dividingBy: fullCircle)
    if value < 0 { value += fullCircle }
    return value - half
  }

  private static func normalizedBearing(_ bearing: Double) -> Double {
    let value = bearing.truncatingRemainder(dividingBy: fullCircle)
    return value < 0 ? value + fullCircle : value
  }
}
