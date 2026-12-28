import SwiftUI

/// High-craft 60-120 fps SwiftUI Canvas renderer for all 4 abstract 3D breathing animations
/// (`Hoberman`, `Fluida`, `Fibonacci`, `Toroide 3D`), strictly bounded within its canvas frame
/// at peak expansion (`e == 1.0`) from every rotation angle.
public struct KineticBreathingCanvasView: View {
    public let style: BreathingAnimationStyle
    public let startedAt: Date
    public let holdSeconds: Int?
    public let isEmergency: Bool
    public let isCompactPreview: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    public init(
        style: BreathingAnimationStyle,
        startedAt: Date,
        holdSeconds: Int? = nil,
        isEmergency: Bool = false,
        isCompactPreview: Bool = false
    ) {
        self.style = style
        self.startedAt = startedAt
        self.holdSeconds = holdSeconds
        self.isEmergency = isEmergency
        self.isCompactPreview = isCompactPreview
    }

    private struct Palette {
        let sage: (Double, Double, Double)
        let ochre: (Double, Double, Double)
        let terra: (Double, Double, Double)
        let ivory: (Double, Double, Double)
        let isDark: Bool

        func color(_ rgb: (Double, Double, Double), alpha: Double) -> Color {
            Color(
                red: rgb.0,
                green: rgb.1,
                blue: rgb.2,
                opacity: min(1.0, max(0.0, alpha))
            )
        }
    }

    private var palette: Palette {
        if colorScheme == .dark {
            if isEmergency {
                return Palette(
                    sage: (200 / 255, 125 / 255, 102 / 255),
                    ochre: (214 / 255, 174 / 255, 104 / 255),
                    terra: (168 / 255, 184 / 255, 146 / 255),
                    ivory: (246 / 255, 240 / 255, 224 / 255),
                    isDark: true
                )
            }
            return Palette(
                sage: (156 / 255, 175 / 255, 136 / 255),
                ochre: (201 / 255, 167 / 255, 98 / 255),
                terra: (200 / 255, 125 / 255, 102 / 255),
                ivory: (246 / 255, 242 / 255, 228 / 255),
                isDark: true
            )
        } else {
            if isEmergency {
                return Palette(
                    sage: (158 / 255, 71 / 255, 47 / 255),
                    ochre: (136 / 255, 96 / 255, 24 / 255),
                    terra: (78 / 255, 103 / 255, 61 / 255),
                    ivory: (72 / 255, 42 / 255, 32 / 255),
                    isDark: false
                )
            }
            return Palette(
                sage: (78 / 255, 103 / 255, 61 / 255),
                ochre: (126 / 255, 92 / 255, 23 / 255),
                terra: (158 / 255, 71 / 255, 47 / 255),
                ivory: (42 / 255, 52 / 255, 34 / 255),
                isDark: false
            )
        }
    }

    public var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { timeline in
            Canvas { context, size in
                let elapsed = reduceMotion
                    ? 2.6
                    : max(0.0, timeline.date.timeIntervalSince(startedAt))

                let effectiveStyle: BreathingAnimationStyle
                if style == .random {
                    let cycleSlot = Int(floor(elapsed / BreathingModel.cycleSeconds))
                    let styles = BreathingAnimationStyle.concreteStyles
                    effectiveStyle = styles[abs(cycleSlot) % styles.count]
                } else {
                    effectiveStyle = style
                }

                let expansion: Double
                let isComplete: Bool
                if reduceMotion {
                    expansion = 0.68
                    isComplete = false
                } else if let holdSeconds {
                    let snap = BreathingModel.snapshot(
                        startedAt: startedAt,
                        now: timeline.date,
                        durationSeconds: holdSeconds
                    )
                    expansion = snap.isComplete ? 0.42 : snap.expansion
                    isComplete = snap.isComplete
                } else {
                    // Infinite ambient loop for Settings mini-preview
                    let cycleOffset = elapsed.truncatingRemainder(dividingBy: BreathingModel.cycleSeconds)
                    let loopSnap = BreathingModel.snapshot(
                        startedAt: startedAt,
                        now: startedAt.addingTimeInterval(cycleOffset),
                        durationSeconds: 60
                    )
                    expansion = loopSnap.expansion
                    isComplete = false
                }

                let margin: CGFloat = isCompactPreview ? 7 : 14
                let safeR = KineticBreathingGeometry.safeBaseRadius(
                    for: effectiveStyle,
                    in: size,
                    margin: margin
                )
                let center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
                let maxGlowR = Double(min(size.width, size.height)) * 0.47
                let pal = palette
                let time = reduceMotion ? 1.8 : elapsed
                let strokeScale: CGFloat = isCompactPreview ? 0.62 : 1.0

                switch effectiveStyle {
                case .hoberman, .random:
                    drawHoberman(
                        context: &context,
                        center: center,
                        safeR: safeR,
                        maxGlowR: maxGlowR,
                        expansion: expansion,
                        time: time,
                        isComplete: isComplete,
                        strokeScale: strokeScale,
                        pal: pal
                    )
                case .fluid:
                    drawFluid(
                        context: &context,
                        center: center,
                        safeR: safeR,
                        maxGlowR: maxGlowR,
                        expansion: expansion,
                        time: time,
                        isComplete: isComplete,
                        strokeScale: strokeScale,
                        pal: pal
                    )
                case .fibonacci:
                    drawFibonacci(
                        context: &context,
                        center: center,
                        safeR: safeR,
                        maxGlowR: maxGlowR,
                        expansion: expansion,
                        time: time,
                        isComplete: isComplete,
                        strokeScale: strokeScale,
                        pal: pal
                    )
                case .torus:
                    drawTorusKnot(
                        context: &context,
                        center: center,
                        safeR: safeR,
                        maxGlowR: maxGlowR,
                        expansion: expansion,
                        time: time,
                        isComplete: isComplete,
                        strokeScale: strokeScale,
                        pal: pal
                    )
                }
            }
        }
        .accessibilityHidden(true)
    }

    // MARK: - 1. Hoberman Editorial (Layered Articulated 3D Geodesic Sphere)

    private func drawHoberman(
        context: inout GraphicsContext,
        center: CGPoint,
        safeR: Double,
        maxGlowR: Double,
        expansion: Double,
        time: Double,
        isComplete: Bool,
        strokeScale: CGFloat,
        pal: Palette
    ) {
        let rx = sin(time * 0.30) * 0.42 + 0.22
        let ry = time * 0.44
        let currentR = safeR * (0.40 + 0.60 * expansion)
        let hingeR = currentR * (0.48 + 0.46 * expansion)
        let innerHubR = currentR * (0.28 + 0.20 * expansion)

        // Soft bounded core glow
        let glowR = min(maxGlowR, currentR * 1.18)
        let coreGrad = Gradient(stops: [
            .init(color: pal.color(pal.ivory, alpha: pal.isDark ? (0.46 + 0.22 * expansion) : (0.18 + 0.12 * expansion)), location: 0.0),
            .init(color: pal.color(pal.ochre, alpha: (pal.isDark ? 0.30 : 0.20) + 0.14 * expansion), location: 0.34),
            .init(color: pal.color(pal.sage, alpha: 0.12 + 0.10 * expansion), location: 0.68),
            .init(color: .clear, location: 1.0),
        ])
        let glowRect = CGRect(x: center.x - glowR, y: center.y - glowR, width: glowR * 2, height: glowR * 2)
        context.fill(
            Path(ellipseIn: glowRect),
            with: .radialGradient(coreGrad, center: center, startRadius: 1, endRadius: glowR)
        )

        // Subtle inner radial starburst from luminous core to 20 face centers
        if !isCompactPreview {
            for (idx, faceDir) in KineticBreathingGeometry.icosahedronFaceCenters.enumerated() {
                let rFace = faceDir.rotated(rx: rx, ry: ry)
                let pFace = KineticBreathingGeometry.project(rFace, center: center, radius: innerHubR)
                let alpha = pFace.depthAlpha * (0.14 + 0.16 * expansion)
                var spoke = Path()
                spoke.move(to: center)
                spoke.addLine(to: CGPoint(x: pFace.x, y: pFace.y))
                context.stroke(
                    spoke,
                    with: .color(pal.color(idx % 2 == 0 ? pal.ochre : pal.sage, alpha: alpha)),
                    style: StrokeStyle(lineWidth: 0.9, lineCap: .round)
                )
            }
        }

        // Rotate & project the 12 primary vertices
        let rotVerts = KineticBreathingGeometry.icosahedronVertices.map { $0.rotated(rx: rx, ry: ry) }
        let projVerts = rotVerts.map { KineticBreathingGeometry.project($0, center: center, radius: currentR) }

        struct EdgeItem {
            let a: ProjectedKineticPoint
            let c: ProjectedKineticPoint
            let mid: ProjectedKineticPoint
            let depth: Double
            let index: Int
        }

        var edgeItems: [EdgeItem] = []
        edgeItems.reserveCapacity(KineticBreathingGeometry.icosahedronEdges.count)
        for (idx, pair) in KineticBreathingGeometry.icosahedronEdges.enumerated() {
            let va = rotVerts[pair.0]
            let vc = rotVerts[pair.1]
            let midDir = KineticPoint3D(va.x + vc.x, va.y + vc.y, va.z + vc.z).normalized()
            let midP = KineticBreathingGeometry.project(midDir, center: center, radius: hingeR)
            edgeItems.append(
                EdgeItem(
                    a: projVerts[pair.0],
                    c: projVerts[pair.1],
                    mid: midP,
                    depth: (va.z + vc.z) * 0.5,
                    index: idx
                )
            )
        }
        edgeItems.sort { $0.depth < $1.depth }

        for item in edgeItems {
            let da = min(1.0, max(0.16, (item.depth + 1.15) / 2.10))
            let rgb = isComplete
                ? pal.ochre
                : (item.index % 3 == 0 ? pal.sage : (item.index % 3 == 1 ? pal.ochre : pal.terra))

            var vPath = Path()
            vPath.move(to: CGPoint(x: item.a.x, y: item.a.y))
            vPath.addLine(to: CGPoint(x: item.mid.x, y: item.mid.y))
            vPath.addLine(to: CGPoint(x: item.c.x, y: item.c.y))

            let baseWidth = CGFloat(1.3 + da * 2.1) * strokeScale

            // Pass 1: soft luminous under-bloom on front-facing linkages
            if !isCompactPreview, da > 0.45 {
                context.stroke(
                    vPath,
                    with: .color(pal.color(rgb, alpha: da * (0.14 + 0.14 * expansion))),
                    style: StrokeStyle(lineWidth: baseWidth * 2.4, lineCap: .round, lineJoin: .round)
                )
            }

            // Pass 2: crisp articulated strut
            context.stroke(
                vPath,
                with: .color(pal.color(rgb, alpha: da * (0.46 + 0.46 * expansion))),
                style: StrokeStyle(lineWidth: baseWidth, lineCap: .round, lineJoin: .round)
            )

            // Hinge pivot bead at V-midpoint
            let pivotR = CGFloat(1.0 + da * 1.1) * strokeScale
            let pivotRect = CGRect(
                x: item.mid.x - pivotR,
                y: item.mid.y - pivotR,
                width: pivotR * 2,
                height: pivotR * 2
            )
            context.fill(
                Path(ellipseIn: pivotRect),
                with: .color(pal.color(pal.ivory, alpha: da * (0.35 + 0.35 * expansion)))
            )
        }

        // Depth-sorted glowing vertex joint caps with specular highlights
        let sortedNodes = projVerts.enumerated().sorted { $0.element.z < $1.element.z }
        for (idx, node) in sortedNodes {
            let da = node.depthAlpha
            let capR = CGFloat(2.4 + da * 3.0) * strokeScale
            let rgb = isComplete ? pal.ochre : (idx % 2 == 0 ? pal.terra : pal.ochre)

            // Halo
            let haloR = capR * 1.9
            context.fill(
                Path(ellipseIn: CGRect(x: node.x - haloR, y: node.y - haloR, width: haloR * 2, height: haloR * 2)),
                with: .color(pal.color(rgb, alpha: da * (pal.isDark ? 0.24 : 0.15)))
            )

            // Core cap
            context.fill(
                Path(ellipseIn: CGRect(x: node.x - capR, y: node.y - capR, width: capR * 2, height: capR * 2)),
                with: .color(pal.color(rgb, alpha: da * 0.94))
            )

            // Crisp specular glint on foreground caps
            if da > 0.55 {
                let glintR = capR * 0.38
                let gx = node.x - capR * 0.24
                let gy = node.y - capR * 0.24
                context.fill(
                    Path(ellipseIn: CGRect(x: gx - glintR, y: gy - glintR, width: glintR * 2, height: glintR * 2)),
                    with: .color(pal.color(pal.ivory, alpha: da * 0.72))
                )
            }
        }
    }

    // MARK: - 2. Esfera Fluida (Silky Organic 3D Orbital Ribbons + Constellation Nodes)

    private func drawFluid(
        context: inout GraphicsContext,
        center: CGPoint,
        safeR: Double,
        maxGlowR: Double,
        expansion: Double,
        time: Double,
        isComplete: Bool,
        strokeScale: CGFloat,
        pal: Palette
    ) {
        let baseR = safeR * (0.38 + 0.62 * expansion)
        let rxGlobal = sin(time * 0.25) * 0.38
        let ryGlobal = time * 0.36

        // Ethereal radial bloom
        let glowR = min(maxGlowR, baseR * 1.24)
        let coreGrad = Gradient(stops: [
            .init(color: pal.color(pal.ochre, alpha: (pal.isDark ? 0.42 : 0.24) + 0.18 * expansion), location: 0.0),
            .init(color: pal.color(pal.sage, alpha: 0.20 + 0.14 * expansion), location: 0.46),
            .init(color: pal.color(pal.terra, alpha: 0.06 + 0.06 * expansion), location: 0.78),
            .init(color: .clear, location: 1.0),
        ])
        context.fill(
            Path(ellipseIn: CGRect(x: center.x - glowR, y: center.y - glowR, width: glowR * 2, height: glowR * 2)),
            with: .radialGradient(coreGrad, center: center, startRadius: 2, endRadius: glowR)
        )

        struct RibbonSeg {
            let a: ProjectedKineticPoint
            let c: ProjectedKineticPoint
            let depth: Double
            let toneIndex: Int
        }
        struct NodeDot {
            let pt: ProjectedKineticPoint
            let toneIndex: Int
        }

        let steps = isCompactPreview ? 28 : 40
        let rings = KineticBreathingGeometry.fluidRings
        var segments: [RibbonSeg] = []
        segments.reserveCapacity(rings.count * steps)
        var dots: [NodeDot] = []
        dots.reserveCapacity(rings.count * 6)

        for ring in rings {
            let shellFactor = 0.66 + (Double(ring.shellIndex) / Double(max(1, rings.count - 1))) * (0.14 + 0.26 * expansion)
            let shellR = baseR * shellFactor
            let phaseRot = time * ring.speed
            var pts: [ProjectedKineticPoint] = []
            pts.reserveCapacity(steps + 1)

            for s in 0...steps {
                let angle = (Double(s) / Double(steps)) * Double.pi * 2.0 + phaseRot
                let wave = 1.0 + sin(angle * 3.0 + time * 1.35 + Double(ring.shellIndex)) * (0.04 + 0.05 * expansion)
                let raw = KineticPoint3D(cos(angle) * wave, sin(angle) * wave, 0.0)
                let tilted = raw.rotated(
                    rx: ring.tiltX + expansion * 0.34,
                    ry: ryGlobal + Double(ring.shellIndex) * 0.22,
                    rz: ring.tiltZ
                )
                let final3 = tilted.rotated(rx: rxGlobal, ry: 0)
                pts.append(KineticBreathingGeometry.project(final3, center: center, radius: shellR))
            }

            for s in 0..<steps {
                segments.append(
                    RibbonSeg(
                        a: pts[s],
                        c: pts[s + 1],
                        depth: (pts[s].z + pts[s + 1].z) * 0.5,
                        toneIndex: ring.toneIndex
                    )
                )
            }

            for n in 0..<6 {
                let idx = (n * steps) / 6
                dots.append(NodeDot(pt: pts[idx], toneIndex: (ring.toneIndex + n) % 3))
            }
        }

        segments.sort { $0.depth < $1.depth }
        for seg in segments {
            let da = min(1.0, max(0.10, (seg.depth + 1.15) / 2.10))
            let rgb = isComplete
                ? pal.ochre
                : (seg.toneIndex == 0 ? pal.sage : (seg.toneIndex == 1 ? pal.ochre : pal.terra))
            var path = Path()
            path.move(to: CGPoint(x: seg.a.x, y: seg.a.y))
            path.addLine(to: CGPoint(x: seg.c.x, y: seg.c.y))

            let lw = CGFloat(0.85 + da * 1.9) * strokeScale
            if !isCompactPreview, da > 0.55 {
                context.stroke(
                    path,
                    with: .color(pal.color(rgb, alpha: da * (0.12 + 0.14 * expansion))),
                    style: StrokeStyle(lineWidth: lw * 2.5, lineCap: .round)
                )
            }
            context.stroke(
                path,
                with: .color(pal.color(rgb, alpha: da * (0.28 + 0.50 * expansion))),
                style: StrokeStyle(lineWidth: lw, lineCap: .round)
            )
        }

        dots.sort { $0.pt.z < $1.pt.z }
        for dot in dots {
            let da = dot.pt.depthAlpha
            let rgb = isComplete
                ? pal.ochre
                : (dot.toneIndex == 0 ? pal.sage : (dot.toneIndex == 1 ? pal.ochre : pal.terra))
            let r = CGFloat(1.4 + da * 2.2) * strokeScale
            if !isCompactPreview, da > 0.65 {
                let haloR = r * 2.2
                context.fill(
                    Path(ellipseIn: CGRect(x: dot.pt.x - haloR, y: dot.pt.y - haloR, width: haloR * 2, height: haloR * 2)),
                    with: .color(pal.color(rgb, alpha: da * 0.20))
                )
            }
            context.fill(
                Path(ellipseIn: CGRect(x: dot.pt.x - r, y: dot.pt.y - r, width: r * 2, height: r * 2)),
                with: .color(pal.color(rgb, alpha: da * (0.45 + 0.50 * expansion)))
            )
        }

        // Luminous breathing heart orb + delicate iris ring
        let seedR = CGFloat(4.0 + 5.5 * expansion) * strokeScale
        context.fill(
            Path(ellipseIn: CGRect(x: center.x - seedR, y: center.y - seedR, width: seedR * 2, height: seedR * 2)),
            with: .color(pal.color(pal.ochre, alpha: 0.68 + 0.28 * expansion))
        )
        let irisR = seedR * 1.9
        context.stroke(
            Path(ellipseIn: CGRect(x: center.x - irisR, y: center.y - irisR, width: irisR * 2, height: irisR * 2)),
            with: .color(pal.color(pal.ivory, alpha: 0.24 + 0.28 * expansion)),
            style: StrokeStyle(lineWidth: 1.0 * strokeScale)
        )
    }

    // MARK: - 3. Filotaxis Fibonacci (220 Golden-Angle Seeds + Harmonic Ripples + Parastichy Threads)

    private func drawFibonacci(
        context: inout GraphicsContext,
        center: CGPoint,
        safeR: Double,
        maxGlowR: Double,
        expansion: Double,
        time: Double,
        isComplete: Bool,
        strokeScale: CGFloat,
        pal: Palette
    ) {
        let currentR = safeR * (0.35 + 0.65 * expansion)
        let rx = sin(time * 0.24) * 0.36 + 0.16
        let ry = time * 0.38 + expansion * 0.52

        // Bounded soft seed heart glow
        let glowR = min(maxGlowR, currentR * 1.15)
        let coreGrad = Gradient(stops: [
            .init(color: pal.color(pal.ochre, alpha: (pal.isDark ? 0.36 : 0.22) + 0.16 * expansion), location: 0.0),
            .init(color: pal.color(pal.sage, alpha: 0.14 + 0.14 * expansion), location: 0.52),
            .init(color: .clear, location: 1.0),
        ])
        context.fill(
            Path(ellipseIn: CGRect(x: center.x - glowR, y: center.y - glowR, width: glowR * 2, height: glowR * 2)),
            with: .radialGradient(coreGrad, center: center, startRadius: 2, endRadius: glowR)
        )

        let seeds = KineticBreathingGeometry.fibonacciSeeds
        var projected: [(pt: ProjectedKineticPoint, tone: Int, idx: Int)] = []
        projected.reserveCapacity(seeds.count)

        for (idx, seed) in seeds.enumerated() {
            let harmonic = 1.0 + sin(seed.latitude * 4.0 - time * 1.85) * cos(seed.longitude * 2.0 + time * 0.85) * (0.035 + 0.085 * expansion)
            let twist = (seed.normalizedIndex - 0.5) * (1.0 - expansion) * 1.05
            let r3 = seed.base.rotated(rx: 0, ry: twist).rotated(rx: rx, ry: ry)
            let pt = KineticBreathingGeometry.project(r3, center: center, radius: currentR * harmonic)
            projected.append((pt, seed.toneIndex, idx))
        }

        // Golden-ratio spiral parastichy filaments (13-step and 21-step) emerging as the sphere blooms
        let threadBaseAlpha = 0.08 + 0.34 * expansion
        let strideStep = isCompactPreview ? 3 : 2
        for (parastichyStep, rgb, lw) in [(13, pal.sage, CGFloat(0.95)), (21, pal.ochre, CGFloat(0.75))] {
            var i = 0
            while i < projected.count - parastichyStep {
                let a = projected[i].pt
                let c = projected[i + parastichyStep].pt
                let depth = (a.z + c.z) * 0.5
                if depth > -0.32 {
                    let da = min(1.0, max(0.0, (depth + 0.52) / 1.48))
                    var line = Path()
                    line.move(to: CGPoint(x: a.x, y: a.y))
                    line.addLine(to: CGPoint(x: c.x, y: c.y))
                    context.stroke(
                        line,
                        with: .color(pal.color(isComplete ? pal.ochre : rgb, alpha: da * threadBaseAlpha)),
                        style: StrokeStyle(lineWidth: lw * strokeScale, lineCap: .round)
                    )
                }
                i += strideStep
            }
        }

        // Depth-sorted luminous golden seeds with foreground bokeh halos
        let sorted = projected.sorted { $0.pt.z < $1.pt.z }
        for item in sorted {
            let da = item.pt.depthAlpha
            let rgb = isComplete
                ? pal.ochre
                : (item.tone == 0 ? pal.sage : (item.tone == 1 ? pal.ochre : pal.terra))
            let dotR = CGFloat((1.05 + da * 2.35) * (0.76 + 0.44 * expansion)) * strokeScale

            if !isCompactPreview, da > 0.68, item.idx % 4 == 0 {
                let haloR = dotR * 2.3
                context.fill(
                    Path(ellipseIn: CGRect(x: item.pt.x - haloR, y: item.pt.y - haloR, width: haloR * 2, height: haloR * 2)),
                    with: .color(pal.color(rgb, alpha: da * (pal.isDark ? 0.22 : 0.14)))
                )
            }

            context.fill(
                Path(ellipseIn: CGRect(x: item.pt.x - dotR, y: item.pt.y - dotR, width: dotR * 2, height: dotR * 2)),
                with: .color(pal.color(rgb, alpha: da * (0.52 + 0.44 * expansion)))
            )

            if !isCompactPreview, da > 0.80, item.idx % 6 == 0 {
                let glintR = dotR * 0.42
                context.fill(
                    Path(ellipseIn: CGRect(x: item.pt.x - glintR, y: item.pt.y - glintR, width: glintR * 2, height: glintR * 2)),
                    with: .color(pal.color(pal.ivory, alpha: da * 0.78))
                )
            }
        }
    }

    // MARK: - 4. Nudo Toroidal 3D (Sculptural Braided (3,5) Torus Knot + Traveling Light Pulses)

    private func drawTorusKnot(
        context: inout GraphicsContext,
        center: CGPoint,
        safeR: Double,
        maxGlowR: Double,
        expansion: Double,
        time: Double,
        isComplete: Bool,
        strokeScale: CGFloat,
        pal: Palette
    ) {
        let samples = isCompactPreview ? 130 : 210
        let currentR = safeR * (0.44 + 0.56 * expansion)
        let rx = sin(time * 0.26) * 0.52 + 0.34
        let ry = time * 0.40
        let rz = cos(time * 0.20) * 0.24

        // Bounded sculptural glow
        let glowR = min(maxGlowR, currentR * 1.15)
        let coreGrad = Gradient(stops: [
            .init(color: pal.color(pal.ochre, alpha: (pal.isDark ? 0.30 : 0.18) + 0.18 * expansion), location: 0.0),
            .init(color: pal.color(pal.sage, alpha: 0.14 + 0.12 * expansion), location: 0.56),
            .init(color: .clear, location: 1.0),
        ])
        context.fill(
            Path(ellipseIn: CGRect(x: center.x - glowR, y: center.y - glowR, width: glowR * 2, height: glowR * 2)),
            with: .radialGradient(coreGrad, center: center, startRadius: 2, endRadius: glowR)
        )

        let strands: [(offset: Double, rgb: (Double, Double, Double), widthScale: CGFloat)] = [
            (0.0, pal.sage, 1.24),
            ((Double.pi * 2.0) / 3.0, pal.ochre, 1.06),
            ((Double.pi * 4.0) / 3.0, pal.terra, 0.92),
        ]

        struct KnotSeg {
            let a: ProjectedKineticPoint
            let c: ProjectedKineticPoint
            let depth: Double
            let rgb: (Double, Double, Double)
            let widthScale: CGFloat
            let pulse: Double
        }

        var segments: [KnotSeg] = []
        segments.reserveCapacity(strands.count * samples)

        for (sIdx, strand) in strands.enumerated() {
            var pts: [ProjectedKineticPoint] = []
            pts.reserveCapacity(samples + 1)

            for i in 0...samples {
                let u = (Double(i) / Double(samples)) * Double.pi * 2.0
                let p3 = KineticBreathingGeometry.torusKnotPoint(
                    u: u,
                    strandOffset: strand.offset,
                    time: time,
                    expansion: expansion,
                    rx: rx,
                    ry: ry,
                    rz: rz
                )
                pts.append(KineticBreathingGeometry.project(p3, center: center, radius: currentR))
            }

            for i in 0..<samples {
                let rawPos = (Double(i) / Double(samples)) - time * 0.16 - Double(sIdx) * 0.33
                let tPos = (rawPos.truncatingRemainder(dividingBy: 1.0) + 1.0).truncatingRemainder(dividingBy: 1.0)
                let wave = max(0.0, cos((tPos - 0.5) * Double.pi * 2.0))
                let pulse = pow(wave, 6.0)
                segments.append(
                    KnotSeg(
                        a: pts[i],
                        c: pts[i + 1],
                        depth: (pts[i].z + pts[i + 1].z) * 0.5,
                        rgb: isComplete ? pal.ochre : strand.rgb,
                        widthScale: strand.widthScale,
                        pulse: pulse
                    )
                )
            }
        }

        segments.sort { $0.depth < $1.depth }

        for seg in segments {
            let da = min(1.0, max(0.14, (seg.depth + 1.15) / 2.12))
            let alpha = da * (0.42 + 0.42 * expansion) + seg.pulse * 0.38
            let lw = (CGFloat(1.05 + da * 2.25) * seg.widthScale + CGFloat(seg.pulse * 1.4)) * strokeScale

            var path = Path()
            path.move(to: CGPoint(x: seg.a.x, y: seg.a.y))
            path.addLine(to: CGPoint(x: seg.c.x, y: seg.c.y))

            if !isCompactPreview, da > 0.52 || seg.pulse > 0.45 {
                context.stroke(
                    path,
                    with: .color(pal.color(seg.rgb, alpha: min(0.32, alpha * 0.34))),
                    style: StrokeStyle(lineWidth: lw * 2.3, lineCap: .round)
                )
            }

            let strokeColor = seg.pulse > 0.55
                ? pal.color(pal.ivory, alpha: min(0.95, alpha))
                : pal.color(seg.rgb, alpha: alpha)
            context.stroke(
                path,
                with: .color(strokeColor),
                style: StrokeStyle(lineWidth: lw, lineCap: .round)
            )
        }
    }
}
