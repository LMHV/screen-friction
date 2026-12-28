import CoreGraphics
import Foundation

public enum BreathingAnimationStyle: String, Codable, CaseIterable, Identifiable, Equatable, Sendable {
    case hoberman
    case fluid
    case fibonacci
    case torus
    case random

    public var id: String { rawValue }

    public static let concreteStyles: [BreathingAnimationStyle] = [
        .hoberman,
        .fluid,
        .fibonacci,
        .torus,
    ]

    public var label: String {
        switch self {
        case .hoberman: return "Hoberman"
        case .fluid: return "Fluida"
        case .fibonacci: return "Fibonacci"
        case .torus: return "Toroide 3D"
        case .random: return "Aleatoria"
        }
    }

    public var subtitle: String {
        switch self {
        case .hoberman: return "Geometría geodésica 3D con bisagras articuladas."
        case .fluid: return "Arcos orbitales elásticos y constelación de nodos."
        case .fibonacci: return "220 puntos en espiral áurea con ondas armónicas."
        case .torus: return "Cintas trenzadas en un nudo toroidal continuo."
        case .random: return "Rota entre las 4 animaciones en cada pausa."
        }
    }

    /// Deterministically resolves `.random` to one of the 4 concrete styles for a given session ID.
    public func resolved(for sessionID: UUID) -> BreathingAnimationStyle {
        guard self == .random else { return self }
        let bytes = sessionID.uuid
        let hash = Int(bytes.0) ^ Int(bytes.5) ^ Int(bytes.10) ^ Int(bytes.15)
        let idx = abs(hash) % Self.concreteStyles.count
        return Self.concreteStyles[idx]
    }
}

public struct KineticPoint3D: Equatable, Sendable {
    public let x: Double
    public let y: Double
    public let z: Double

    public init(_ x: Double, _ y: Double, _ z: Double) {
        self.x = x
        self.y = y
        self.z = z
    }

    public var length: Double {
        (x * x + y * y + z * z).squareRoot()
    }

    public func normalized() -> KineticPoint3D {
        let len = length
        guard len > 0.000_001 else { return KineticPoint3D(0, 0, 1) }
        return KineticPoint3D(x / len, y / len, z / len)
    }

    public func distance(to other: KineticPoint3D) -> Double {
        let dx = x - other.x
        let dy = y - other.y
        let dz = z - other.z
        return (dx * dx + dy * dy + dz * dz).squareRoot()
    }

    public func rotated(rx: Double, ry: Double, rz: Double = 0.0) -> KineticPoint3D {
        let cy = cos(ry), sy = sin(ry)
        let x1 = x * cy + z * sy
        let z1 = -x * sy + z * cy

        let cx = cos(rx), sx = sin(rx)
        let y2 = y * cx - z1 * sx
        let z2 = y * sx + z1 * cx

        if rz != 0.0 {
            let cz = cos(rz), sz = sin(rz)
            return KineticPoint3D(
                x1 * cz - y2 * sz,
                x1 * sz + y2 * cz,
                z2
            )
        }
        return KineticPoint3D(x1, y2, z2)
    }
}

/// Precomputed 3D Euler rotation trig values to avoid redundant `sin`/`cos` per vertex at 120 fps.
public struct KineticRotation3D: Equatable, Sendable {
    public let cx: Double
    public let sx: Double
    public let cy: Double
    public let sy: Double
    public let cz: Double
    public let sz: Double
    public let hasZ: Bool

    public init(rx: Double, ry: Double, rz: Double = 0.0) {
        self.cx = cos(rx)
        self.sx = sin(rx)
        self.cy = cos(ry)
        self.sy = sin(ry)
        if rz != 0.0 {
            self.cz = cos(rz)
            self.sz = sin(rz)
            self.hasZ = true
        } else {
            self.cz = 1.0
            self.sz = 0.0
            self.hasZ = false
        }
    }

    @inline(__always)
    public func apply(to point: KineticPoint3D) -> KineticPoint3D {
        let x1 = point.x * cy + point.z * sy
        let z1 = -point.x * sy + point.z * cy
        let y2 = point.y * cx - z1 * sx
        let z2 = point.y * sx + z1 * cx
        if hasZ {
            return KineticPoint3D(
                x1 * cz - y2 * sz,
                x1 * sz + y2 * cz,
                z2
            )
        }
        return KineticPoint3D(x1, y2, z2)
    }
}

public struct ProjectedKineticPoint: Equatable, Sendable {
    public let x: CGFloat
    public let y: CGFloat
    public let z: Double
    public let depthAlpha: Double

    public init(x: CGFloat, y: CGFloat, z: Double, depthAlpha: Double) {
        self.x = x
        self.y = y
        self.z = z
        self.depthAlpha = depthAlpha
    }
}

public struct FibonacciSeed: Equatable, Sendable {
    public let base: KineticPoint3D
    public let latitude: Double
    public let longitude: Double
    public let normalizedIndex: Double
    public let toneIndex: Int
}

public struct FluidRingSpec: Equatable, Sendable {
    public let tiltX: Double
    public let tiltZ: Double
    public let speed: Double
    public let toneIndex: Int
    public let shellIndex: Int
}

/// Pure, precomputed 3D geometry & guaranteed-in-bounds projection math for all 4 kinetic animations.
public enum KineticBreathingGeometry: Sendable {
    public static let perspectiveDistance: Double = 3.25
    public static let perspectiveZWeight: Double = 0.86
    /// Maximum possible perspective magnification for a unit-sphere point (`z == +1.0`).
    public static let maxPerspectiveScale: Double = perspectiveDistance / (perspectiveDistance - perspectiveZWeight)

    /// Precomputed 12 vertices of a unit regular icosahedron.
    public static let icosahedronVertices: [KineticPoint3D] = {
        let phi = (1.0 + 5.0.squareRoot()) / 2.0
        let raw: [(Double, Double, Double)] = [
            (-1, phi, 0), (1, phi, 0), (-1, -phi, 0), (1, -phi, 0),
            (0, -1, phi), (0, 1, phi), (0, -1, -phi), (0, 1, -phi),
            (phi, 0, -1), (phi, 0, 1), (-phi, 0, -1), (-phi, 0, 1),
        ]
        return raw.map { KineticPoint3D($0.0, $0.1, $0.2).normalized() }
    }()

    /// Precomputed 30 edges of the icosahedron.
    public static let icosahedronEdges: [(Int, Int)] = {
        let verts = icosahedronVertices
        var result: [(Int, Int)] = []
        for i in 0..<verts.count {
            for j in (i + 1)..<verts.count where verts[i].distance(to: verts[j]) < 1.15 {
                result.append((i, j))
            }
        }
        return result
    }()

    /// Precomputed 20 unit face centers for subtle inner Hoberman depth lattice.
    public static let icosahedronFaceCenters: [KineticPoint3D] = {
        let verts = icosahedronVertices
        var centers: [KineticPoint3D] = []
        for i in 0..<verts.count {
            for j in (i + 1)..<verts.count where verts[i].distance(to: verts[j]) < 1.15 {
                for k in (j + 1)..<verts.count
                    where verts[i].distance(to: verts[k]) < 1.15 && verts[j].distance(to: verts[k]) < 1.15
                {
                    let avg = KineticPoint3D(
                        verts[i].x + verts[j].x + verts[k].x,
                        verts[i].y + verts[j].y + verts[k].y,
                        verts[i].z + verts[j].z + verts[k].z
                    ).normalized()
                    centers.append(avg)
                }
            }
        }
        return centers
    }()

    /// Precomputed 8 orbital ribbon rings for the Fluid Sphere.
    public static let fluidRings: [FluidRingSpec] = {
        var rings: [FluidRingSpec] = []
        rings.reserveCapacity(8)
        for idx in 0..<8 {
            let tiltX: Double = (Double(idx) / 8.0) * Double.pi
            let goldenFrac: Double = (Double(idx) * 1.61803398875).truncatingRemainder(dividingBy: 1.0)
            let tiltZ: Double = goldenFrac * Double.pi
            let direction: Double = (idx % 2 == 0) ? 1.0 : -1.0
            let speed: Double = direction * (0.28 + Double(idx % 3) * 0.13)
            rings.append(
                FluidRingSpec(
                    tiltX: tiltX,
                    tiltZ: tiltZ,
                    speed: speed,
                    toneIndex: idx % 3,
                    shellIndex: idx
                )
            )
        }
        return rings
    }()

    /// Precomputed 220 golden-angle phyllotaxis points on the unit sphere.
    public static let fibonacciCount = 220
    public static let fibonacciSeeds: [FibonacciSeed] = {
        let goldenAngle: Double = Double.pi * (3.0 - 5.0.squareRoot())
        var seeds: [FibonacciSeed] = []
        seeds.reserveCapacity(fibonacciCount)
        let denom: Double = Double(fibonacciCount - 1)
        for i in 0..<fibonacciCount {
            let t: Double = Double(i) / denom
            let y: Double = 1.0 - 2.0 * t
            let r: Double = max(0.0, 1.0 - y * y).squareRoot()
            let theta: Double = goldenAngle * Double(i)
            let clampedY: Double = min(1.0, max(-1.0, y))
            seeds.append(
                FibonacciSeed(
                    base: KineticPoint3D(cos(theta) * r, y, sin(theta) * r),
                    latitude: acos(clampedY),
                    longitude: theta,
                    normalizedIndex: t,
                    toneIndex: i % 3
                )
            )
        }
        return seeds
    }()

    /// Returns the exact maximum safe base 3D radius so that even at peak expansion (`e == 1.0`),
    /// max radial displacement, perspective magnification, and outer glow/node radius NEVER clip outside `canvasSize`.
    public static func safeBaseRadius(
        for style: BreathingAnimationStyle,
        in canvasSize: CGSize,
        margin: CGFloat = 12
    ) -> Double {
        let halfMin = Double(min(canvasSize.width, canvasSize.height)) * 0.5 - Double(margin)
        guard halfMin > 4 else { return 4 }

        // Worst-case radial multiplier in normalized unit coordinates at `e == 1.0` before perspective.
        let worstCaseRadialMultiplier: Double
        switch style {
        case .hoberman:
            // Vertices sit on unit sphere (max r = 1.0)
            worstCaseRadialMultiplier = 1.0
        case .fluid:
            // Outer shell (1.06) * wave peak (1.09)
            worstCaseRadialMultiplier = 1.16
        case .fibonacci:
            // Unit sphere * harmonic peak (1 + 0.12 = 1.12)
            worstCaseRadialMultiplier = 1.13
        case .torus:
            // Normalized torus point max magnitude <= 1.0
            worstCaseRadialMultiplier = 1.0
        case .random:
            worstCaseRadialMultiplier = 1.16
        }

        return halfMin / (maxPerspectiveScale * worstCaseRadialMultiplier)
    }

    public static func project(
        _ point: KineticPoint3D,
        center: CGPoint,
        radius: Double
    ) -> ProjectedKineticPoint {
        let clampedZ = min(1.05, max(-1.05, point.z))
        let persp = perspectiveDistance / (perspectiveDistance - clampedZ * perspectiveZWeight)
        let px = Double(center.x) + point.x * radius * persp
        let py = Double(center.y) + point.y * radius * persp
        let depthAlpha = min(1.0, max(0.12, (clampedZ + 1.12) / 2.12))
        return ProjectedKineticPoint(
            x: CGFloat(px),
            y: CGFloat(py),
            z: point.z,
            depthAlpha: depthAlpha
        )
    }

    /// Evaluates a point on the normalized `(3, 5)` braided torus knot (guaranteed magnitude <= 1.0).
    public static func torusKnotPoint(
        u: Double,
        strandOffset: Double,
        time: Double,
        expansion: Double,
        rotation: KineticRotation3D
    ) -> KineticPoint3D {
        let tubeSpread = 0.22 + 0.32 * expansion
        let rCore = 1.0 + tubeSpread * cos(5.0 * u)
        var x = rCore * cos(3.0 * u)
        var y = rCore * sin(3.0 * u)
        var z = tubeSpread * sin(5.0 * u)

        let braidAmp = 0.048 + 0.068 * expansion
        let braidAngle = u * 12.0 + strandOffset + time * 1.1
        x += cos(braidAngle) * braidAmp
        y += sin(braidAngle) * braidAmp
        z += sin(braidAngle * 0.5) * braidAmp

        // Exact worst-case raw 3D norm: (1 + 0.54) + sqrt(2) * 0.116 <= 1.704
        let invNorm = 1.0 / 1.72
        let normalized = KineticPoint3D(x * invNorm, y * invNorm, z * invNorm)
        return rotation.apply(to: normalized)
    }

    public static func torusKnotPoint(
        u: Double,
        strandOffset: Double,
        time: Double,
        expansion: Double,
        rx: Double,
        ry: Double,
        rz: Double
    ) -> KineticPoint3D {
        torusKnotPoint(
            u: u,
            strandOffset: strandOffset,
            time: time,
            expansion: expansion,
            rotation: KineticRotation3D(rx: rx, ry: ry, rz: rz)
        )
    }
}
