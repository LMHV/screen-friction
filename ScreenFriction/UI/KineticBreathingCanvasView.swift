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
    public let isPaused: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    public init(
        style: BreathingAnimationStyle,
        startedAt: Date,
        holdSeconds: Int? = nil,
        isEmergency: Bool = false,
        isCompactPreview: Bool = false,
        isPaused: Bool = false
    ) {
        self.style = style
        self.startedAt = startedAt
        self.holdSeconds = holdSeconds
        self.isEmergency = isEmergency
        self.isCompactPreview = isCompactPreview
        self.isPaused = isPaused
    }

    private struct Palette {
        let sage: (Double, Double, Double)
        let ochre: (Double, Double, Double)
        let terra: (Double, Double, Double)
        /// Warm bright highlight for luminous cores & foreground specular glints in both schemes.
        let specular: (Double, Double, Double)
        /// High-contrast accent for fine iris rings and torus traveling pulses.
        let inkAccent: (Double, Double, Double)
        let isDark: Bool

        func color(_ rgb: (Double, Double, Double), alpha: Double) -> Color {
            Color(
                red: rgb.0,
                green: rgb.1,
                blue: rgb.2,
                opacity: min(1.0, max(0.0, alpha))
            )
        }

        func blend(
            _ from: (Double, Double, Double),
            toward to: (Double, Double, Double),
            amount: Double
        ) -> (Double, Double, Double) {
            let t = min(1.0, max(0.0, amount))
            return (
                from.0 + (to.0 - from.0) * t,
                from.1 + (to.1 - from.1) * t,
                from.2 + (to.2 - from.2) * t
            )
        }
    }

    private var palette: Palette {
        let warmSpecular: (Double, Double, Double) = (250 / 255, 247 / 255, 236 / 255)
        if colorScheme == .dark {
            if isEmergency {
                return Palette(
                    sage: (200 / 255, 125 / 255, 102 / 255),
                    ochre: (214 / 255, 174 / 255, 104 / 255),
                    terra: (168 / 255, 184 / 255, 146 / 255),
                    specular: warmSpecular,
                    inkAccent: warmSpecular,
                    isDark: true
                )
            }
            return Palette(
                sage: (156 / 255, 175 / 255, 136 / 255),
                ochre: (201 / 255, 167 / 255, 98 / 255),
                terra: (200 / 255, 125 / 255, 102 / 255),
                specular: warmSpecular,
                inkAccent: warmSpecular,
                isDark: true
            )
        } else {
            if isEmergency {
                return Palette(
                    sage: (158 / 255, 71 / 255, 47 / 255),
                    ochre: (136 / 255, 96 / 255, 24 / 255),
                    terra: (78 / 255, 103 / 255, 61 / 255),
                    specular: warmSpecular,
                    inkAccent: (72 / 255, 42 / 255, 32 / 255),
                    isDark: false
                )
            }
            return Palette(
                sage: (78 / 255, 103 / 255, 61 / 255),
                ochre: (126 / 255, 92 / 255, 23 / 255),
                terra: (158 / 255, 71 / 255, 47 / 255),
                specular: warmSpecular,
                inkAccent: (42 / 255, 52 / 255, 34 / 255),
                isDark: false
            )
        }
    }

    public var body: some View {
        TimelineView(.animation(paused: reduceMotion || isPaused)) { timeline in
            Canvas { context, size in
                guard size.width > 2, size.height > 2 else { return }

                let elapsed = reduceMotion
                    ? 2.6
                    : max(0.0, timeline.date.timeIntervalSince(startedAt))

                let effectiveStyle: BreathingAnimationStyle
                if style == .random {
                    // Rotate every 3.5 s in Settings mini-preview so the user immediately sees Aleatoria cycle.
                    let slotPeriod = isCompactPreview ? 3.5 : BreathingModel.cycleSeconds
                    let cycleSlot = Int(floor(elapsed / slotPeriod))
                    let styles = BreathingAnimationStyle.concreteStyles
                    effectiveStyle = styles[abs(cycleSlot) % styles.count]
                } else {
                    effectiveStyle = style
                }

                let expansion: Double
                let completionBlend: Double
                if reduceMotion {
                    expansion = 0.68
                    completionBlend = 0.0
                } else if let holdSeconds {
                    let clampedHold = Double(CountdownModel.clampSeconds(holdSeconds))
                    if elapsed < clampedHold {
                        let snap = BreathingModel.snapshot(
                            startedAt: startedAt,
                            now: timeline.date,
                            durationSeconds: holdSeconds
                        )
                        expansion = snap.expansion
                        completionBlend = 0.0
                    } else {
                        // Smooth 0.45 s settle from terminal breath expansion toward calm 0.42 (no 1-frame pop).
                        let terminal = BreathingModel.snapshot(
                            startedAt: startedAt,
                            now: startedAt.addingTimeInterval(max(0.0, clampedHold - 0.001)),
                            durationSeconds: holdSeconds
                        ).expansion
                        let rawT = min(1.0, max(0.0, (elapsed - clampedHold) / 0.45))
                        let smooth = rawT * rawT * (3.0 - 2.0 * rawT)
                        expansion = terminal + (0.42 - terminal) * smooth
                        completionBlend = smooth
                    }
                } else {
                    let cycleOffset = elapsed.truncatingRemainder(dividingBy: BreathingModel.cycleSeconds)
                    let loopSnap = BreathingModel.snapshot(
                        startedAt: startedAt,
                        now: startedAt.addingTimeInterval(cycleOffset),
                        durationSeconds: 60
                    )
                    expansion = loopSnap.expansion
                    completionBlend = 0.0
                }

                let margin: CGFloat = isCompactPreview ? 7 : 14
                let safeR = KineticBreathingGeometry.safeBaseRadius(
                    for: effectiveStyle,
                    in: size,
                    margin: margin
                )
                let center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
                let maxGlowR = max(2.0, Double(min(size.width, size.height)) * 0.47)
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
                        completionBlend: completionBlend,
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
                        completionBlend: completionBlend,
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
                        completionBlend: completionBlend,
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
                        completionBlend: completionBlend,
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
        completionBlend: Double,
        strokeScale: CGFloat,
        pal: Palette
    ) {
        let rot = KineticRotation3D(rx: sin(time * 0.30) * 0.42 + 0.22, ry: time * 0.44)
        let currentR = safeR * (0.40 + 0.60 * expansion)
        let hingeR = currentR * (0.48 + 0.46 * expansion)
        let innerHubR = currentR * (0.28 + 0.20 * expansion)

        // Soft bounded core glow (warm luminous center in both Light and Dark modes)
        let glowR = min(maxGlowR, max(2.0, currentR * 1.18))
        let coreGrad = Gradient(stops: [
            .init(color: pal.color(pal.specular, alpha: pal.isDark ? (0.46 + 0.22 * expansion) : (0.55 + 0.20 * expansion)), location: 0.0),
            .init(color: pal.color(pal.ochre, alpha: (pal.isDark ? 0.30 : 0.24) + 0.14 * expansion), location: 0.34),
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
                let rFace = rot.apply(to: faceDir)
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
        let rotVerts = KineticBreathingGeometry.icosahedronVertices.map { rot.apply(to: $0) }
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
            let baseRgb = item.index % 3 == 0 ? pal.sage : (item.index % 3 == 1 ? pal.ochre : pal.terra)
            let rgb = pal.blend(baseRgb, toward: pal.ochre, amount: completionBlend)

            var vPath = Path()
            vPath.move(to: CGPoint(x: item.a.x, y: item.a.y))
            vPath.addLine(to: CGPoint(x: item.mid.x, y: item.mid.y))
            vPath.addLine(to: CGPoint(x: item.c.x, y: item.c.y))

            let baseWidth = CGFloat(1.3 + da * 2.1) * strokeScale

            if !isCompactPreview, da > 0.45 {
                context.stroke(
                    vPath,
                    with: .color(pal.color(rgb, alpha: da * (0.14 + 0.14 * expansion))),
                    style: StrokeStyle(lineWidth: baseWidth * 2.4, lineCap: .round, lineJoin: .round)
                )
            }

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
                with: .color(pal.color(pal.specular, alpha: da * (0.40 + 0.35 * expansion)))
            )
        }

        // Depth-sorted glowing vertex joint caps with bright specular highlights
        let sortedNodes = projVerts.enumerated().sorted { $0.element.z < $1.element.z }
        for (idx, node) in sortedNodes {
            let da = node.depthAlpha
            let capR = CGFloat(2.4 + da * 3.0) * strokeScale
            let baseRgb = idx % 2 == 0 ? pal.terra : pal.ochre
            let rgb = pal.blend(baseRgb, toward: pal.ochre, amount: completionBlend)

            let haloR = capR * 1.9
            context.fill(
                Path(ellipseIn: CGRect(x: node.x - haloR, y: node.y - haloR, width: haloR * 2, height: haloR * 2)),
                with: .color(pal.color(rgb, alpha: da * (pal.isDark ? 0.24 : 0.15)))
            )

            context.fill(
                Path(ellipseIn: CGRect(x: node.x - capR, y: node.y - capR, width: capR * 2, height: capR * 2)),
                with: .color(pal.color(rgb, alpha: da * 0.94))
            )

            if da > 0.55 {
                let glintR = capR * 0.38
                let gx = node.x - capR * 0.24
                let gy = node.y - capR * 0.24
                context.fill(
                    Path(ellipseIn: CGRect(x: gx - glintR, y: gy - glintR, width: glintR * 2, height: glintR * 2)),
                    with: .color(pal.color(pal.specular, alpha: da * 0.78))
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
        completionBlend: Double,
        strokeScale: CGFloat,
        pal: Palette
    ) {
        let baseR = safeR * (0.38 + 0.62 * expansion)
        let globalRot = KineticRotation3D(rx: sin(time * 0.25) * 0.38, ry: 0)
        let ryGlobal = time * 0.36

        let glowR = min(maxGlowR, max(2.0, baseR * 1.24))
        let coreGrad = Gradient(stops: [
            .init(color: pal.color(pal.ochre, alpha: (pal.isDark ? 0.42 : 0.24) + 0.18 * expansion), location: 0.0),
            .init(color: pal.color(pal.sage, alpha: 0.20 + 0.14 * expansion), location: 0.46),
            .init(color: pal.color(pal.terra, alpha: 0.06 + 0.06 * expansion), location: 0.78),
            .init(color: .clear, location: 1.0),
        ])
        context.fill(
            Path(ellipseIn: CGRect(x: center.x - glowR, y: center.y - glowR, width: glowR * 2, height: glowR * 2)),
            with: .radialGradient(coreGrad, center: center, startRadius: 1, endRadius: glowR)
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

        let steps = isCompactPreview ? 26 : 36
        let rings = KineticBreathingGeometry.fluidRings
        var segments: [RibbonSeg] = []
        segments.reserveCapacity(rings.count * steps)
        var dots: [NodeDot] = []
        dots.reserveCapacity(rings.count * 6)

        for ring in rings {
            let shellFactor = 0.66 + (Double(ring.shellIndex) / Double(max(1, rings.count - 1))) * (0.14 + 0.26 * expansion)
            let shellR = baseR * shellFactor
            let phaseRot = time * ring.speed
            let ringRot = KineticRotation3D(
                rx: ring.tiltX + expansion * 0.34,
                ry: ryGlobal + Double(ring.shellIndex) * 0.22,
                rz: ring.tiltZ
            )
            var pts: [ProjectedKineticPoint] = []
            pts.reserveCapacity(steps + 1)

            for s in 0...steps {
                let angle = (Double(s) / Double(steps)) * Double.pi * 2.0 + phaseRot
                let wave = 1.0 + sin(angle * 3.0 + time * 1.35 + Double(ring.shellIndex)) * (0.04 + 0.05 * expansion)
                let raw = KineticPoint3D(cos(angle) * wave, sin(angle) * wave, 0.0)
                let final3 = globalRot.apply(to: ringRot.apply(to: raw))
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
            let baseRgb = seg.toneIndex == 0 ? pal.sage : (seg.toneIndex == 1 ? pal.ochre : pal.terra)
            let rgb = pal.blend(baseRgb, toward: pal.ochre, amount: completionBlend)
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
            let baseRgb = dot.toneIndex == 0 ? pal.sage : (dot.toneIndex == 1 ? pal.ochre : pal.terra)
            let rgb = pal.blend(baseRgb, toward: pal.ochre, amount: completionBlend)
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

        let seedR = CGFloat(4.0 + 5.5 * expansion) * strokeScale
        context.fill(
            Path(ellipseIn: CGRect(x: center.x - seedR, y: center.y - seedR, width: seedR * 2, height: seedR * 2)),
            with: .color(pal.color(pal.ochre, alpha: 0.68 + 0.28 * expansion))
        )
        let irisR = seedR * 1.9
        context.stroke(
            Path(ellipseIn: CGRect(x: center.x - irisR, y: center.y - irisR, width: irisR * 2, height: irisR * 2)),
            with: .color(pal.color(pal.inkAccent, alpha: 0.24 + 0.28 * expansion)),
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
        completionBlend: Double,
        strokeScale: CGFloat,
        pal: Palette
    ) {
        let currentR = safeR * (0.35 + 0.65 * expansion)
        let globalRot = KineticRotation3D(
            rx: sin(time * 0.24) * 0.36 + 0.16,
            ry: time * 0.38 + expansion * 0.52
        )

        let glowR = min(maxGlowR, max(2.0, currentR * 1.15))
        let coreGrad = Gradient(stops: [
            .init(color: pal.color(pal.ochre, alpha: (pal.isDark ? 0.36 : 0.22) + 0.16 * expansion), location: 0.0),
            .init(color: pal.color(pal.sage, alpha: 0.14 + 0.14 * expansion), location: 0.52),
            .init(color: .clear, location: 1.0),
        ])
        context.fill(
            Path(ellipseIn: CGRect(x: center.x - glowR, y: center.y - glowR, width: glowR * 2, height: glowR * 2)),
            with: .radialGradient(coreGrad, center: center, startRadius: 1, endRadius: glowR)
        )

        let seeds = KineticBreathingGeometry.fibonacciSeeds
        var projected: [(pt: ProjectedKineticPoint, tone: Int, idx: Int)] = []
        projected.reserveCapacity(seeds.count)

        let twistScale = (1.0 - expansion) * 1.05
        for (idx, seed) in seeds.enumerated() {
            let harmonic = 1.0 + sin(seed.latitude * 4.0 - time * 1.85) * cos(seed.longitude * 2.0 + time * 0.85) * (0.035 + 0.085 * expansion)
            let twist = (seed.normalizedIndex - 0.5) * twistScale
            let twisted: KineticPoint3D
            if abs(twist) > 0.0001 {
                let ct = cos(twist), st = sin(twist)
                twisted = KineticPoint3D(
                    seed.base.x * ct + seed.base.z * st,
                    seed.base.y,
                    -seed.base.x * st + seed.base.z * ct
                )
            } else {
                twisted = seed.base
            }
            let r3 = globalRot.apply(to: twisted)
            let pt = KineticBreathingGeometry.project(r3, center: center, radius: currentR * harmonic)
            projected.append((pt, seed.toneIndex, idx))
        }

        let threadBaseAlpha = 0.08 + 0.34 * expansion
        let strideStep = isCompactPreview ? 3 : 2
        for (parastichyStep, baseRgb, lw) in [(13, pal.sage, CGFloat(0.95)), (21, pal.ochre, CGFloat(0.75))] {
            let rgb = pal.blend(baseRgb, toward: pal.ochre, amount: completionBlend)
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
                        with: .color(pal.color(rgb, alpha: da * threadBaseAlpha)),
                        style: StrokeStyle(lineWidth: lw * strokeScale, lineCap: .round)
                    )
                }
                i += strideStep
            }
        }

        let sorted = projected.sorted { $0.pt.z < $1.pt.z }
        for item in sorted {
            let da = item.pt.depthAlpha
            let baseRgb = item.tone == 0 ? pal.sage : (item.tone == 1 ? pal.ochre : pal.terra)
            let rgb = pal.blend(baseRgb, toward: pal.ochre, amount: completionBlend)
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
                    with: .color(pal.color(pal.specular, alpha: da * 0.80))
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
        completionBlend: Double,
        strokeScale: CGFloat,
        pal: Palette
    ) {
        let samples = isCompactPreview ? 96 : 160
        let currentR = safeR * (0.44 + 0.56 * expansion)
        let rot = KineticRotation3D(
            rx: sin(time * 0.26) * 0.52 + 0.34,
            ry: time * 0.40,
            rz: cos(time * 0.20) * 0.24
        )

        let glowR = min(maxGlowR, max(2.0, currentR * 1.15))
        let coreGrad = Gradient(stops: [
            .init(color: pal.color(pal.ochre, alpha: (pal.isDark ? 0.30 : 0.18) + 0.18 * expansion), location: 0.0),
            .init(color: pal.color(pal.sage, alpha: 0.14 + 0.12 * expansion), location: 0.56),
            .init(color: .clear, location: 1.0),
        ])
        context.fill(
            Path(ellipseIn: CGRect(x: center.x - glowR, y: center.y - glowR, width: glowR * 2, height: glowR * 2)),
            with: .radialGradient(coreGrad, center: center, startRadius: 1, endRadius: glowR)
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
            let blendedRgb = pal.blend(strand.rgb, toward: pal.ochre, amount: completionBlend)
            var pts: [ProjectedKineticPoint] = []
            pts.reserveCapacity(samples + 1)

            for i in 0...samples {
                let u = (Double(i) / Double(samples)) * Double.pi * 2.0
                let p3 = KineticBreathingGeometry.torusKnotPoint(
                    u: u,
                    strandOffset: strand.offset,
                    time: time,
                    expansion: expansion,
                    rotation: rot
                )
                pts.append(KineticBreathingGeometry.project(p3, center: center, radius: currentR))
            }

            for i in 0..<samples {
                let rawPos = (Double(i) / Double(samples)) - time * 0.16 - Double(sIdx) * 0.33
                let tPos = (rawPos.truncatingRemainder(dividingBy: 1.0) + 1.0).truncatingRemainder(dividingBy: 1.0)
                let wave = max(0.0, cos((tPos - 0.5) * Double.pi * 2.0))
                let w3 = wave * wave * wave
                let pulse = w3 * w3
                segments.append(
                    KnotSeg(
                        a: pts[i],
                        c: pts[i + 1],
                        depth: (pts[i].z + pts[i + 1].z) * 0.5,
                        rgb: blendedRgb,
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
                ? pal.color(pal.inkAccent, alpha: min(0.95, alpha))
                : pal.color(seg.rgb, alpha: alpha)
            context.stroke(
                path,
                with: .color(strokeColor),
                style: StrokeStyle(lineWidth: lw, lineCap: .round)
            )
        }
    }
}
