//  FreeDisplayLink.swift
//  Retain-cycle-free `@MainActor` wrapper around `CADisplayLink` for fixed-rate game loops.

import QuartzCore

/// Lightweight `@MainActor` wrapper around `CADisplayLink` that avoids retain cycles via an
/// internal weak proxy and invalidates automatically on `deinit`.
@MainActor
public final class FreeDisplayLink {
    private let preferredFrameRate: Float
    private let onTick: @MainActor (CFTimeInterval) -> Void
    private var link: CADisplayLink?

    public var isRunning: Bool { link != nil }

    /// Creates a display-link controller pinned to `preferredFrameRate` (default `60` fps).
    /// Call `start()` to begin receiving ticks.
    public init(preferredFrameRate: Float = 60, onTick: @escaping @MainActor (CFTimeInterval) -> Void) {
        self.preferredFrameRate = preferredFrameRate
        self.onTick = onTick
    }

    deinit {
        link?.invalidate()
    }

    /// Starts the display link if it is not already running.
    public func start() {
        guard link == nil else { return }
        let displayLink = CADisplayLink(target: Proxy(self), selector: #selector(Proxy.tick(_:)))
        displayLink.preferredFrameRateRange = CAFrameRateRange(
            minimum: preferredFrameRate,
            maximum: preferredFrameRate,
            preferred: preferredFrameRate
        )
        displayLink.add(to: .main, forMode: .common)
        link = displayLink
    }

    /// Stops and invalidates the display link.
    public func stop() {
        link?.invalidate()
        link = nil
    }

    fileprivate func handleTick(timestamp: CFTimeInterval) {
        onTick(timestamp)
    }

    private final class Proxy: NSObject {
        private weak var owner: FreeDisplayLink?

        init(_ owner: FreeDisplayLink) {
            self.owner = owner
        }

        @objc func tick(_ link: CADisplayLink) {
            guard let owner else {
                link.invalidate()
                return
            }
            MainActor.assumeIsolated {
                owner.handleTick(timestamp: link.timestamp)
            }
        }
    }
}
