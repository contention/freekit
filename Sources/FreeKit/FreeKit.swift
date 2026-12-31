//  FreeKit.swift
//  The FreeKit identity layered over UIKit. Part of the FreeKit package.
//  Imported by every app in the FreeKit series: 100% free games and apps
//  with zero ads, zero in-app purchases, zero subscriptions, zero accounts
//  and zero tracking.
//
//  Three layers, in this order:
//    1. Roles      - semantic colours, play accents and fonts (Free, FreeFont)
//    2. Appearance - applied once per window (FreeAppearance.apply)
//    3. Presets    - button configurations, corners, spacing, motion and haptics
//
//  UI chrome uses semantic roles (Free.background, Free.label, Free.tint...).
//  Games build around the five core play accents (Free.coral, Free.sun,
//  Free.mint, Free.ocean, Free.midnight) and Free.canvas.

import UIKit

// MARK: - 1. Palette (raw values, used to build roles)

public enum FreePalette {
    // Core five-colour palette (https://coolors.co/palette/ef476f-ffd166-06d6a0-118ab2-073b4c)
    public static let coral       = UIColor(freeHex: 0xEF476F)
    public static let sun         = UIColor(freeHex: 0xFFD166)
    public static let mint        = UIColor(freeHex: 0x06D6A0)
    public static let ocean       = UIColor(freeHex: 0x118AB2)
    public static let midnight    = UIColor(freeHex: 0x073B4C)

    // Derived UI steps
    public static let cloud50     = UIColor(freeHex: 0xF5F9FA) // Midnight-tinted off-white: light page
    public static let cloud100    = UIColor(freeHex: 0xE6EFF2) // Light grouped ground / secondary
    public static let cloud200    = UIColor(freeHex: 0xD1E1E6) // Light tertiary / fill / separator
    public static let oceanInk    = UIColor(freeHex: 0x0C6E8F) // Ocean deepened for 4.5:1 light-mode tint
    public static let oceanLift   = UIColor(freeHex: 0x4AC4E8) // Ocean lifted for 4.5:1 dark-mode tint
    public static let midnight700 = UIColor(freeHex: 0x0F5268) // Dark tertiary / fill
    public static let midnight900 = UIColor(freeHex: 0x04242F) // Midnight deepened: dark page
}

// MARK: - 1. Roles (what views and games use)

public enum Free {
    // Accent
    public static let tint       = dynamic(FreePalette.oceanInk, FreePalette.oceanLift)
    public static let onTint     = dynamic(FreePalette.cloud50, FreePalette.midnight900)
    public static let tintSoft   = dynamic(UIColor(freeHex: 0xDFF0F5), UIColor(freeHex: 0x105369))
    public static let onTintSoft = dynamic(FreePalette.oceanInk, UIColor(freeHex: 0xE6F6FA))

    // Grounds
    public static let background          = dynamic(FreePalette.cloud50, FreePalette.midnight900)
    public static let backgroundSecondary = dynamic(FreePalette.cloud100, FreePalette.midnight)
    public static let backgroundTertiary  = dynamic(FreePalette.cloud200, FreePalette.midnight700)
    public static let groupedBackground   = dynamic(FreePalette.cloud100, FreePalette.midnight900)
    public static let groupedSurface      = dynamic(FreePalette.cloud50, FreePalette.midnight)

    // Text and lines
    public static let label          = dynamic(FreePalette.midnight, UIColor(freeHex: 0xF0F7F9))
    public static let labelSecondary = dynamic(UIColor(freeHex: 0x355C69), UIColor(freeHex: 0xA4C2CC))
    public static let labelTertiary  = dynamic(UIColor(freeHex: 0x587A85), UIColor(freeHex: 0x7295A1))
    public static let separator      = dynamic(FreePalette.cloud200, UIColor(freeHex: 0x175266))
    public static let fill           = dynamic(FreePalette.cloud200, FreePalette.midnight700)
    public static let destructive    = UIColor.systemRed // unchanged, on purpose

    // Play (the five core colours at the heart of every game)
    public static let canvas       = dynamic(FreePalette.cloud50, FreePalette.midnight)
    public static let coral        = FreePalette.coral
    public static let sun          = FreePalette.sun
    public static let mint         = FreePalette.mint
    public static let ocean        = FreePalette.ocean
    public static let midnight     = FreePalette.midnight
    public static let playPalette: [UIColor] = [coral, sun, mint, ocean, midnight]

    // Contrast-paired foreground ink for badges, icons and labels placed directly on play colours
    public static let onCoral       = FreePalette.cloud50
    public static let onSun         = FreePalette.midnight
    public static let onMint        = FreePalette.midnight
    public static let onOcean       = FreePalette.cloud50
    public static let onMidnight    = FreePalette.cloud50

    // Adaptive piece roles (for contrast-safe pieces across light and dark canvases)
    public static let pieceStrong   = dynamic(FreePalette.midnight, FreePalette.cloud50)
    public static let onPieceStrong = canvas
    public static let pieceMid      = dynamic(FreePalette.ocean, FreePalette.mint)
    public static let pieceAmbient  = dynamic(FreePalette.cloud200, FreePalette.midnight700)

    /// The five core play colours adapted for both light and dark canvases
    /// (`midnight` switches to `cloud50` on the dark `midnight` canvas).
    public static let adaptivePlayPalette: [UIColor] = [coral, sun, mint, ocean, pieceStrong]

    /// Five distinct SF Symbol names paired with `Free.piece(_:)` so puzzle and matching
    /// games never rely on colour alone for colour-blind players.
    public static let pieceSymbols: [String] = [
        "circle.fill",
        "star.fill",
        "triangle.fill",
        "diamond.fill",
        "square.fill",
    ]

    /// Returns an adaptive piece colour from the five-colour play set
    /// (`coral`, `sun`, `mint`, `ocean`, `pieceStrong`), wrapping safely for any index.
    public static func piece(_ index: Int) -> UIColor {
        let count = adaptivePlayPalette.count
        return adaptivePlayPalette[((index % count) + count) % count]
    }

    /// Returns the high-contrast foreground colour paired with `piece(_:)`.
    public static func onPiece(_ index: Int) -> UIColor {
        let roles = [onCoral, onSun, onMint, onOcean, onPieceStrong]
        return roles[((index % roles.count) + roles.count) % roles.count]
    }

    /// Returns a distinct SF Symbol name paired with `piece(_:)`, wrapping safely for any index.
    public static func pieceSymbol(_ index: Int) -> String {
        let count = pieceSymbols.count
        return pieceSymbols[((index % count) + count) % count]
    }

    /// A colour that resolves per appearance. Add an Increase Contrast branch
    /// here (traits.accessibilityContrast == .high) if needed.
    private static func dynamic(_ light: UIColor, _ dark: UIColor) -> UIColor {
        UIColor { traits in
            traits.userInterfaceStyle == .dark ? dark : light
        }
    }
}

// MARK: - 1. Type

public enum FreeFont {
    private static let baseTraits = UITraitCollection(preferredContentSizeCategory: .large)

    /// A Dynamic Type text style in SF Pro Rounded. Use for display text and numbers.
    public static func rounded(_ style: UIFont.TextStyle,
                               weight: UIFont.Weight = .semibold) -> UIFont {
        let size = defaultPointSize(for: style)
        let system = UIFont.systemFont(ofSize: size, weight: weight)
        return scaledRoundedFont(from: system, size: size, textStyle: style)
    }

    /// Game counters, scores and timers: rounded, monospaced digits.
    ///
    /// Medium by default, so a score reads at a glance in the middle of play. Pass `.bold`
    /// for high-energy HUD counters or `.light` for large numbers like a clock face.
    public static func numeral(size: CGFloat = 64, weight: UIFont.Weight = .medium) -> UIFont {
        let system = UIFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
        return scaledRoundedFont(from: system, size: size, textStyle: .largeTitle)
    }

    /// Plain SF Pro text styles: just use UIFont.preferredFont(forTextStyle:).
    public static func text(_ style: UIFont.TextStyle) -> UIFont {
        UIFont.preferredFont(forTextStyle: style)
    }

    private static func scaledRoundedFont(from system: UIFont, size: CGFloat,
                                          textStyle: UIFont.TextStyle) -> UIFont {
        let font = system.fontDescriptor.withDesign(.rounded)
            .map { UIFont(descriptor: $0, size: size) } ?? system
        return UIFontMetrics(forTextStyle: textStyle).scaledFont(for: font)
    }

    private static func defaultPointSize(for style: UIFont.TextStyle) -> CGFloat {
        UIFontDescriptor.preferredFontDescriptor(withTextStyle: style,
                                                 compatibleWith: baseTraits).pointSize
    }
}

// MARK: - 2. Appearance (call once per window, before it becomes visible)

public enum FreeAppearance {
    @MainActor
    public static func apply(to window: UIWindow) {
        // The global UI tint. Everything tappable in app chrome inherits it.
        window.tintColor = Free.tint
        window.backgroundColor = Free.background

        // Navigation bar: rounded titles in label colour.
        func titled(_ nav: UINavigationBarAppearance) -> UINavigationBarAppearance {
            nav.titleTextAttributes = [
                .foregroundColor: Free.label,
                .font: FreeFont.rounded(.headline, weight: .semibold)
            ]
            nav.largeTitleTextAttributes = [
                .foregroundColor: Free.label,
                .font: FreeFont.rounded(.largeTitle, weight: .semibold)
            ]
            return nav
        }

        if #available(iOS 26.0, *) {
            // Liquid Glass: no custom bar backgrounds. The glass picks up
            // Free.background behind it. Titles only; scrollEdgeAppearance
            // stays nil so the system scroll-edge effect keeps working.
            let nav = UINavigationBarAppearance()
            nav.configureWithDefaultBackground()
            UINavigationBar.appearance().standardAppearance = titled(nav)
            UINavigationBar.appearance().compactAppearance = titled(nav)
        } else {
            // iOS 18 and earlier: an opaque bar in the ground colour, no hairline.
            let nav = UINavigationBarAppearance()
            nav.configureWithOpaqueBackground()
            nav.backgroundColor = Free.background
            nav.shadowColor = .clear
            let edge = UINavigationBarAppearance()
            edge.configureWithTransparentBackground()
            UINavigationBar.appearance().standardAppearance = titled(nav)
            UINavigationBar.appearance().compactAppearance = titled(nav)
            UINavigationBar.appearance().scrollEdgeAppearance = titled(edge)

            let tab = UITabBarAppearance()
            tab.configureWithOpaqueBackground()
            tab.backgroundColor = Free.background
            tab.shadowColor = Free.separator
            UITabBar.appearance().standardAppearance = tab
            UITabBar.appearance().scrollEdgeAppearance = tab
        }

        // Controls that do not inherit the window tint in every state.
        UISwitch.appearance().onTintColor = Free.tint
        UISlider.appearance().minimumTrackTintColor = Free.tint
        UISlider.appearance().maximumTrackTintColor = Free.fill
        UIProgressView.appearance().progressTintColor = Free.tint
        UIProgressView.appearance().trackTintColor = Free.fill
        UIPageControl.appearance().currentPageIndicatorTintColor = Free.tint
        UIPageControl.appearance().pageIndicatorTintColor = Free.fill

        // Lists are styled where they are made: see FreeList below.
    }
}

// MARK: - 3. Presets

public extension UIButton.Configuration {
    /// Primary capsule action.
    static func freePrimary(_ title: String) -> UIButton.Configuration {
        var c = UIButton.Configuration.filled()
        c.title = title
        c.baseBackgroundColor = Free.tint
        c.baseForegroundColor = Free.onTint
        c.cornerStyle = .capsule
        c.buttonSize = .large
        c.titleTextAttributesTransformer = .free(.headline)
        return c
    }

    /// Secondary capsule action.
    static func freeSecondary(_ title: String) -> UIButton.Configuration {
        var c = UIButton.Configuration.filled()
        c.title = title
        c.baseBackgroundColor = Free.tintSoft
        c.baseForegroundColor = Free.onTintSoft
        c.cornerStyle = .capsule
        c.buttonSize = .large
        c.titleTextAttributesTransformer = .free(.body)
        return c
    }

    /// Low-emphasis action: tint text, no fill.
    static func freePlain(_ title: String) -> UIButton.Configuration {
        var c = UIButton.Configuration.plain()
        c.title = title
        c.baseForegroundColor = Free.tint
        c.cornerStyle = .capsule
        return c
    }
}

public extension UIConfigurationTextAttributesTransformer {
    static func free(_ style: UIFont.TextStyle) -> UIConfigurationTextAttributesTransformer {
        UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = UIFont.preferredFont(forTextStyle: style)
            return outgoing
        }
    }
}

public extension UIView {
    /// Continuous (squircle) corners. Use for custom rounded shapes and tiles.
    func freeCorners(_ radius: CGFloat) {
        layer.cornerRadius = radius
        layer.cornerCurve = .continuous
    }
}

public enum FreeList {
    /// An inset-grouped collection-view list in FreeKit colours.
    @MainActor
    public static func insetGrouped() -> UICollectionLayoutListConfiguration {
        var config = UICollectionLayoutListConfiguration(appearance: .insetGrouped)
        config.backgroundColor = Free.groupedBackground
        config.separatorConfiguration.color = Free.separator
        return config
    }

    /// Cell background for list cells: call from the cell registration.
    @MainActor
    public static func cellBackground() -> UIBackgroundConfiguration {
        var bg: UIBackgroundConfiguration
        if #available(iOS 18.0, *) {
            bg = .listCell()
        } else {
            bg = .listGroupedCell()
        }
        bg.backgroundColor = Free.groupedSurface
        return bg
    }
}

public enum FreeRadius {
    public static let sm: CGFloat = 8
    public static let md: CGFloat = 12
    public static let lg: CGFloat = 20
    public static let xl: CGFloat = 32
}

public enum FreeSpace {
    public static let s1: CGFloat = 4
    public static let s2: CGFloat = 8
    public static let s3: CGFloat = 12
    public static let s4: CGFloat = 16
    public static let s5: CGFloat = 20
    public static let s6: CGFloat = 24
    public static let s8: CGFloat = 32
    public static let s12: CGFloat = 48
}

public enum FreeMotion {
    /// Smooth spring animation, honouring Reduce Motion automatically.
    /// Pass a positive `bounce` (for example `0.25`) for playful game motion.
    @MainActor
    public static func animate(duration: TimeInterval = 0.5,
                               bounce: CGFloat = 0,
                               _ animations: @escaping () -> Void,
                               completion: ((Bool) -> Void)? = nil) {
        if UIAccessibility.isReduceMotionEnabled {
            UIView.animate(withDuration: 0.3, animations: animations, completion: completion)
        } else {
            UIView.animate(springDuration: duration, bounce: bounce,
                           animations: animations, completion: completion)
        }
    }

    /// Playful spring with a lively bounce for game pops, scores and rewards.
    /// Falls back to a quick crossfade when Reduce Motion is enabled.
    @MainActor
    public static func pop(_ animations: @escaping () -> Void,
                           completion: ((Bool) -> Void)? = nil) {
        animate(duration: 0.4, bounce: 0.3, animations, completion: completion)
    }

    /// Returns `true` when both the app's dynamic animations preference is enabled and
    /// the system Reduce Motion accessibility setting is off.
    public static func allowsDynamicAnimations(enabled: Bool) -> Bool {
        enabled && !UIAccessibility.isReduceMotionEnabled
    }
}

public enum FreeHaptics {
    /// Master enable switch (typically bound to `FreeSetting.haptics()`).
    /// When `false`, all haptic triggers and `prepare()` become no-ops.
    @MainActor public static var isEnabled = true

    @MainActor private static let soft = UIImpactFeedbackGenerator(style: .soft)
    @MainActor private static let light = UIImpactFeedbackGenerator(style: .light)
    @MainActor private static let medium = UIImpactFeedbackGenerator(style: .medium)
    @MainActor private static let selection = UISelectionFeedbackGenerator()
    @MainActor private static let notification = UINotificationFeedbackGenerator()

    /// Readies the haptic engine so the first haptic plays on time. Call when an interaction
    /// begins, such as a drag starting. Each haptic below also readies the next one.
    @MainActor public static func prepare() {
        guard isEnabled else { return }
        soft.prepare()
        light.prepare()
        medium.prepare()
        selection.prepare()
        notification.prepare()
    }

    /// Soft contact: a piece lands, a toggle settles.
    @MainActor public static func touch(_ intensity: CGFloat = 0.85) {
        guard isEnabled else { return }
        soft.impactOccurred(intensity: intensity)
        soft.prepare()
    }

    /// A crisp snap: a dragged piece finds a spot where it fits.
    @MainActor public static func snap(_ intensity: CGFloat = 0.7) {
        guard isEnabled else { return }
        light.impactOccurred(intensity: intensity)
        light.prepare()
    }

    /// Punchier playful impact: popping a bubble, clearing a line, scoring a point.
    @MainActor public static func pop(_ intensity: CGFloat = 0.85) {
        guard isEnabled else { return }
        medium.impactOccurred(intensity: intensity)
        medium.prepare()
    }

    /// Detents in controls: a picker passes a step, a stepper changes.
    @MainActor public static func tick() {
        guard isEnabled else { return }
        selection.selectionChanged()
        selection.prepare()
    }

    /// Celebratory feedback: finishing a level, beating a score, solving a puzzle.
    @MainActor public static func celebrate() {
        guard isEnabled else { return }
        notification.notificationOccurred(.success)
        notification.prepare()
    }

    /// Gentle alert feedback: invalid move, time almost up.
    @MainActor public static func warning() {
        guard isEnabled else { return }
        notification.notificationOccurred(.warning)
        notification.prepare()
    }
}

// MARK: - Helpers

public extension UIColor {
    convenience init(freeHex hex: UInt32, alpha: CGFloat = 1) {
        self.init(red:   CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue:  CGFloat(hex & 0xFF) / 255,
                  alpha: alpha)
    }

    /// Linearly blends this colour toward `other` by `amount` (`0` = self, `1` = `other`).
    /// Resolve dynamic colours with `resolvedColor(with:)` before mixing if you need a
    /// specific appearance.
    func mixed(with other: UIColor, amount: CGFloat) -> UIColor {
        let t = min(max(amount, 0), 1)
        let a = freeRGBAComponents()
        let b = other.freeRGBAComponents()
        return UIColor(
            red: a.r + (b.r - a.r) * t,
            green: a.g + (b.g - a.g) * t,
            blue: a.b + (b.b - a.b) * t,
            alpha: a.a + (b.a - a.a) * t
        )
    }

    private func freeRGBAComponents() -> (r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        if getRed(&r, green: &g, blue: &b, alpha: &a) {
            return (r, g, b, a)
        }
        var white: CGFloat = 0
        if getWhite(&white, alpha: &a) {
            return (white, white, white, a)
        }
        return (0, 0, 0, 1)
    }
}
