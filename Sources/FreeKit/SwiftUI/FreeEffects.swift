//  FreeEffects.swift
//  Composable SwiftUI visual effects, emblems, confetti canvases and floating callouts
//  built around FreeKit's five-colour palette. All motion honours Reduce Motion.

import SwiftUI

// MARK: - Shared canvas paths

/// Reusable geometric paths for FreeKit `Canvas` effects.
public enum FreeCanvasPaths {
    /// A crisp 4-point sparkle star centred at the origin.
    public static func fourPointStar(radius r: CGFloat, innerRatio: CGFloat = 0.30) -> Path {
        let inner = r * innerRatio
        var path = Path()
        path.move(to: CGPoint(x: 0, y: -r))
        path.addLine(to: CGPoint(x: inner, y: -inner))
        path.addLine(to: CGPoint(x: r, y: 0))
        path.addLine(to: CGPoint(x: inner, y: inner))
        path.addLine(to: CGPoint(x: 0, y: r))
        path.addLine(to: CGPoint(x: -inner, y: inner))
        path.addLine(to: CGPoint(x: -r, y: 0))
        path.addLine(to: CGPoint(x: -inner, y: -inner))
        path.closeSubpath()
        return path
    }
}

// MARK: - Sheen sweep & urgency rim

/// Subtle diagonal specular sheen sweeping periodically across a primary CTA capsule.
public struct FreeSheenSweepOverlay: View {
    public var cycleDuration: Double
    public var sweepStart: Double
    public var sweepDuration: Double

    public init(cycleDuration: Double = 2.8, sweepStart: Double = 1.6, sweepDuration: Double = 0.75) {
        self.cycleDuration = cycleDuration
        self.sweepStart = sweepStart
        self.sweepDuration = sweepDuration
    }

    public var body: some View {
        TimelineView(.animation) { timeline in
            let cycle = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: cycleDuration)
            let progress = min(1.0, max(0.0, (cycle - sweepStart) / sweepDuration))
            GeometryReader { proxy in
                let travel = proxy.size.width + 120
                let x = -60 + travel * progress
                if progress > 0, progress < 1 {
                    Rectangle()
                        .fill(
                            LinearGradient(
                                colors: [.clear, Color.white.opacity(0.32), .clear],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: 70)
                        .rotationEffect(.degrees(20))
                        .offset(x: x)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Breathing rim glow placed around a game board or stage when time or moves become critical.
public struct FreeUrgencyRim: View {
    public let cornerRadius: CGFloat
    public var color: Color
    public var lineWidth: CGFloat

    public init(cornerRadius: CGFloat, color: Color = .freeCoral, lineWidth: CGFloat = 3.0) {
        self.cornerRadius = cornerRadius
        self.color = color
        self.lineWidth = lineWidth
    }

    public var body: some View {
        TimelineView(.animation) { timeline in
            let pulse = (sin(timeline.date.timeIntervalSinceReferenceDate * 8.0) + 1) * 0.5
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(color.opacity(0.28 + 0.48 * pulse), lineWidth: lineWidth)
                .shadow(color: color.opacity(0.32 * pulse), radius: 10)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Ambient & celebratory canvases

/// Living full-screen backdrop canvas: gently drifting translucent FreeKit tiles for
/// standard summary screens, or a 5-colour celebratory confetti & star fountain.
public struct FreeBackdropCanvas: View {
    public enum Style: Sendable {
        case ambient
        case celebration
    }

    public let style: Style
    @State private var startTime = Date.now

    private static let palette: [Color] = [
        .freeCoral, .freeSun, .freeMint, .freeOcean, .freePieceStrong,
    ]

    public init(style: Style) {
        self.style = style
    }

    public var body: some View {
        let isCelebration = style == .celebration
        TimelineView(.animation) { timeline in
            let t = max(0, timeline.date.timeIntervalSince(startTime))
            Canvas { context, size in
                guard size.width > 0, size.height > 0 else { return }
                let count = isCelebration ? 42 : 18

                for i in 0..<count {
                    let seed = Double(i)
                    let color = Self.palette[i % Self.palette.count]
                    let fracX = pseudoRandom(i, salt: 1)
                    let speed = isCelebration
                        ? (0.16 + 0.20 * pseudoRandom(i, salt: 2))
                        : (0.045 + 0.055 * pseudoRandom(i, salt: 2))
                    let phase = pseudoRandom(i, salt: 3)
                    let rawProgress = (phase + t * speed).truncatingRemainder(dividingBy: 1.0)
                    let yProgress = isCelebration ? rawProgress : (1.0 - rawProgress)

                    let swayAmp: CGFloat = isCelebration ? 26 : 16
                    let sway = sin(t * (1.2 + pseudoRandom(i, salt: 4) * 1.4) + seed) * swayAmp
                    let x = fracX * size.width + sway
                    let y = -40 + (size.height + 80) * yProgress

                    let tileSize: CGFloat = isCelebration
                        ? (8 + 10 * pseudoRandom(i, salt: 5))
                        : (18 + 24 * pseudoRandom(i, salt: 5))
                    let spin = (i.isMultiple(of: 2) ? 1.0 : -1.0) * (isCelebration ? 2.2 : 0.35) * t + seed

                    let edgeFade = min(1.0, min(yProgress * 6.0, (1.0 - yProgress) * 6.0))
                    let alpha = (isCelebration ? 0.68 : 0.14) * max(0, edgeFade)

                    var tileContext = context
                    tileContext.translateBy(x: x, y: y)
                    tileContext.rotate(by: .radians(spin))
                    let rect = CGRect(x: -tileSize / 2, y: -tileSize / 2, width: tileSize, height: tileSize)

                    if isCelebration, i % 4 == 0 {
                        let star = FreeCanvasPaths.fourPointStar(radius: tileSize * 0.62)
                        tileContext.fill(star, with: .color(color.opacity(alpha * 1.15)))
                    } else if isCelebration, i % 4 == 1 {
                        let ribbon = CGRect(
                            x: -tileSize * 0.65,
                            y: -tileSize * 0.32,
                            width: tileSize * 1.3,
                            height: tileSize * 0.64
                        )
                        tileContext.fill(
                            Path(roundedRect: ribbon, cornerRadius: tileSize * 0.2, style: .continuous),
                            with: .color(color.opacity(alpha))
                        )
                    } else {
                        tileContext.fill(
                            Path(roundedRect: rect, cornerRadius: tileSize * 0.24, style: .continuous),
                            with: .color(color.opacity(alpha))
                        )
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func pseudoRandom(_ index: Int, salt: Int) -> Double {
        let h = ((index &+ 1) &* 73_856_093) ^ ((salt &+ 1) &* 19_349_663)
        return Double(abs(h) % 10_000) / 10_000.0
    }
}

/// High-energy celebration canvas for level-clear or win cards: spinning sunburst wedges,
/// expanding double impact shockwaves, and a 5-colour radial confetti fountain.
public struct FreeCelebrationCanvas: View {
    public let elapsed: Double

    private static let palette: [Color] = [
        .freeCoral, .freeSun, .freeMint, .freeOcean, .freeCloud50,
    ]

    public init(elapsed: Double) {
        self.elapsed = elapsed
    }

    public var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height * 0.42)
            let maxDim = max(size.width, size.height)

            // 1. Slowly spinning luminous sunburst wedges
            let wedgeCount = 12
            let spin = elapsed * 0.55
            for i in 0..<wedgeCount {
                let startAngle = spin + Double(i) * (2.0 * .pi / Double(wedgeCount))
                let sweep = (2.0 * .pi / Double(wedgeCount)) * 0.42
                var wedge = Path()
                wedge.move(to: center)
                wedge.addArc(
                    center: center,
                    radius: maxDim * 0.9,
                    startAngle: .radians(startAngle),
                    endAngle: .radians(startAngle + sweep),
                    clockwise: false
                )
                wedge.closeSubpath()
                context.fill(wedge, with: .color(Color.white.opacity(0.11)))
            }

            // 2. Expanding double shockwave rings on impact
            for ring in 0..<2 {
                let t = elapsed - Double(ring) * 0.08
                guard t > 0, t < 0.65 else { continue }
                let p = t / 0.65
                let ease = 1.0 - pow(1.0 - p, 3)
                let radius = 24 + maxDim * 0.58 * ease
                let alpha = (1.0 - p) * (1.0 - p) * (ring == 0 ? 0.65 : 0.45)
                let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
                context.stroke(
                    Path(ellipseIn: rect),
                    with: .color(ring == 0 ? Color.white.opacity(alpha) : Color.freeSun.opacity(alpha)),
                    lineWidth: max(1.5, 9.0 * (1.0 - p))
                )
            }

            // 3. Explosive 5-colour confetti fountain radiating from center + fluttering down
            let particleCount = 38
            for i in 0..<particleCount {
                let color = Self.palette[i % Self.palette.count]
                let angle = (Double(i) / Double(particleCount)) * 2.0 * .pi + pseudo(i, salt: 1) * 0.35
                let speed = maxDim * (0.40 + 0.45 * pseudo(i, salt: 2))
                let delay = pseudo(i, salt: 3) * 0.14
                let local = elapsed - delay
                guard local > 0 else { continue }

                let drag = 1.0 - exp(-local * 2.4)
                let dx = cos(angle) * speed * drag * 0.62
                let dy = sin(angle) * speed * drag * 0.56 + 145.0 * local * local
                let sway = sin(local * (4.0 + pseudo(i, salt: 4) * 4.0) + Double(i)) * 8.0

                let x = center.x + dx + sway
                let y = center.y + dy
                guard x > -30, x < size.width + 30, y > -30, y < size.height + 30 else { continue }

                let fade = max(0, min(1.0, (2.2 - local) / 0.55))
                let baseSize: CGFloat = 7.5 + 8.5 * pseudo(i, salt: 5)
                let rot = (i.isMultiple(of: 2) ? 1.0 : -1.0) * (3.5 + pseudo(i, salt: 6) * 4.5) * local

                var ctx = context
                ctx.translateBy(x: x, y: y)
                ctx.rotate(by: .radians(rot))
                ctx.opacity = fade * 0.92

                switch i % 3 {
                case 0:
                    let star = FreeCanvasPaths.fourPointStar(radius: baseSize * 0.68, innerRatio: 0.32)
                    ctx.fill(star, with: .color(color))
                case 1:
                    let ribbon = CGRect(
                        x: -baseSize * 0.72,
                        y: -baseSize * 0.32,
                        width: baseSize * 1.44,
                        height: baseSize * 0.64
                    )
                    ctx.fill(Path(roundedRect: ribbon, cornerRadius: baseSize * 0.2, style: .continuous), with: .color(color))
                default:
                    let tile = CGRect(x: -baseSize * 0.5, y: -baseSize * 0.5, width: baseSize, height: baseSize)
                    ctx.fill(Path(roundedRect: tile, cornerRadius: baseSize * 0.24, style: .continuous), with: .color(color))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func pseudo(_ index: Int, salt: Int) -> Double {
        let h = ((index &+ 1) &* 73_856_093) ^ ((salt &+ 1) &* 19_349_663)
        return Double(abs(h) % 10_000) / 10_000.0
    }
}

/// Pulsing radar/clock rings + 12 radial tick marks for timed or constraint notice cards.
public struct FreeRadarCanvas: View {
    public let elapsed: Double

    public init(elapsed: Double) {
        self.elapsed = elapsed
    }

    public var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height * 0.34)
            let maxDim = max(size.width, size.height)

            // 1. Subtle 12-hour clock tick marks
            let tickRadius = maxDim * 0.34
            for i in 0..<12 {
                let angle = Double(i) * (2.0 * .pi / 12.0) - .pi / 2
                let isQuarter = i.isMultiple(of: 3)
                let len: CGFloat = isQuarter ? 16 : 9
                var tick = Path()
                tick.move(to: CGPoint(x: center.x + cos(angle) * tickRadius, y: center.y + sin(angle) * tickRadius))
                tick.addLine(to: CGPoint(x: center.x + cos(angle) * (tickRadius + len), y: center.y + sin(angle) * (tickRadius + len)))
                context.stroke(
                    tick,
                    with: .color(Color.white.opacity(isQuarter ? 0.30 : 0.16)),
                    style: StrokeStyle(lineWidth: isQuarter ? 3.5 : 2.0, lineCap: .round)
                )
            }

            // 2. Repeating expanding radar rings
            for ring in 0..<3 {
                let phase = (elapsed * 1.15 + Double(ring) * 0.33).truncatingRemainder(dividingBy: 1.0)
                let radius = 34 + maxDim * 0.48 * phase
                let alpha = (1.0 - phase) * (1.0 - phase) * 0.45
                let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
                context.stroke(
                    Path(ellipseIn: rect),
                    with: .color(ring == 0 ? Color.freeSun.opacity(alpha) : Color.white.opacity(alpha)),
                    lineWidth: max(1.5, 5.5 * (1.0 - phase))
                )
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Hero emblems

/// Celebratory crown medallion with slowly rotating geometric sunburst rays (for high scores and wins).
public struct FreeCrownEmblem: View {
    public let useDynamic: Bool
    public var symbol: String

    public init(useDynamic: Bool, symbol: String = "crown.fill") {
        self.useDynamic = useDynamic
        self.symbol = symbol
    }

    public var body: some View {
        ZStack {
            if useDynamic {
                TimelineView(.animation) { timeline in
                    let angle = timeline.date.timeIntervalSinceReferenceDate * 0.45
                    Canvas { context, size in
                        let center = CGPoint(x: size.width / 2, y: size.height / 2)
                        let rayCount = 12
                        for i in 0..<rayCount {
                            let theta = angle + Double(i) * (2.0 * .pi / Double(rayCount))
                            let inner: CGFloat = 34
                            let outer: CGFloat = i.isMultiple(of: 2) ? 54 : 46
                            var ray = Path()
                            ray.move(to: CGPoint(x: center.x + cos(theta) * inner, y: center.y + sin(theta) * inner))
                            ray.addLine(to: CGPoint(x: center.x + cos(theta) * outer, y: center.y + sin(theta) * outer))
                            let color: Color = i.isMultiple(of: 2) ? .freeSun : .freeCoral
                            context.stroke(
                                ray,
                                with: .color(color.opacity(0.65)),
                                style: StrokeStyle(lineWidth: 3.5, lineCap: .round)
                            )
                        }
                    }
                }
                .frame(width: 112, height: 112)
            }

            Circle()
                .fill(
                    LinearGradient(
                        colors: [.freeSun, .freeCoral],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 68, height: 68)
                .shadow(color: Color.freeSun.opacity(0.55), radius: 16, y: 4)

            Image(systemName: symbol)
                .font(.system(size: 30, weight: .bold))
                .foregroundStyle(.freeOnSun)
        }
        .accessibilityHidden(true)
    }
}

/// Playful 4-tile FreeKit mosaic emblem for standard end-of-run screens.
public struct FreeMosaicEmblem: View {
    public let isHighlighted: Bool
    public let useDynamic: Bool

    @State private var settled = false

    private let colors: [Color] = [.freeCoral, .freeSun, .freeMint, .freeOcean]

    public init(isHighlighted: Bool = false, useDynamic: Bool = true) {
        self.isHighlighted = isHighlighted
        self.useDynamic = useDynamic
    }

    public var body: some View {
        ZStack {
            VStack(spacing: 5) {
                HStack(spacing: 5) {
                    tileView(index: 0)
                    tileView(index: 1)
                }
                HStack(spacing: 5) {
                    tileView(index: 2)
                    tileView(index: 3)
                }
            }
            .rotationEffect(.degrees(settled ? (isHighlighted ? -6 : 6) : -14))

            if isHighlighted {
                Image(systemName: "sparkles")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.freeSun)
                    .offset(x: 30, y: -26)
            }
        }
        .onAppear {
            withAnimation(useDynamic ? .spring(duration: 0.55, bounce: 0.45) : .none) {
                settled = true
            }
        }
        .accessibilityHidden(true)
    }

    private func tileView(index: Int) -> some View {
        RoundedRectangle(cornerRadius: 7, style: .continuous)
            .fill(colors[index])
            .frame(width: 24, height: 24)
            .scaleEffect(settled ? 1 : 0.4)
            .animation(
                useDynamic ? .spring(duration: 0.45, bounce: 0.48).delay(Double(index) * 0.06) : .none,
                value: settled
            )
    }
}

// MARK: - Floating milestone / score callout

/// Punchy floating points or milestone callout that pops in, floats upward, and fades out.
public struct FreeFloatingCallout: View {
    public let badgeText: String?
    public let valueText: String
    public let isEmphasized: Bool
    public let tiltDegrees: Double

    @State private var appeared = false
    @State private var fading = false

    public init(
        badgeText: String? = nil,
        valueText: String,
        isEmphasized: Bool = false,
        tiltDegrees: Double = 2.0
    ) {
        self.badgeText = badgeText
        self.valueText = valueText
        self.isEmphasized = isEmphasized
        self.tiltDegrees = tiltDegrees
    }

    public var body: some View {
        VStack(spacing: 3) {
            if let badgeText {
                Text(badgeText)
                    .font(.system(isEmphasized ? .headline : .caption, design: .rounded, weight: .heavy))
                    .foregroundStyle(.freeOnTint)
                    .padding(.horizontal, isEmphasized ? 14 : 10)
                    .padding(.vertical, isEmphasized ? 5 : 3)
                    .background(.freeTint, in: .capsule)
            }

            Text(valueText)
                .font(.system(isEmphasized ? .title : .title2, design: .rounded, weight: .heavy).monospacedDigit())
                .foregroundStyle(.freeLabel)
                .padding(.horizontal, 13)
                .padding(.vertical, 4)
                .background(.freeCanvas.opacity(0.95), in: .capsule)
        }
        .shadow(color: .black.opacity(0.16), radius: 10, y: 5)
        .rotationEffect(appeared ? .degrees(tiltDegrees) : .zero)
        .scaleEffect(appeared ? (fading ? 0.94 : (isEmphasized ? 1.18 : 1.05)) : 0.32)
        .offset(y: appeared ? (fading ? -52 : -22) : 10)
        .opacity(appeared ? (fading ? 0 : 1) : 0)
        .onAppear {
            withAnimation(.spring(duration: 0.36, bounce: 0.48)) {
                appeared = true
            }
            withAnimation(.easeOut(duration: 0.44).delay(0.50)) {
                fading = true
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
