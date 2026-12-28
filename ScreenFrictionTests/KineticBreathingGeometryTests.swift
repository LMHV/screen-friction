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

    func testAllFourAnimationsStayStrictlyInsideCanvasBoundsIncludingHalosAndZeroSizeSafe() {
        // Zero-size canvas returns positive safe fallback without NaN/crash
        for style in BreathingAnimationStyle.allCases {
            let r = KineticBreathingGeometry.safeBaseRadius(for: style, in: .zero, margin: 14)
            XCTAssertTrue(r.isFinite && r > 0)
        }

        let cases: [(size: CGSize, margin: CGFloat, strokeScale: CGFloat)] = [
            (CGSize(width: 350, height: 216), 14, 1.0),
            (CGSize(width: 320, height: 176), 14, 1.0),
            (CGSize(width: 176, height: 176), 14, 1.0),
            (CGSize(width: 72, height: 72), 7, 0.62),
        ]

        for testCase in cases {
            let size = testCase.size
            let margin = testCase.margin
            let scale = testCase.strokeScale
            let center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
            let expansion = 1.0

            // Worst-case rendered halo/cap/stroke outer extent in each mode
            let hobermanHaloExtent = CGFloat(5.4) * scale * 1.9
            let fluidHaloExtent = CGFloat(3.6) * scale * (scale == 1.0 ? 2.2 : 1.0)
            let fibHaloExtent = CGFloat(4.1) * scale * (scale == 1.0 ? 2.3 : 1.0)
            let torusStrokeExtent = CGFloat(5.6) * scale * 1.15

            for time in stride(from: 0.0, through: 16.0, by: 2.0) {
                // 1. Hoberman
                let hobR = KineticBreathingGeometry.safeBaseRadius(for: .hoberman, in: size, margin: margin)
                let hobRot = KineticRotation3D(rx: sin(time * 0.30) * 0.42 + 0.22, ry: time * 0.44)
                for v in KineticBreathingGeometry.icosahedronVertices {
                    let pt = KineticBreathingGeometry.project(hobRot.apply(to: v), center: center, radius: hobR)
                    assertInside(pt, size: size, extent: hobermanHaloExtent, label: "hoberman")
                }

                // 2. Fluid
                let fluidR = KineticBreathingGeometry.safeBaseRadius(for: .fluid, in: size, margin: margin)
                let globalF = KineticRotation3D(rx: sin(time * 0.25) * 0.38, ry: 0)
                let ryF = time * 0.36
                for ring in KineticBreathingGeometry.fluidRings {
                    let shellFactor = 0.66 + (Double(ring.shellIndex) / 7.0) * (0.14 + 0.26 * expansion)
                    let ringRot = KineticRotation3D(
                        rx: ring.tiltX + 0.34,
                        ry: ryF + Double(ring.shellIndex) * 0.22,
                        rz: ring.tiltZ
                    )
                    for s in 0..<24 {
                        let angle = (Double(s) / 24.0) * Double.pi * 2.0 + time * ring.speed
                        let wave = 1.0 + sin(angle * 3.0 + time * 1.35 + Double(ring.shellIndex)) * 0.09
                        let raw = KineticPoint3D(cos(angle) * wave, sin(angle) * wave, 0.0)
                        let p3 = globalF.apply(to: ringRot.apply(to: raw))
                        let pt = KineticBreathingGeometry.project(p3, center: center, radius: fluidR * shellFactor)
                        assertInside(pt, size: size, extent: fluidHaloExtent, label: "fluid")
                    }
                }

                // 3. Fibonacci
                let fibR = KineticBreathingGeometry.safeBaseRadius(for: .fibonacci, in: size, margin: margin)
                let fibRot = KineticRotation3D(rx: sin(time * 0.24) * 0.36 + 0.16, ry: time * 0.38 + 0.52)
                for seed in KineticBreathingGeometry.fibonacciSeeds {
                    let harmonic = 1.0 + sin(seed.latitude * 4.0 - time * 1.85) * cos(seed.longitude * 2.0 + time * 0.85) * 0.12
                    let p3 = fibRot.apply(to: seed.base)
                    let pt = KineticBreathingGeometry.project(p3, center: center, radius: fibR * harmonic)
                    assertInside(pt, size: size, extent: fibHaloExtent, label: "fibonacci")
                }

                // 4. Torus Knot — all 3 braided strands
                let torusR = KineticBreathingGeometry.safeBaseRadius(for: .torus, in: size, margin: margin)
                let torusRot = KineticRotation3D(
                    rx: sin(time * 0.26) * 0.52 + 0.34,
                    ry: time * 0.40,
                    rz: cos(time * 0.20) * 0.24
                )
                for strandOffset in [0.0, (Double.pi * 2.0) / 3.0, (Double.pi * 4.0) / 3.0] {
                    for i in 0..<60 {
                        let u = (Double(i) / 60.0) * Double.pi * 2.0
                        let p3 = KineticBreathingGeometry.torusKnotPoint(
                            u: u,
                            strandOffset: strandOffset,
                            time: time,
                            expansion: expansion,
                            rotation: torusRot
                        )
                        let pt = KineticBreathingGeometry.project(p3, center: center, radius: torusR)
                        assertInside(pt, size: size, extent: torusStrokeExtent, label: "torus")
                    }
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
        XCTAssertEqual(BreathingAnimationStyle.random.resolved(for: sessionID), resolvedRandom)
    }

    private func assertInside(
        _ pt: ProjectedKineticPoint,
        size: CGSize,
        extent: CGFloat,
        label: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertGreaterThanOrEqual(pt.x - extent, 0, "\(label) clipped left", file: file, line: line)
        XCTAssertLessThanOrEqual(pt.x + extent, size.width, "\(label) clipped right", file: file, line: line)
        XCTAssertGreaterThanOrEqual(pt.y - extent, 0, "\(label) clipped top", file: file, line: line)
        XCTAssertLessThanOrEqual(pt.y + extent, size.height, "\(label) clipped bottom", file: file, line: line)
    }
}
