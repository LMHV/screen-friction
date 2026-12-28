import CoreGraphics
import XCTest
@testable import ScreenFriction

final class KineticBreathingGeometryTests: XCTestCase {
    func testPrecomputedGeometriesHaveExpectedTopologyAndUnitNorms() {
        XCTAssertEqual(KineticBreathingGeometry.icosahedronVertices.count, 12)
        XCTAssertEqual(KineticBreathingGeometry.icosahedronEdges.count, 30)
        XCTAssertEqual(KineticBreathingGeometry.icosahedronFaceCenters.count, 20)
        XCTAssertEqual(KineticBreathingGeometry.fluidRings.count, 8)
        XCTAssertEqual(KineticBreathingGeometry.fibonacciSeeds.count, 220)

        for v in KineticBreathingGeometry.icosahedronVertices {
            XCTAssertEqual(v.length, 1.0, accuracy: 0.0001)
        }
        for c in KineticBreathingGeometry.icosahedronFaceCenters {
            XCTAssertEqual(c.length, 1.0, accuracy: 0.0001)
        }
        for s in KineticBreathingGeometry.fibonacciSeeds {
            XCTAssertEqual(s.base.length, 1.0, accuracy: 0.0001)
        }
    }

    func testAllFourAnimationsStayStrictlyInsideCanvasBoundsAtPeakExpansion() {
        let sizes: [(CGSize, CGFloat)] = [
            (CGSize(width: 350, height: 216), 14),
            (CGSize(width: 320, height: 176), 14),
            (CGSize(width: 72, height: 72), 7),
        ]

        for (size, margin) in sizes {
            let center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
            let expansion = 1.0 // Worst-case peak expansion!

            // Check across multiple rotation timestamps
            for time in stride(from: 0.0, through: 16.0, by: 2.0) {
                // 1. Hoberman
                let hobR = KineticBreathingGeometry.safeBaseRadius(for: .hoberman, in: size, margin: margin)
                let rxH = sin(time * 0.30) * 0.42 + 0.22
                let ryH = time * 0.44
                for v in KineticBreathingGeometry.icosahedronVertices {
                    let pt = KineticBreathingGeometry.project(v.rotated(rx: rxH, ry: ryH), center: center, radius: hobR)
                    assertInside(pt, size: size, padding: margin * 0.5, label: "hoberman")
                }

                // 2. Fluid
                let fluidR = KineticBreathingGeometry.safeBaseRadius(for: .fluid, in: size, margin: margin)
                let rxF = sin(time * 0.25) * 0.38
                let ryF = time * 0.36
                for ring in KineticBreathingGeometry.fluidRings {
                    let shellFactor = 0.66 + (Double(ring.shellIndex) / 7.0) * (0.14 + 0.26 * expansion)
                    for s in 0..<24 {
                        let angle = (Double(s) / 24.0) * Double.pi * 2.0 + time * ring.speed
                        let wave = 1.0 + sin(angle * 3.0 + time * 1.35 + Double(ring.shellIndex)) * 0.09
                        let raw = KineticPoint3D(cos(angle) * wave, sin(angle) * wave, 0.0)
                        let p3 = raw.rotated(
                            rx: ring.tiltX + 0.34,
                            ry: ryF + Double(ring.shellIndex) * 0.22,
                            rz: ring.tiltZ
                        ).rotated(rx: rxF, ry: 0)
                        let pt = KineticBreathingGeometry.project(p3, center: center, radius: fluidR * shellFactor)
                        assertInside(pt, size: size, padding: margin * 0.5, label: "fluid")
                    }
                }

                // 3. Fibonacci
                let fibR = KineticBreathingGeometry.safeBaseRadius(for: .fibonacci, in: size, margin: margin)
                let rxFib = sin(time * 0.24) * 0.36 + 0.16
                let ryFib = time * 0.38 + 0.52
                for seed in KineticBreathingGeometry.fibonacciSeeds {
                    let harmonic = 1.0 + sin(seed.latitude * 4.0 - time * 1.85) * cos(seed.longitude * 2.0 + time * 0.85) * 0.12
                    let p3 = seed.base.rotated(rx: rxFib, ry: ryFib)
                    let pt = KineticBreathingGeometry.project(p3, center: center, radius: fibR * harmonic)
                    assertInside(pt, size: size, padding: margin * 0.5, label: "fibonacci")
                }

                // 4. Torus Knot
                let torusR = KineticBreathingGeometry.safeBaseRadius(for: .torus, in: size, margin: margin)
                let rxT = sin(time * 0.26) * 0.52 + 0.34
                let ryT = time * 0.40
                let rzT = cos(time * 0.20) * 0.24
                for i in 0..<60 {
                    let u = (Double(i) / 60.0) * Double.pi * 2.0
                    let p3 = KineticBreathingGeometry.torusKnotPoint(
                        u: u,
                        strandOffset: 0,
                        time: time,
                        expansion: expansion,
                        rx: rxT,
                        ry: ryT,
                        rz: rzT
                    )
                    let pt = KineticBreathingGeometry.project(p3, center: center, radius: torusR)
                    assertInside(pt, size: size, padding: margin * 0.5, label: "torus")
                }
            }
        }
    }

    func testBreathingAnimationStyleResolutionAndCases() {
        let sessionID = UUID()
        XCTAssertEqual(BreathingAnimationStyle.hoberman.resolved(for: sessionID), .hoberman)
        XCTAssertEqual(BreathingAnimationStyle.fluid.resolved(for: sessionID), .fluid)
        XCTAssertEqual(BreathingAnimationStyle.fibonacci.resolved(for: sessionID), .fibonacci)
        XCTAssertEqual(BreathingAnimationStyle.torus.resolved(for: sessionID), .torus)

        let resolvedRandom = BreathingAnimationStyle.random.resolved(for: sessionID)
        XCTAssertTrue(BreathingAnimationStyle.concreteStyles.contains(resolvedRandom))
        // Deterministic for the same session ID
        XCTAssertEqual(BreathingAnimationStyle.random.resolved(for: sessionID), resolvedRandom)
    }

    private func assertInside(
        _ pt: ProjectedKineticPoint,
        size: CGSize,
        padding: CGFloat,
        label: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertGreaterThanOrEqual(pt.x, padding, "\(label) clipped left", file: file, line: line)
        XCTAssertLessThanOrEqual(pt.x, size.width - padding, "\(label) clipped right", file: file, line: line)
        XCTAssertGreaterThanOrEqual(pt.y, padding, "\(label) clipped top", file: file, line: line)
        XCTAssertLessThanOrEqual(pt.y, size.height - padding, "\(label) clipped bottom", file: file, line: line)
    }
}
