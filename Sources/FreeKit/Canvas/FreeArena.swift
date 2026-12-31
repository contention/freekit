//  FreeArena.swift
//  2D rounded-display arena bounds and solid obstacle collision primitives for CoreGraphics games.

import CoreGraphics

/// A solid shape inside a `FreeArena` that circular game pieces bounce off.
public protocol FreeObstacle {
    /// Returns a contact if a circle of `radius` centred at `position` overlaps this
    /// obstacle, or `nil` if it is clear.
    func contact(forBallAt position: CGPoint, radius: CGFloat) -> FreeArena.Contact?
}

/// Rectangular play bounds whose corners can be rounded to match the physical display glass,
/// paired with optional interior `FreeObstacle` shapes (such as a `FreeDisplayCutout` or paddle).
public struct FreeArena {
    public var rect: CGRect
    /// Display corner radius (`0` gives square corners).
    public var cornerRadius: CGFloat
    /// Solid shapes inside the arena that pieces collide with.
    public var obstacles: [any FreeObstacle]

    /// Gap kept between a piece's edge and the outer wall.
    public static let edgeGap: CGFloat = 0

    /// Describes a wall or obstacle contact: the clamped position just back inside the playable
    /// space and the outward surface normal pointing *into* the wall or obstacle.
    public struct Contact: Sendable, Equatable {
        public let position: CGPoint
        /// Unit normal pointing into the surface (the direction the piece must not penetrate).
        public let normal: CGPoint
        /// Surface velocity in points per frame, for moving obstacles such as paddles.
        public var surfaceVelocity: CGPoint
        /// Tangential grip (`0` = frictionless, `1` = full traction).
        public var grip: CGFloat

        public init(
            position: CGPoint,
            normal: CGPoint,
            surfaceVelocity: CGPoint = .zero,
            grip: CGFloat = 0
        ) {
            self.position = position
            self.normal = normal
            self.surfaceVelocity = surfaceVelocity
            self.grip = grip
        }
    }

    public init(rect: CGRect = .zero, cornerRadius: CGFloat = 0, obstacles: [any FreeObstacle] = []) {
        self.rect = rect
        self.cornerRadius = cornerRadius
        self.obstacles = obstacles
    }

    /// Rect a circle of `radius` can reach with its centre, ignoring corner arcs.
    public func reachableRect(forRadius radius: CGFloat) -> CGRect {
        rect.insetBy(dx: radius + Self.edgeGap, dy: radius + Self.edgeGap)
    }

    /// Returns a contact if a circle of `radius` centred at `position` reaches past the outer
    /// rounded wall, or `nil` if it lies completely inside.
    public func contact(forBallAt position: CGPoint, radius: CGFloat) -> Contact? {
        guard let shape = roundedRect(insetBy: radius + Self.edgeGap) else { return nil }
        let nearest = clamp(position, to: shape.core)
        let dx = position.x - nearest.x
        let dy = position.y - nearest.y
        let distance = hypot(dx, dy)
        guard distance > shape.radius else { return nil }
        let nx = dx / distance
        let ny = dy / distance
        return Contact(
            position: CGPoint(x: nearest.x + nx * shape.radius, y: nearest.y + ny * shape.radius),
            normal: CGPoint(x: nx, y: ny)
        )
    }

    /// The point on the outer wall nearest to `point` (for a point inside the arena).
    public func nearestWallPoint(to point: CGPoint) -> CGPoint {
        guard let shape = roundedRect(insetBy: 0) else { return point }
        let core = shape.core
        let inCornerX = point.x < core.minX || point.x > core.maxX
        let inCornerY = point.y < core.minY || point.y > core.maxY
        if inCornerX && inCornerY {
            let centre = clamp(point, to: core)
            let dx = point.x - centre.x
            let dy = point.y - centre.y
            let distance = hypot(dx, dy)
            guard distance > 0 else { return point }
            let scale = shape.radius / distance
            return CGPoint(x: centre.x + dx * scale, y: centre.y + dy * scale)
        }
        let candidates: [(CGFloat, CGPoint)] = [
            (point.x - rect.minX, CGPoint(x: rect.minX, y: point.y)),
            (rect.maxX - point.x, CGPoint(x: rect.maxX, y: point.y)),
            (point.y - rect.minY, CGPoint(x: point.x, y: rect.minY)),
            (rect.maxY - point.y, CGPoint(x: point.x, y: rect.maxY)),
        ]
        return candidates.min { $0.0 < $1.0 }?.1 ?? point
    }

    private func roundedRect(insetBy inset: CGFloat) -> (core: CGRect, radius: CGFloat)? {
        let area = rect.insetBy(dx: inset, dy: inset)
        guard !area.isNull, area.width >= 0, area.height >= 0 else { return nil }
        let radius = min(max(0, cornerRadius - inset), area.width / 2, area.height / 2)
        return (area.insetBy(dx: radius, dy: radius), radius)
    }
}

/// A solid rounded rectangle that pieces bounce off (Dynamic Island, notch, bumper, or paddle).
/// Supports surface velocity and tangential grip for moving paddles.
public struct FreeRoundedBlock: FreeObstacle, Sendable, Equatable {
    public enum Side: Sendable, Equatable {
        case top
        case bottom
    }

    public var rect: CGRect
    public var cornerRadius: CGFloat
    /// Optional side through which an embedded piece is never pushed out (for example `.top`
    /// on a Dynamic Island or notch where the gap to the bezel is too narrow).
    public var closedSide: Side?
    /// Surface velocity in points per frame.
    public var velocity: CGPoint
    /// Tangential grip (`0` = slippery, `1` = full traction).
    public var grip: CGFloat

    public init(
        rect: CGRect,
        cornerRadius: CGFloat,
        closedSide: Side? = nil,
        velocity: CGPoint = .zero,
        grip: CGFloat = 0
    ) {
        self.rect = rect
        self.cornerRadius = cornerRadius
        self.closedSide = closedSide
        self.velocity = velocity
        self.grip = grip
    }

    public func contact(forBallAt position: CGPoint, radius: CGFloat) -> FreeArena.Contact? {
        let core = rect.insetBy(dx: cornerRadius, dy: cornerRadius)
        let reach = cornerRadius + radius
        let nearest = clamp(position, to: core)
        let dx = position.x - nearest.x
        let dy = position.y - nearest.y
        let distance = hypot(dx, dy)
        if distance > 1e-6 {
            guard distance < reach else { return nil }
            let outX = dx / distance
            let outY = dy / distance
            return FreeArena.Contact(
                position: CGPoint(x: nearest.x + outX * reach, y: nearest.y + outY * reach),
                normal: CGPoint(x: -outX, y: -outY),
                surfaceVelocity: velocity,
                grip: grip
            )
        }

        // Centre lies inside the block's core: push out through the nearest open side.
        var exits: [(CGFloat, CGPoint)] = [
            (position.x - core.minX, CGPoint(x: -1, y: 0)),
            (core.maxX - position.x, CGPoint(x: 1, y: 0)),
        ]
        if closedSide != .top { exits.append((position.y - core.minY, CGPoint(x: 0, y: -1))) }
        if closedSide != .bottom { exits.append((core.maxY - position.y, CGPoint(x: 0, y: 1))) }
        let exit = exits.min { $0.0 < $1.0 }!
        let push = exit.0 + reach
        return FreeArena.Contact(
            position: CGPoint(x: position.x + exit.1.x * push, y: position.y + exit.1.y * push),
            normal: CGPoint(x: -exit.1.x, y: -exit.1.y),
            surfaceVelocity: velocity,
            grip: grip
        )
    }

    /// Rounded-rectangle `CGPath` matching `rect` and `cornerRadius`.
    public var path: CGPath {
        CGPath(roundedRect: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
    }
}

extension FreeDisplayCutout: FreeObstacle {
    public func contact(forBallAt position: CGPoint, radius: CGFloat) -> FreeArena.Contact? {
        FreeRoundedBlock(rect: rect, cornerRadius: cornerRadius, closedSide: .top)
            .contact(forBallAt: position, radius: radius)
    }
}

private func clamp(_ point: CGPoint, to rect: CGRect) -> CGPoint {
    CGPoint(x: min(max(point.x, rect.minX), rect.maxX), y: min(max(point.y, rect.minY), rect.maxY))
}
