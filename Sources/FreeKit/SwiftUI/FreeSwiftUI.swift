//  FreeSwiftUI.swift
//  SwiftUI bridges for FreeKit's colour roles, rounded display typography,
//  motion springs, and shell-safe single-finger tap gesture.

import SwiftUI
import UIKit

// MARK: - Colours

/// FreeKit's semantic UI roles and five-colour core play palette exposed as SwiftUI `Color`
/// `ShapeStyle`s so views can write `.foregroundStyle(.freeLabel)`, `.fill(.freePiece(i))`,
/// `.background(.freeTint, in: .capsule)`, or `Color.freeCoral` directly.
public extension ShapeStyle where Self == Color {
    // Accent
    static var freeTint: Color { Color(uiColor: Free.tint) }
    static var freeOnTint: Color { Color(uiColor: Free.onTint) }
    static var freeTintSoft: Color { Color(uiColor: Free.tintSoft) }
    static var freeOnTintSoft: Color { Color(uiColor: Free.onTintSoft) }

    // Grounds
    static var freeBackground: Color { Color(uiColor: Free.background) }
    static var freeBackgroundSecondary: Color { Color(uiColor: Free.backgroundSecondary) }
    static var freeBackgroundTertiary: Color { Color(uiColor: Free.backgroundTertiary) }
    static var freeGroupedBackground: Color { Color(uiColor: Free.groupedBackground) }
    static var freeGroupedSurface: Color { Color(uiColor: Free.groupedSurface) }

    /// The play stage ground: `cloud50` in light mode, `midnight` in dark mode.
    static var freeCanvas: Color { Color(uiColor: Free.canvas) }
    /// Elevated stage surface (board frame, HUD cards, plain stat pebbles): one clear step
    /// off `freeCanvas` in both light (`cloud100`) and dark (`midnight900`) mode.
    static var freeStageSurface: Color { Color(uiColor: Free.groupedBackground) }

    // Text and lines
    static var freeLabel: Color { Color(uiColor: Free.label) }
    static var freeLabelSecondary: Color { Color(uiColor: Free.labelSecondary) }
    static var freeLabelTertiary: Color { Color(uiColor: Free.labelTertiary) }
    static var freeSeparator: Color { Color(uiColor: Free.separator) }
    static var freeFill: Color { Color(uiColor: Free.fill) }
    static var freeDestructive: Color { Color(uiColor: Free.destructive) }

    // Core five-colour play palette
    static var freeCoral: Color { Color(uiColor: Free.coral) }
    static var freeSun: Color { Color(uiColor: Free.sun) }
    static var freeMint: Color { Color(uiColor: Free.mint) }
    static var freeOcean: Color { Color(uiColor: Free.ocean) }
    static var freeMidnight: Color { Color(uiColor: Free.midnight) }
    static var freeCloud50: Color { Color(uiColor: FreePalette.cloud50) }

    // Contrast-paired foreground ink for play colours
    static var freeOnCoral: Color { Color(uiColor: Free.onCoral) }
    static var freeOnSun: Color { Color(uiColor: Free.onSun) }
    static var freeOnMint: Color { Color(uiColor: Free.onMint) }
    static var freeOnOcean: Color { Color(uiColor: Free.onOcean) }
    static var freeOnMidnight: Color { Color(uiColor: Free.onMidnight) }

    // Adaptive piece roles
    static var freePieceStrong: Color { Color(uiColor: Free.pieceStrong) }
    static var freeOnPieceStrong: Color { Color(uiColor: Free.onPieceStrong) }
    static var freePieceMid: Color { Color(uiColor: Free.pieceMid) }
    static var freePieceAmbient: Color { Color(uiColor: Free.pieceAmbient) }

    /// Adaptive piece colour cycling `[coral, sun, mint, ocean, pieceStrong]`.
    static func freePiece(_ index: Int) -> Color {
        Color(uiColor: Free.piece(index))
    }

    /// High-contrast foreground colour paired with `freePiece(_:)`.
    static func freeOnPiece(_ index: Int) -> Color {
        Color(uiColor: Free.onPiece(index))
    }
}

// MARK: - Typography

/// SwiftUI equivalents of `FreeFont`: SF Pro Rounded for display text and numbers,
/// plain SF Pro text styles for reading text. Every style scales live with Dynamic Type.
public enum FreeTypography {
    /// Display titles, like `FreeFont.rounded(.title3, weight: .medium)`.
    public static var title: Font { .system(.title3, design: .rounded, weight: .medium) }
    /// Emphasized rounded headings.
    public static var headline: Font { .system(.headline, design: .rounded, weight: .semibold) }
    /// Tabular rounded numbers for pebbles, counters and HUD badges.
    public static var counter: Font { .system(.title3, design: .rounded, weight: .semibold).monospacedDigit() }
    public static var body: Font { .body }
    public static var reading: Font { .subheadline }
    public static var caption: Font { .caption }

    /// Convenience rounded text style matching `FreeFont.rounded(_:weight:)`.
    public static func rounded(_ style: Font.TextStyle, weight: Font.Weight = .semibold) -> Font {
        .system(style, design: .rounded, weight: weight)
    }
}

public extension View {
    /// Hero score / timer numeral: rounded, monospaced digits, scaled with Dynamic Type
    /// relative to `.largeTitle`. SwiftUI equivalent of `FreeFont.numeral(size:weight:)`.
    func freeNumeralFont(size: CGFloat = 60, weight: Font.Weight = .medium) -> some View {
        modifier(FreeNumeralFontModifier(baseSize: size, weight: weight))
    }
}

private struct FreeNumeralFontModifier: ViewModifier {
    let baseSize: CGFloat
    let weight: Font.Weight
    @ScaledMetric(relativeTo: .largeTitle) private var scale: CGFloat = 100

    func body(content: Content) -> some View {
        let resolvedSize = baseSize * (scale / 100)
        content.font(.system(size: resolvedSize, weight: weight, design: .rounded).monospacedDigit())
    }
}

// MARK: - Motion

public extension FreeMotion {
    /// SwiftUI equivalent of `FreeMotion.animate`: smooth house spring with no overshoot,
    /// or a 0.3s crossfade when Reduce Motion is enabled.
    static func uiAnimation(reduceMotion: Bool, duration: Double = 0.5, bounce: Double = 0) -> Animation {
        reduceMotion ? .easeInOut(duration: 0.3) : .spring(duration: duration, bounce: bounce)
    }

    /// Playful spring for score/combo pops, tray arrivals, banners and celebratory motion.
    static var popAnimation: Animation {
        .spring(duration: 0.36, bounce: 0.34)
    }
}

public extension View {
    /// Fades (and optionally scales / rises) the view in once on appearance.
    /// Under Reduce Motion it only crossfades.
    func freeFadeIn(
        delay: Double = 0,
        fromScale scale: CGFloat = 1,
        yOffset: CGFloat = 0,
        bouncy: Bool = false
    ) -> some View {
        modifier(FreeFadeInModifier(delay: delay, initialScale: scale, yOffset: yOffset, bouncy: bouncy))
    }
}

private struct FreeFadeInModifier: ViewModifier {
    let delay: Double
    let initialScale: CGFloat
    let yOffset: CGFloat
    let bouncy: Bool

    @State private var isVisible = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let animation = (bouncy && !reduceMotion)
            ? FreeMotion.popAnimation
            : FreeMotion.uiAnimation(reduceMotion: reduceMotion)
        content
            .opacity(isVisible ? 1 : 0)
            .scaleEffect(isVisible || reduceMotion ? 1 : initialScale)
            .offset(y: isVisible || reduceMotion ? 0 : yOffset)
            .onAppear {
                withAnimation(animation.delay(delay)) { isVisible = true }
            }
    }
}

// MARK: - Shell-safe single-finger tap

/// A tap recognizer that fires only for an exact single-finger tap. Multi-finger taps
/// fail it cleanly so FreeKit's two-finger tap to open the menu never also triggers a
/// tap-anywhere restart or dismiss action.
public struct FreeOneFingerTap: UIViewRepresentable {
    public let action: () -> Void

    public init(action: @escaping () -> Void) {
        self.action = action
    }

    public func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isAccessibilityElement = false
        view.accessibilityElementsHidden = true
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tapped))
        tap.numberOfTouchesRequired = 1
        view.addGestureRecognizer(tap)
        return view
    }

    public func updateUIView(_ view: UIView, context: Context) {
        context.coordinator.action = action
    }

    public func makeCoordinator() -> Coordinator { Coordinator(action: action) }

    @MainActor
    public final class Coordinator: NSObject {
        var action: () -> Void

        init(action: @escaping () -> Void) {
            self.action = action
        }

        @objc func tapped() { action() }
    }
}

public extension View {
    /// Installs a full-bounds single-finger tap overlay that coexists with FreeKit's
    /// two-finger menu gesture.
    func onFreeSingleFingerTap(perform action: @escaping () -> Void) -> some View {
        overlay {
            FreeOneFingerTap(action: action)
                .ignoresSafeArea()
                .accessibilityHidden(true)
        }
    }
}

// MARK: - Kid-friendly on-screen shell buttons

/// On-screen Menu button for SwiftUI game stages (helpful for younger players alongside
/// two-finger tap). Adapts to iOS 26 Liquid Glass with a `Free.tintSoft` capsule fallback.
public struct FreeMenuButton: View {
    public let style: FreeShellButton.Style
    public let action: () -> Void

    public init(context: FreeModeContext, style: FreeShellButton.Style = .compact) {
        self.style = style
        self.action = { [weak context] in
            FreeHaptics.touch()
            context?.openMenu()
        }
    }

    public init(style: FreeShellButton.Style = .compact, action: @escaping () -> Void) {
        self.style = style
        self.action = {
            FreeHaptics.touch()
            action()
        }
    }

    public var body: some View {
        FreeSwiftUIShellButton(
            symbol: "line.3.horizontal",
            defaultTitle: FreeSeriesCopy.menu,
            accessibilityLabel: FreeSeriesCopy.openMenu,
            style: style,
            action: action
        )
    }
}

/// On-screen Undo button for SwiftUI game stages (helpful for younger players alongside
/// shake to undo).
public struct FreeUndoButton: View {
    public let style: FreeShellButton.Style
    public let isEnabled: Bool
    public let action: () -> Void

    public init(context: FreeModeContext, style: FreeShellButton.Style = .compact, isEnabled: Bool = true) {
        self.style = style
        self.isEnabled = isEnabled
        self.action = { [weak context] in
            if context?.undo() == true {
                FreeHaptics.touch()
            }
        }
    }

    public init(style: FreeShellButton.Style = .compact, isEnabled: Bool = true, action: @escaping () -> Void) {
        self.style = style
        self.isEnabled = isEnabled
        self.action = {
            FreeHaptics.touch()
            action()
        }
    }

    public var body: some View {
        FreeSwiftUIShellButton(
            symbol: "arrow.uturn.backward",
            defaultTitle: FreeSeriesCopy.undo,
            accessibilityLabel: FreeSeriesCopy.undo,
            style: style,
            action: action
        )
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.45)
    }
}

private struct FreeSwiftUIShellButton: View {
    let symbol: String
    let defaultTitle: String
    let accessibilityLabel: String
    let style: FreeShellButton.Style
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            labelContent
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .modifier(FreeShellButtonChrome())
        .accessibilityLabel(accessibilityLabel)
    }

    @ViewBuilder
    private var labelContent: some View {
        switch style {
        case .compact:
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
        case .labeled(let customTitle):
            Text(customTitle ?? defaultTitle)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, FreeSpace.s4)
        }
    }
}

private struct FreeShellButtonChrome: ViewModifier {
    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            content
                .foregroundStyle(.freeLabel)
                .glassEffect(.regular.interactive(), in: .capsule)
        } else {
            fallback(content)
        }
        #else
        fallback(content)
        #endif
    }

    private func fallback(_ content: Content) -> some View {
        content
            .foregroundStyle(.freeOnTintSoft)
            .background(.freeTintSoft, in: .capsule)
    }
}
