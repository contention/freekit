//  FreeImpactEffects.swift
//  Zero-allocation CoreGraphics particle, ring, edge-ripple and burst pool for 60 fps games.

import UIKit

/// Zero-allocation CoreGraphics visual effects pool for dynamic impact feedback:
/// - **Piece collisions:** expanding contact ring, brief specular flash, and tangential
///   sparks tinted by the colliding colours.
/// - **Wall & obstacle impacts:** directional edge-hugging inward ripple arc, soft edge
///   glow, and inward motes on hard strikes.
/// - **Standalone rings, sparks & celebratory bursts:** shockwave rings + multi-colour
///   starburst dots.
///
/// Uses fixed-capacity pre-allocated arrays with O(1) swap-remove so high-density
/// scenes stay locked at 60/120 fps without per-frame heap allocations.
public final class FreeImpactEffects {
    /// Minimum collision speeds (in points per frame) that trigger automatic impact effects.
    public static let minClackSpeed: CGFloat = 2.0
    public static let minWallSpeed: CGFloat = 1.6
    public static let maxEffectSpeed: CGFloat = 24.0

    private static let maxRings = 40
    private static let maxSparks = 96
    private static let maxFlashes = 24

    // MARK: - Pool element types

    private struct Ring {
        var center: CGPoint = .zero
        var startRadius: CGFloat = 0
        var endRadius: CGFloat = 0
        var startLineWidth: CGFloat = 0
        var color: UIColor = Free.pieceStrong
        var secondaryColor: UIColor? = nil
        var maxAlpha: CGFloat = 0
        var age: CGFloat = 0
        var duration: CGFloat = 0.25
        var isArc: Bool = false
        var arcCenterAngle: CGFloat = 0
        var arcHalfSpan: CGFloat = .pi * 0.44
    }

    private struct Spark {
        var position: CGPoint = .zero
        var velocity: CGPoint = .zero
        var drag: CGFloat = 0.90
        var startRadius: CGFloat = 2.5
        var color: UIColor = Free.pieceStrong
        var maxAlpha: CGFloat = 0.9
        var age: CGFloat = 0
        var duration: CGFloat = 0.30
        var isWhiteGlint: Bool = false
    }

    private struct Flash {
        var center: CGPoint = .zero
        var startRadius: CGFloat = 0
        var endRadius: CGFloat = 0
        var color: UIColor = .white
        var maxAlpha: CGFloat = 0
        var age: CGFloat = 0
        var duration: CGFloat = 0.12
        var isUnderPieces: Bool = false
    }

    private var rings = [Ring](repeating: Ring(), count: maxRings)
    private var ringCount = 0

    private var sparks = [Spark](repeating: Spark(), count: maxSparks)
    private var sparkCount = 0

    private var flashes = [Flash](repeating: Flash(), count: maxFlashes)
    private var flashCount = 0

    public init() {}

    /// `true` when no rings, sparks, or flashes are currently active.
    public var isEmpty: Bool {
        ringCount == 0 && sparkCount == 0 && flashCount == 0
    }

    /// Removes every active effect immediately (for example when Dynamic animations or
    /// Reduce Motion changes, or when leaving a mode).
    public func clear() {
        ringCount = 0
        sparkCount = 0
        flashCount = 0
    }

    // MARK: - Spawning

    /// Spawns a contact ring, specular flash, and tangential sparks at a piece-to-piece impact.
    public func spawnBallCollision(
        at point: CGPoint,
        normal: CGPoint,
        speed: CGFloat,
        colorA: UIColor,
        colorB: UIColor
    ) {
        guard speed >= Self.minClackSpeed else { return }
        let norm = normalized(speed, min: Self.minClackSpeed)
        let intensity = pow(norm, 0.85)

        appendRing(Ring(
            center: point,
            startRadius: 3.5,
            endRadius: 15 + 24 * intensity,
            startLineWidth: 1.5 + 1.8 * intensity,
            color: colorA,
            secondaryColor: colorB,
            maxAlpha: 0.24 + 0.44 * intensity,
            age: 0,
            duration: 0.20 + 0.14 * intensity,
            isArc: false
        ))

        appendFlash(Flash(
            center: point,
            startRadius: 3.5 + 4.5 * intensity,
            endRadius: 7 + 9 * intensity,
            color: .white,
            maxAlpha: 0.35 + 0.55 * intensity,
            age: 0,
            duration: 0.08 + 0.05 * intensity,
            isUnderPieces: false
        ))

        guard speed >= 5.0 else { return }
        let sparkStrength = min(max((speed - 5.0) / 17.0, 0), 1)
        let count = 2 + Int((sparkStrength * 4.0).rounded())
        let baseAngle = atan2(normal.x, -normal.y)

        for i in 0..<count {
            let side: CGFloat = i.isMultiple(of: 2) ? 0 : .pi
            let spread = CGFloat.random(in: -0.48...0.48)
            let angle = baseAngle + side + spread
            let sparkSpeed = (2.2 + 5.8 * sparkStrength) * CGFloat.random(in: 0.65...1.25)
            let isGlint = sparkStrength > 0.45 && i == count - 1
            let sparkColor: UIColor = isGlint ? .white : (i.isMultiple(of: 2) ? colorA : colorB)

            appendSpark(Spark(
                position: point,
                velocity: CGPoint(x: cos(angle) * sparkSpeed, y: sin(angle) * sparkSpeed),
                drag: CGFloat.random(in: 0.87...0.92),
                startRadius: isGlint ? (2.2 + 1.4 * sparkStrength) : (1.9 + 1.8 * sparkStrength),
                color: sparkColor,
                maxAlpha: isGlint ? 0.92 : (0.55 + 0.38 * sparkStrength),
                age: 0,
                duration: 0.22 + 0.18 * sparkStrength * CGFloat.random(in: 0.8...1.15),
                isWhiteGlint: isGlint
            ))
        }
    }

    /// Spawns a dampened directional edge ripple, soft contact glow, and optional inward motes
    /// at a wall or obstacle impact.
    public func spawnWallImpact(
        at point: CGPoint,
        normal: CGPoint,
        speed: CGFloat,
        color: UIColor,
        isObstacle: Bool
    ) {
        guard speed >= Self.minWallSpeed else { return }
        let norm = normalized(speed, min: Self.minWallSpeed)
        let intensity = pow(norm, 0.88)

        let inwardAngle = atan2(-normal.y, -normal.x)
        let span: CGFloat = isObstacle ? .pi * 0.46 : .pi * 0.42

        appendRing(Ring(
            center: point,
            startRadius: 4,
            endRadius: (isObstacle ? 18 : 22) + (isObstacle ? 24 : 30) * intensity,
            startLineWidth: 1.6 + 2.0 * intensity,
            color: color,
            maxAlpha: 0.22 + 0.40 * intensity,
            age: 0,
            duration: 0.22 + 0.16 * intensity,
            isArc: true,
            arcCenterAngle: inwardAngle,
            arcHalfSpan: span
        ))

        appendFlash(Flash(
            center: point,
            startRadius: 12 + 12 * intensity,
            endRadius: 24 + 28 * intensity,
            color: color,
            maxAlpha: 0.14 + 0.24 * intensity,
            age: 0,
            duration: 0.18 + 0.14 * intensity,
            isUnderPieces: true
        ))

        guard speed >= 10.0 else { return }
        let moteStrength = min(max((speed - 10.0) / 14.0, 0), 1)
        let count = 2 + Int((moteStrength * 2.0).rounded())
        for _ in 0..<count {
            let angle = inwardAngle + CGFloat.random(in: -0.95...0.95)
            let moteSpeed = (1.6 + 3.8 * moteStrength) * CGFloat.random(in: 0.7...1.2)
            appendSpark(Spark(
                position: point,
                velocity: CGPoint(x: cos(angle) * moteSpeed, y: sin(angle) * moteSpeed),
                drag: 0.89,
                startRadius: 1.6 + 1.4 * moteStrength,
                color: color,
                maxAlpha: 0.45 + 0.35 * moteStrength,
                age: 0,
                duration: 0.20 + 0.14 * moteStrength,
                isWhiteGlint: false
            ))
        }
    }

    /// Spawns a standalone expanding ring (for merge halos, pulses, or bumper hits).
    public func spawnRing(
        at point: CGPoint,
        startRadius: CGFloat,
        endRadius: CGFloat,
        lineWidth: CGFloat,
        color: UIColor,
        secondaryColor: UIColor? = nil,
        alpha: CGFloat,
        duration: CGFloat
    ) {
        appendRing(Ring(
            center: point,
            startRadius: startRadius,
            endRadius: endRadius,
            startLineWidth: lineWidth,
            color: color,
            secondaryColor: secondaryColor,
            maxAlpha: alpha,
            age: 0,
            duration: duration,
            isArc: false
        ))
    }

    /// Spawns a radial scatter of damped sparks (for pops and breakaways).
    public func spawnSparks(
        at point: CGPoint,
        count: Int,
        speedRange: ClosedRange<CGFloat>,
        color: UIColor,
        secondaryColor: UIColor? = nil
    ) {
        let baseAngle = CGFloat.random(in: 0..<(2 * .pi))
        let step = (2 * .pi) / CGFloat(max(count, 1))
        for i in 0..<count {
            let angle = baseAngle + step * CGFloat(i) + CGFloat.random(in: -0.35...0.35)
            let speed = CGFloat.random(in: speedRange)
            let chosen = (secondaryColor != nil && !i.isMultiple(of: 2)) ? secondaryColor! : color
            appendSpark(Spark(
                position: point,
                velocity: CGPoint(x: cos(angle) * speed, y: sin(angle) * speed),
                drag: CGFloat.random(in: 0.88...0.93),
                startRadius: CGFloat.random(in: 1.8...3.0),
                color: chosen,
                maxAlpha: 0.78,
                age: 0,
                duration: CGFloat.random(in: 0.24...0.38),
                isWhiteGlint: false
            ))
        }
    }

    /// Celebratory radial shockwave + coloured starburst dots (for eruptions, wins, or bursts).
    public func spawnBurst(
        at point: CGPoint,
        maxRadius: CGFloat,
        colors: [UIColor] = Free.adaptivePlayPalette,
        sparkCount: Int = 16,
        intensity: CGFloat = 1.0
    ) {
        let clamped = min(max(intensity, 0.2), 1.0)
        let primary = colors.first ?? Free.pieceStrong

        appendRing(Ring(
            center: point,
            startRadius: 8,
            endRadius: maxRadius * clamped,
            startLineWidth: 2.8 * clamped,
            color: primary,
            maxAlpha: 0.56 * clamped,
            age: 0,
            duration: 0.42,
            isArc: false
        ))
        appendRing(Ring(
            center: point,
            startRadius: 4,
            endRadius: maxRadius * 0.72 * clamped,
            startLineWidth: 1.8 * clamped,
            color: .white,
            maxAlpha: 0.42 * clamped,
            age: 0,
            duration: 0.34,
            isArc: false
        ))

        appendFlash(Flash(
            center: point,
            startRadius: 10,
            endRadius: 34 * clamped,
            color: primary,
            maxAlpha: 0.34 * clamped,
            age: 0,
            duration: 0.24,
            isUnderPieces: true
        ))

        let total = max(4, Int((CGFloat(sparkCount) * clamped).rounded()))
        let baseAngle = CGFloat.random(in: 0..<(2 * .pi))
        let step = (2 * .pi) / CGFloat(total)
        for i in 0..<total {
            let angle = baseAngle + step * CGFloat(i) + CGFloat.random(in: -0.22...0.22)
            let speed = (3.4 + 5.6 * clamped) * CGFloat.random(in: 0.72...1.25)
            let isGlint = i % 4 == 0
            let chosen = isGlint ? UIColor.white : (colors.isEmpty ? primary : colors[i % colors.count])
            appendSpark(Spark(
                position: point,
                velocity: CGPoint(x: cos(angle) * speed, y: sin(angle) * speed),
                drag: CGFloat.random(in: 0.90...0.94),
                startRadius: isGlint ? (2.4 + 1.4 * clamped) : (2.2 + 2.0 * clamped),
                color: chosen,
                maxAlpha: isGlint ? 0.95 : 0.85,
                age: 0,
                duration: 0.34 + 0.20 * clamped * CGFloat.random(in: 0.8...1.15),
                isWhiteGlint: isGlint
            ))
        }
    }

    // MARK: - Simulation

    /// Advances all active effects by `dt` seconds (defaults to one 60 fps frame).
    public func update(dt: CGFloat = 1.0 / 60.0) {
        var i = 0
        while i < ringCount {
            rings[i].age += dt
            if rings[i].age >= rings[i].duration {
                ringCount -= 1
                if i < ringCount { rings[i] = rings[ringCount] }
            } else {
                i += 1
            }
        }

        i = 0
        while i < sparkCount {
            sparks[i].age += dt
            if sparks[i].age >= sparks[i].duration {
                sparkCount -= 1
                if i < sparkCount { sparks[i] = sparks[sparkCount] }
            } else {
                sparks[i].position.x += sparks[i].velocity.x
                sparks[i].position.y += sparks[i].velocity.y
                sparks[i].velocity.x *= sparks[i].drag
                sparks[i].velocity.y *= sparks[i].drag
                i += 1
            }
        }

        i = 0
        while i < flashCount {
            flashes[i].age += dt
            if flashes[i].age >= flashes[i].duration {
                flashCount -= 1
                if i < flashCount { flashes[i] = flashes[flashCount] }
            } else {
                i += 1
            }
        }
    }

    // MARK: - Drawing

    /// Soft edge glows and expanding rings/arcs meant to be drawn beneath game pieces.
    public func drawUnder(in context: CGContext, traits: UITraitCollection = .current) {
        guard flashCount > 0 || ringCount > 0 else { return }

        for i in 0..<flashCount where flashes[i].isUnderPieces {
            let f = flashes[i]
            let p = min(max(f.age / f.duration, 0), 1)
            let ease = easeOutCubic(p)
            let radius = f.startRadius + (f.endRadius - f.startRadius) * ease
            let alpha = f.maxAlpha * (1 - p) * (1 - p)
            FreeGlow.draw(in: context, at: f.center, radius: radius, alpha: alpha, color: f.color, traits: traits)
        }

        guard ringCount > 0 else { return }
        context.saveGState()
        context.setLineCap(.round)
        for i in 0..<ringCount {
            let r = rings[i]
            let p = min(max(r.age / r.duration, 0), 1)
            let ease = easeOutCubic(p)
            let radius = r.startRadius + (r.endRadius - r.startRadius) * ease
            let lineWidth = max(0.6, r.startLineWidth * (1 - 0.72 * p))
            let alpha = r.maxAlpha * (1 - p) * (1 - p)
            guard alpha > 0.008 else { continue }

            var resolved = r.color.resolvedColor(with: traits)
            if let secondary = r.secondaryColor {
                resolved = resolved.mixed(with: secondary.resolvedColor(with: traits), amount: 0.5)
            }
            context.setStrokeColor(resolved.withAlphaComponent(alpha).cgColor)
            context.setLineWidth(lineWidth)

            if r.isArc {
                context.addArc(
                    center: r.center,
                    radius: radius,
                    startAngle: r.arcCenterAngle - r.arcHalfSpan,
                    endAngle: r.arcCenterAngle + r.arcHalfSpan,
                    clockwise: false
                )
            } else {
                context.addEllipse(in: CGRect(
                    x: r.center.x - radius,
                    y: r.center.y - radius,
                    width: radius * 2,
                    height: radius * 2
                ))
            }
            context.strokePath()
        }
        context.restoreGState()
    }

    /// Crisp specular impact flashes and sparks meant to be drawn on top of game pieces.
    public func drawOver(in context: CGContext, traits: UITraitCollection = .current) {
        guard flashCount > 0 || sparkCount > 0 else { return }
        let isDark = traits.userInterfaceStyle == .dark

        for i in 0..<flashCount where !flashes[i].isUnderPieces {
            let f = flashes[i]
            let p = min(max(f.age / f.duration, 0), 1)
            let ease = easeOutCubic(p)
            let radius = f.startRadius + (f.endRadius - f.startRadius) * ease
            let alpha = f.maxAlpha * (1 - p) * (1 - p) * (isDark ? 1.0 : 0.85)
            FreeGlow.draw(in: context, at: f.center, radius: radius, alpha: alpha, color: f.color, traits: traits)
        }

        guard sparkCount > 0 else { return }
        context.saveGState()
        for i in 0..<sparkCount {
            let s = sparks[i]
            let p = min(max(s.age / s.duration, 0), 1)
            let fade = (1 - p) * (1 - p)
            let alpha = s.maxAlpha * fade
            let radius = max(0.7, s.startRadius * (1 - 0.65 * p))
            guard alpha > 0.01 else { continue }

            let resolved = s.isWhiteGlint
                ? (isDark ? UIColor.white : Free.pieceStrong.resolvedColor(with: traits))
                : s.color.resolvedColor(with: traits)
            context.setFillColor(resolved.withAlphaComponent(alpha).cgColor)
            context.fillEllipse(in: CGRect(
                x: s.position.x - radius,
                y: s.position.y - radius,
                width: radius * 2,
                height: radius * 2
            ))
        }
        context.restoreGState()
    }

    // MARK: - Pool insertion

    private func appendRing(_ ring: Ring) {
        if ringCount < Self.maxRings {
            rings[ringCount] = ring
            ringCount += 1
        } else {
            var oldest = 0
            for i in 1..<Self.maxRings where rings[i].age > rings[oldest].age { oldest = i }
            rings[oldest] = ring
        }
    }

    private func appendSpark(_ spark: Spark) {
        if sparkCount < Self.maxSparks {
            sparks[sparkCount] = spark
            sparkCount += 1
        } else {
            var oldest = 0
            for i in 1..<Self.maxSparks where sparks[i].age > sparks[oldest].age { oldest = i }
            sparks[oldest] = spark
        }
    }

    private func appendFlash(_ flash: Flash) {
        if flashCount < Self.maxFlashes {
            flashes[flashCount] = flash
            flashCount += 1
        } else {
            var oldest = 0
            for i in 1..<Self.maxFlashes where flashes[i].age > flashes[oldest].age { oldest = i }
            flashes[oldest] = flash
        }
    }

    private func normalized(_ speed: CGFloat, min minSpeed: CGFloat) -> CGFloat {
        let span = Self.maxEffectSpeed - minSpeed
        guard span > 0 else { return 1 }
        return Swift.min(Swift.max((speed - minSpeed) / span, 0), 1)
    }

    private func easeOutCubic(_ t: CGFloat) -> CGFloat {
        let inv = 1 - t
        return 1 - inv * inv * inv
    }
}
