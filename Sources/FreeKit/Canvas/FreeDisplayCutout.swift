//  FreeDisplayCutout.swift
//  Measured Dynamic Island and notch geometry for full-screen iOS games and toys.

import UIKit

/// The unlit cutout at the top of an iPhone display: the Dynamic Island or the notch.
///
/// iOS provides no public API for the cutout's exact frame, so `FreeDisplayCutout`
/// resolves it from a table of hardware measurements by model identifier (including
/// `SIMULATOR_MODEL_IDENTIFIER` on the iOS Simulator). Newer iPhone models whose top
/// safe area is tall enough for a Dynamic Island (`>= 59pt`) fall back to the standard
/// latest-generation island dimensions.
///
/// Every shape is a rounded rectangle in portrait screen coordinates. `rect` adds a 1pt
/// safety margin around the measured hardware shape (`shapeRect`) so game pieces never
/// look tucked under the bezel.
public struct FreeDisplayCutout: Sendable, Equatable {
    /// Solid collision rect (measured shape expanded by 1pt on all sides).
    /// For a notch, this extends above `y = 0` so its top corners sit off-screen.
    public let rect: CGRect
    /// Corner radius corresponding to `rect`.
    public let cornerRadius: CGFloat
    /// `true` for a floating Dynamic Island capsule, `false` for a top-edge notch.
    public let isIsland: Bool

    /// Measured visible hardware rect without the 1pt safety margin.
    public var shapeRect: CGRect { rect.insetBy(dx: Self.margin, dy: Self.margin) }
    /// Measured visible corner radius without the 1pt safety margin.
    public var shapeCornerRadius: CGFloat { cornerRadius - Self.margin }

    /// Outline path matching `rect` and `cornerRadius`.
    public var path: CGPath {
        CGPath(roundedRect: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
    }

    private static let margin: CGFloat = 1
    private static let minimumIslandSafeArea: CGFloat = 59

    // MARK: - Lookup

    /// The cutout for the current device in a full-screen portrait view of `screenSize`,
    /// or `nil` on iPad, landscape views, and home-button iPhones.
    @MainActor
    public static func current(screenSize: CGSize, safeAreaTop: CGFloat) -> FreeDisplayCutout? {
        guard UIDevice.current.userInterfaceIdiom == .phone,
              screenSize.width < screenSize.height else { return nil }
        return resolve(modelIdentifier: modelIdentifier, screenWidth: screenSize.width, safeAreaTop: safeAreaTop)
    }

    /// Resolves a cutout for a specific hardware model identifier (useful for unit testing).
    public static func resolve(modelIdentifier: String, screenWidth: CGFloat, safeAreaTop: CGFloat) -> FreeDisplayCutout? {
        let shape = shapes[modelIdentifier]
            ?? (safeAreaTop >= minimumIslandSafeArea ? .island(width: 125.33, top: 14, height: 36.67) : nil)
        return shape.map { FreeDisplayCutout($0, screenWidth: screenWidth) }
    }

    /// A standard Dynamic Island stand-in centred in `screenWidth`, for modes that want
    /// island-shaped geometry on devices without a physical island (such as iPad).
    public static func standIn(screenWidth: CGFloat) -> FreeDisplayCutout {
        FreeDisplayCutout(.island(width: 125, top: 11.33, height: 36.67), screenWidth: screenWidth)
    }

    private enum Shape {
        case island(width: CGFloat, top: CGFloat, height: CGFloat)
        case notch(width: CGFloat, height: CGFloat, cornerRadius: CGFloat)
    }

    private init(_ shape: Shape, screenWidth: CGFloat) {
        let m = Self.margin
        switch shape {
        case let .island(width, top, height):
            rect = CGRect(x: (screenWidth - width) / 2, y: top, width: width, height: height)
                .insetBy(dx: -m, dy: -m)
            cornerRadius = height / 2 + m
            isIsland = true
        case let .notch(width, height, radius):
            rect = CGRect(x: (screenWidth - width) / 2, y: -radius, width: width, height: height + radius)
                .insetBy(dx: -m, dy: -m)
            cornerRadius = radius + m
            isIsland = false
        }
    }

    private static let modelIdentifier: String = {
        if let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] {
            return simulated
        }
        var info = utsname()
        uname(&info)
        return withUnsafeBytes(of: &info.machine) { bytes in
            String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
        }
    }()

    private static let shapes: [String: Shape] = {
        var table: [String: Shape] = [:]
        func add(_ models: [String], _ shape: Shape) { models.forEach { table[$0] = shape } }

        // Notches
        // iPhone X, Xs, Xs Max, 11 Pro, 11 Pro Max
        add(["iPhone10,3", "iPhone10,6", "iPhone11,2", "iPhone11,4", "iPhone11,6", "iPhone12,3", "iPhone12,5"],
            .notch(width: 208.25, height: 30, cornerRadius: 21.9))
        // iPhone XR, 11
        add(["iPhone11,8", "iPhone12,1"], .notch(width: 228.06, height: 33, cornerRadius: 24.1))
        // iPhone 12 mini
        add(["iPhone13,1"], .notch(width: 225.94, height: 34, cornerRadius: 23.1))
        // iPhone 12, 12 Pro, 12 Pro Max
        add(["iPhone13,2", "iPhone13,3", "iPhone13,4"], .notch(width: 207.81, height: 31.69, cornerRadius: 22))
        // iPhone 13 mini
        add(["iPhone14,4"], .notch(width: 173.88, height: 37.5, cornerRadius: 24.6))
        // iPhone 13, 13 Pro, 13 Pro Max, 14, 14 Plus, 16e, 17e
        add(["iPhone14,5", "iPhone14,2", "iPhone14,3", "iPhone14,7", "iPhone14,8", "iPhone17,5", "iPhone18,5"],
            .notch(width: 161.38, height: 33.69, cornerRadius: 22.7))

        // Dynamic Islands (all 36.67pt tall)
        // iPhone 14 Pro, 15, 15 Pro, 16
        add(["iPhone15,2", "iPhone15,4", "iPhone16,1", "iPhone17,3"], .island(width: 125, top: 11.33, height: 36.67))
        // iPhone 14 Pro Max, 15 Plus, 15 Pro Max, 16 Plus
        add(["iPhone15,3", "iPhone15,5", "iPhone16,2", "iPhone17,4"], .island(width: 125.33, top: 11.33, height: 36.67))
        // iPhone 16 Pro, 16 Pro Max, 17, 17 Pro, 17 Pro Max
        add(["iPhone17,1", "iPhone17,2", "iPhone18,1", "iPhone18,2", "iPhone18,3"],
            .island(width: 125.33, top: 14, height: 36.67))
        // iPhone Air
        add(["iPhone18,4"], .island(width: 125.33, top: 20, height: 36.67))
        return table
    }()
}

// MARK: - Concentric display corner helpers

public extension UIView {
    /// Configures iOS 26 concentric container corners on this view when supported by the SDK
    /// and OS (a safe no-op on earlier SDKs / iOS versions).
    @MainActor
    func applyFreeConcentricCorners() {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            cornerConfiguration = .corners(radius: .containerConcentric())
        }
        #endif
    }

    /// The view's effective display corner radius on iOS 26+ (after `applyFreeConcentricCorners()`),
    /// or `0` on earlier SDKs / iOS versions.
    @MainActor
    var freeDisplayCornerRadius: CGFloat {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            return effectiveRadius(corner: .topLeft)
        }
        #endif
        return 0
    }
}
