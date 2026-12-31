//  FreeGlow.swift
//  Cached radial `CGGradient` glow helper for CoreGraphics game canvases.

import UIKit
import os

/// Draws soft, cached radial glows in CoreGraphics contexts.
///
/// Gradients are cached by resolved colour so 60/120 fps render loops never rebuild
/// `CGGradient` objects per frame. Dynamic `UIColor`s automatically resolve for the
/// current trait collection (`UITraitCollection.current` inside `UIView.draw(_:)`).
public enum FreeGlow {
    private static let cache = OSAllocatedUnfairLock(initialState: [UIColor: CGGradient]())

    /// Draws a radial glow fading smoothly from `center` out to `radius`.
    public static func draw(
        in context: CGContext,
        at center: CGPoint,
        radius: CGFloat,
        alpha: CGFloat,
        color: UIColor = Free.pieceMid,
        traits: UITraitCollection = .current
    ) {
        guard radius > 0, alpha > 0 else { return }
        let resolved = color.resolvedColor(with: traits)
        context.saveGState()
        context.setAlpha(alpha)
        context.drawRadialGradient(
            gradient(for: resolved),
            startCenter: center,
            startRadius: 0,
            endCenter: center,
            endRadius: radius,
            options: []
        )
        context.restoreGState()
    }

    private static func gradient(for color: UIColor) -> CGGradient {
        cache.withLock { store in
            if let cached = store[color] { return cached }
            let created = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: [color.cgColor, color.withAlphaComponent(0).cgColor] as CFArray,
                locations: [0, 1]
            )!
            // Keep the cache bounded if an app generates many arbitrary hues.
            if store.count >= 64 {
                store.removeAll(keepingCapacity: true)
            }
            store[color] = created
            return created
        }
    }
}
