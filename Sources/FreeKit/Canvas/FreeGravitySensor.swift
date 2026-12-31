//  FreeGravitySensor.swift
//  Orientation-aware smoothed CoreMotion gravity sampler for tilt-controlled games.

import CoreMotion
import UIKit

/// Reads device gravity from `CMMotionManager`, projects it onto UIKit's y-down screen
/// plane for any interface orientation, applies optional high-tilt damping, and smooths
/// out hand jitter with an exponential moving average.
public final class FreeGravitySensor {
    private let motionManager = CMMotionManager()
    private var smoothedGravity: CGPoint?

    /// Output scale multiplier (points per frame² at 1 g).
    public var scale: CGFloat
    /// Mild compression of extreme tilts (`0` disables damping).
    public var tiltDamping: CGFloat
    /// Exponential smoothing factor (`0 < smoothing <= 1`; smaller = smoother).
    public var smoothing: CGFloat

    public var isAvailable: Bool { motionManager.isDeviceMotionAvailable }

    public init(
        scale: CGFloat = 1.75,
        tiltDamping: CGFloat = 0.7 / 9.81,
        smoothing: CGFloat = 0.15
    ) {
        self.scale = scale
        self.tiltDamping = tiltDamping
        self.smoothing = smoothing
    }

    deinit {
        motionManager.stopDeviceMotionUpdates()
    }

    /// Starts device motion updates at `updateInterval` (default 60 Hz) if available.
    public func start(updateInterval: TimeInterval = 1.0 / 60.0) {
        guard motionManager.isDeviceMotionAvailable else { return }
        motionManager.deviceMotionUpdateInterval = updateInterval
        motionManager.startDeviceMotionUpdates()
    }

    /// Stops device motion updates and clears the smoothing state.
    public func stop() {
        motionManager.stopDeviceMotionUpdates()
        smoothedGravity = nil
    }

    /// Samples the smoothed screen-plane gravity vector for `orientation`, or `nil` when
    /// device motion is unavailable (such as on the iOS Simulator).
    public func sample(orientation: UIInterfaceOrientation?) -> CGPoint? {
        guard let motion = motionManager.deviceMotion else { return nil }
        let target = Self.project(
            gravityX: CGFloat(motion.gravity.x),
            gravityY: CGFloat(motion.gravity.y),
            orientation: orientation,
            scale: scale,
            tiltDamping: tiltDamping
        )
        let resolved: CGPoint
        if let previous = smoothedGravity {
            resolved = CGPoint(
                x: previous.x + (target.x - previous.x) * smoothing,
                y: previous.y + (target.y - previous.y) * smoothing
            )
        } else {
            resolved = target
        }
        smoothedGravity = resolved
        return resolved
    }

    /// Convenience sampler that reads the current interface orientation from `view`'s window scene.
    @MainActor
    public func sample(in view: UIView?) -> CGPoint? {
        sample(orientation: view?.window?.windowScene?.interfaceOrientation)
    }

    /// Projects raw CoreMotion `(x, y)` gravity into UIKit's y-down screen coordinates.
    public static func project(
        gravityX gx: CGFloat,
        gravityY gy: CGFloat,
        orientation: UIInterfaceOrientation?,
        scale: CGFloat = 1.75,
        tiltDamping: CGFloat = 0.7 / 9.81
    ) -> CGPoint {
        let raw: CGPoint
        switch orientation {
        case .landscapeLeft:      raw = CGPoint(x: gy, y: gx)
        case .landscapeRight:     raw = CGPoint(x: -gy, y: -gx)
        case .portraitUpsideDown: raw = CGPoint(x: -gx, y: gy)
        default:                  raw = CGPoint(x: gx, y: -gy)
        }

        let magnitude = hypot(raw.x, raw.y)
        guard magnitude > 0 else { return .zero }
        let strength = magnitude * (1 - magnitude * tiltDamping) * scale
        let factor = strength / magnitude
        return CGPoint(x: raw.x * factor, y: raw.y * factor)
    }
}
