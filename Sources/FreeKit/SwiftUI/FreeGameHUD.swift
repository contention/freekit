//  FreeGameHUD.swift
//  Reusable SwiftUI HUD primitives for FreeKit games: stat pebbles, escalating combo
//  pills, live progress bars, floating score deltas, level & pressure badges, arcade
//  token coins, challenge strips, and celebratory milestone banners.

import SwiftUI

// MARK: - Stat pebble

/// A capsule pill pairing an SF Symbol, label, and optional monospaced value.
/// Sized to read cleanly at a glance on `Free.canvas`.
public struct FreeStatPebble<Value: View>: View {
    public let symbol: String
    public let symbolColor: Color
    public let label: LocalizedStringKey
    public let background: Color
    public let labelStyle: Color
    public let valueStyle: Color
    @ViewBuilder public let value: Value

    public init(
        symbol: String,
        symbolColor: Color,
        label: LocalizedStringKey,
        background: Color = .freeStageSurface,
        labelStyle: Color = .freeLabelSecondary,
        valueStyle: Color = .freeLabel,
        @ViewBuilder value: () -> Value
    ) {
        self.symbol = symbol
        self.symbolColor = symbolColor
        self.label = label
        self.background = background
        self.labelStyle = labelStyle
        self.valueStyle = valueStyle
        self.value = value()
    }

    public var body: some View {
        HStack(alignment: .center, spacing: 6) {
            Image(systemName: symbol)
                .font(.system(.subheadline, design: .rounded, weight: .semibold))
                .foregroundStyle(symbolColor)
                .accessibilityHidden(true)

            Text(label)
                .font(FreeTypography.body)
                .foregroundStyle(labelStyle)

            value
                .font(FreeTypography.counter)
                .foregroundStyle(valueStyle)
        }
        .lineLimit(1)
        .fixedSize(horizontal: true, vertical: false)
        .padding(.horizontal, 14)
        .frame(minHeight: 40)
        .background(background, in: .capsule)
    }
}

public extension FreeStatPebble where Value == EmptyView {
    init(
        symbol: String,
        symbolColor: Color,
        label: LocalizedStringKey,
        background: Color = .freeStageSurface,
        labelStyle: Color = .freeLabelSecondary,
        valueStyle: Color = .freeLabel
    ) {
        self.init(
            symbol: symbol,
            symbolColor: symbolColor,
            label: label,
            background: background,
            labelStyle: labelStyle,
            valueStyle: valueStyle
        ) { EmptyView() }
    }
}

// MARK: - Escalating combo heat pill

/// Escalating 4-tier colour theme for combo streaks (`tint` -> `mint` -> `sun` -> `coral`),
/// pairing each background with its contrast-safe FreeKit ink.
public struct FreeComboHeatTheme: Equatable, Sendable {
    public let background: Color
    public let foreground: Color

    public init(streak: Int) {
        switch streak {
        case ...2:
            background = .freeTint
            foreground = .freeOnTint
        case 3:
            background = .freeMint
            foreground = .freeOnMint
        case 4:
            background = .freeSun
            foreground = .freeOnSun
        default:
            background = .freeCoral
            foreground = .freeOnCoral
        }
    }

    /// Compact 2-tier heat theme for dense HUD bars (`sun` up to ×3, `coral` at ×4+).
    public static func compact(streak: Int) -> FreeComboHeatTheme {
        streak >= 4
            ? FreeComboHeatTheme(background: .freeCoral, foreground: .freeOnCoral)
            : FreeComboHeatTheme(background: .freeSun, foreground: .freeOnSun)
    }

    public init(background: Color, foreground: Color) {
        self.background = background
        self.foreground = foreground
    }
}

/// Escalating Combo pill showing the flame icon, animated `×N` multiplier, and an optional
/// segmented fuel bar indicating remaining grace moves before the streak resets.
public struct FreeComboPebble: View {
    public enum Style: Sendable {
        /// Standard pill with `"Combo ×N"` label and 4-tier heat escalation.
        case standard
        /// Compact pill (`"×N"`) for dense multi-element HUD bars.
        case compact
    }

    public let streak: Int
    public var graceRemaining: Int?
    public var graceTotal: Int
    public var style: Style
    public var theme: FreeComboHeatTheme?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        streak: Int,
        graceRemaining: Int? = nil,
        graceTotal: Int = 3,
        style: Style = .standard,
        theme: FreeComboHeatTheme? = nil
    ) {
        self.streak = streak
        self.graceRemaining = graceRemaining
        self.graceTotal = graceTotal
        self.style = style
        self.theme = theme
    }

    private var resolvedTheme: FreeComboHeatTheme {
        if let theme { return theme }
        return style == .compact ? .compact(streak: streak) : FreeComboHeatTheme(streak: streak)
    }

    public var body: some View {
        let activeTheme = resolvedTheme
        let isCompact = style == .compact

        VStack(spacing: isCompact ? 2.5 : 4) {
            HStack(alignment: .center, spacing: isCompact ? 3 : 5) {
                Image(systemName: "flame.fill")
                    .font(.system(isCompact ? .caption2 : .subheadline, design: .rounded, weight: .bold))
                    .foregroundStyle(activeTheme.foreground)
                    .accessibilityHidden(true)

                if !isCompact {
                    Text("Combo")
                        .font(FreeTypography.body)
                        .foregroundStyle(activeTheme.foreground)
                }

                Text("×\(streak)")
                    .font(isCompact
                        ? .system(.caption, design: .rounded, weight: .heavy).monospacedDigit()
                        : FreeTypography.counter)
                    .foregroundStyle(activeTheme.foreground)
                    .contentTransition(reduceMotion ? .opacity : .numericText(value: Double(streak)))
                    .animation(FreeMotion.uiAnimation(reduceMotion: reduceMotion), value: streak)
            }
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)

            if let graceRemaining, graceTotal > 0 {
                HStack(spacing: isCompact ? 2 : 3) {
                    ForEach(0..<graceTotal, id: \.self) { index in
                        Capsule()
                            .fill(activeTheme.foreground.opacity(index < graceRemaining ? 0.92 : (isCompact ? 0.26 : 0.24)))
                            .frame(width: isCompact ? 9 : 18, height: isCompact ? 2.5 : 3)
                            .animation(.easeInOut(duration: 0.2), value: graceRemaining)
                    }
                }
                .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, isCompact ? 9 : 14)
        .padding(.vertical, isCompact ? 4 : 6)
        .frame(minHeight: isCompact ? 34 : 40)
        .background(activeTheme.background, in: .capsule)
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        if let graceRemaining, graceTotal > 0 {
            return "Combo ×\(streak), \(graceRemaining) of \(graceTotal) moves to keep streak"
        }
        return "Combo ×\(streak)"
    }
}

// MARK: - Progress bar

/// Smooth capsule progress gauge with gradient fill and optional glow.
public struct FreeProgressBar: View {
    public let progress: Double
    public var colors: [Color]
    public var height: CGFloat
    public var glowColor: Color?
    public var useDynamic: Bool

    public init(
        progress: Double,
        colors: [Color] = [.freeOcean, .freeMint],
        height: CGFloat = 6,
        glowColor: Color? = nil,
        useDynamic: Bool = true
    ) {
        self.progress = min(1, max(0, progress))
        self.colors = colors.isEmpty ? [.freeTint] : colors
        self.height = height
        self.glowColor = glowColor
        self.useDynamic = useDynamic
    }

    /// Convenience Best-score chase bar that shifts from ocean/mint -> mint/sun -> sun/coral.
    public static func bestChase(progress: Double, isNewBest: Bool, useDynamic: Bool, height: CGFloat = 5) -> FreeProgressBar {
        let clamped = min(1, max(0, progress))
        let colors: [Color]
        if isNewBest {
            colors = [.freeSun, .freeCoral]
        } else if clamped >= 0.85 {
            colors = [.freeMint, .freeSun]
        } else {
            colors = [.freeOcean, .freeMint]
        }
        let glow: Color? = useDynamic && (isNewBest || clamped >= 0.85) ? .freeSun.opacity(0.55) : nil
        return FreeProgressBar(progress: clamped, colors: colors, height: height, glowColor: glow, useDynamic: useDynamic)
    }

    public var body: some View {
        GeometryReader { proxy in
            let width = max(0, proxy.size.width * progress)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(.freeFill)

                if width > 0 {
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: colors,
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(height + 1, width))
                        .shadow(color: glowColor ?? .clear, radius: glowColor != nil ? 4 : 0)
                        .animation(useDynamic ? FreeMotion.popAnimation : .easeInOut(duration: 0.22), value: progress)
                }
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

// MARK: - Floating score delta chip

/// Animated `+points` chip that pops, floats upward, and fades out beside a score counter.
public struct FreeDeltaChip: View {
    public let points: Int
    public let color: Color
    public let isEmphasized: Bool
    public var riseHeight: CGFloat

    @State private var rise = false
    @State private var fade = false

    public init(
        points: Int,
        color: Color = .freeTint,
        isEmphasized: Bool = false,
        riseHeight: CGFloat = 22
    ) {
        self.points = points
        self.color = color
        self.isEmphasized = isEmphasized
        self.riseHeight = riseHeight
    }

    public var body: some View {
        Text("+\(points.formatted())")
            .font(.system(isEmphasized ? .subheadline : .caption, design: .rounded, weight: .bold).monospacedDigit())
            .foregroundStyle(isEmphasized ? color : .freeLabelSecondary)
            .fixedSize()
            .scaleEffect(rise ? 1.0 : 0.7)
            .offset(y: rise ? (fade ? -riseHeight : -(riseHeight * 0.45)) : 4)
            .opacity(rise ? (fade ? 0 : 1) : 0)
            .onAppear {
                withAnimation(.spring(duration: 0.28, bounce: 0.35)) { rise = true }
                withAnimation(.easeOut(duration: 0.35).delay(0.42)) { fade = true }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

// MARK: - Level & pressure badges

/// Compact `LVL N` capsule pill with monospaced numeric transitions.
public struct FreeLevelBadge: View {
    public let level: Int
    public var prefix: String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(level: Int, prefix: String = "LVL") {
        self.level = level
        self.prefix = prefix
    }

    public var body: some View {
        HStack(spacing: 4) {
            Text(prefix)
                .font(.system(.caption2, design: .rounded, weight: .heavy))
                .tracking(0.6)
                .opacity(0.82)
                .lineLimit(1)
            Text(level, format: .number)
                .font(.system(.headline, design: .rounded, weight: .heavy).monospacedDigit())
                .lineLimit(1)
                .contentTransition(reduceMotion ? .opacity : .numericText(value: Double(level)))
        }
        .fixedSize(horizontal: true, vertical: false)
        .foregroundStyle(.freeOnTint)
        .padding(.horizontal, 11)
        .frame(minHeight: 34)
        .background(.freeTint, in: .capsule)
        .animation(FreeMotion.uiAnimation(reduceMotion: reduceMotion), value: level)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Level \(level)")
    }
}

/// Standardized urgency badge for timed levels, move limits, or custom countdown pressure.
public struct FreePressureBadge: View {
    public enum Kind: Sendable {
        case timer(remaining: Double, isRunning: Bool, isTwist: Bool = false, urgentThreshold: Double = 7.0)
        case moves(remaining: Int, urgentThreshold: Int = 3)
        case custom(
            symbol: String,
            text: String,
            accessibilityLabel: String,
            isUrgent: Bool,
            calmBackground: Color = .freeOcean,
            calmForeground: Color = .freeOnOcean,
            animationValue: Int = 0
        )
    }

    public let kind: Kind
    public var useDynamic: Bool

    public init(kind: Kind, useDynamic: Bool = true) {
        self.kind = kind
        self.useDynamic = useDynamic
    }

    public var body: some View {
        switch kind {
        case .timer(let remaining, let isRunning, let isTwist, let urgentThreshold):
            let isUrgent = remaining <= urgentThreshold
            let formatted = remaining < 10
                ? String(format: "%.1fs", max(0, remaining))
                : "\(Int(ceil(remaining)))s"
            let bg: Color = isUrgent ? .freeCoral : .freeSun
            let fg: Color = isUrgent ? .freeOnCoral : .freeOnSun
            let halfBeat = Int(remaining * 2)

            HStack(spacing: 4) {
                Image(systemName: isTwist ? "bolt.fill" : "timer")
                    .font(.system(.caption2, design: .rounded, weight: .heavy))
                Text(formatted)
                    .font(.system(.subheadline, design: .rounded, weight: .heavy).monospacedDigit())
                    .lineLimit(1)
            }
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(fg)
            .padding(.horizontal, 11)
            .frame(minWidth: 62, minHeight: 34)
            .background(bg, in: .capsule)
            .scaleEffect(useDynamic && isUrgent && isRunning ? (halfBeat.isMultiple(of: 2) ? 1.07 : 0.98) : 1.0)
            .animation(.easeInOut(duration: 0.18), value: halfBeat)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(Int(ceil(remaining))) seconds remaining")

        case .moves(let remaining, let urgentThreshold):
            let isUrgent = remaining <= urgentThreshold
            let label = remaining == 1
                ? String(localized: "1 move left!")
                : String(localized: "\(remaining) moves left!")

            HStack(spacing: 5) {
                Image(systemName: "scope")
                    .font(.system(.caption, design: .rounded, weight: .heavy))
                Text(label)
                    .font(.system(.caption, design: .rounded, weight: .heavy).monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .contentTransition(.numericText(value: Double(remaining)))
            }
            .foregroundStyle(isUrgent ? .freeOnCoral : .freeOnSun)
            .padding(.horizontal, 11)
            .frame(minHeight: 34)
            .background(isUrgent ? .freeCoral : .freeSun, in: .capsule)
            .fixedSize(horizontal: true, vertical: false)
            .scaleEffect(useDynamic && isUrgent ? 1.06 : 1.0)
            .animation(.spring(duration: 0.28, bounce: 0.42), value: remaining)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)

        case .custom(let symbol, let text, let a11y, let isUrgent, let calmBg, let calmFg, let animValue):
            HStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(.caption, design: .rounded, weight: .heavy))
                Text(text)
                    .font(.system(.caption, design: .rounded, weight: .heavy).monospacedDigit())
                    .lineLimit(1)
            }
            .foregroundStyle(isUrgent ? .freeOnCoral : calmFg)
            .padding(.horizontal, 10)
            .frame(minHeight: 34)
            .background(isUrgent ? .freeCoral : calmBg, in: .capsule)
            .fixedSize(horizontal: true, vertical: false)
            .scaleEffect(useDynamic && isUrgent ? 1.06 : 1.0)
            .animation(.spring(duration: 0.28, bounce: 0.42), value: animValue)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(a11y)
        }
    }
}

// MARK: - Minted arcade token coins

/// A minted FreeKit gold arcade coin representing a retry token, life, or collectible credit.
/// Filled coins shine in `Free.sun` with an embossed inner rim and vertical arcade coin slot;
/// empty slots render as exact-size dashed sockets so rows stay dead-level.
public struct FreeTokenCoinView: View {
    public enum State: Equatable, Sendable {
        case filled
        case empty
        /// Empty dashed socket tuned for dark or vibrant gradient surfaces.
        case emptyOnDark
    }

    public let state: State
    public var size: CGFloat

    public init(state: State, size: CGFloat = 20) {
        self.state = state
        self.size = size
    }

    public var body: some View {
        ZStack {
            switch state {
            case .filled:
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [.freeSun, Color(red: 0.96, green: 0.72, blue: 0.16)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay {
                        Circle()
                            .strokeBorder(Color(red: 0.72, green: 0.48, blue: 0.04).opacity(0.65), lineWidth: max(1.0, size * 0.07))
                    }
                    .overlay {
                        Circle()
                            .inset(by: size * 0.16)
                            .strokeBorder(Color.freeMidnight.opacity(0.28), lineWidth: max(0.9, size * 0.055))
                    }
                    .overlay {
                        Capsule()
                            .fill(Color.freeMidnight.opacity(0.75))
                            .frame(width: max(2.0, size * 0.14), height: size * 0.36)
                    }

            case .empty:
                Circle()
                    .fill(.freeFill.opacity(0.55))
                    .overlay {
                        Circle()
                            .strokeBorder(
                                .freeLabelSecondary.opacity(0.45),
                                style: StrokeStyle(
                                    lineWidth: max(1.2, size * 0.075),
                                    dash: [max(2.5, size * 0.14), max(2.0, size * 0.12)]
                                )
                            )
                    }

            case .emptyOnDark:
                Circle()
                    .fill(Color.freeCloud50.opacity(0.10))
                    .overlay {
                        Circle()
                            .strokeBorder(
                                Color.freeCloud50.opacity(0.45),
                                style: StrokeStyle(
                                    lineWidth: max(1.5, size * 0.07),
                                    dash: [max(3.0, size * 0.14), max(2.5, size * 0.12)]
                                )
                            )
                    }
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// A dead-level horizontal row of minted arcade coins with filled -> empty slots.
public struct FreeTokenCoinRow: View {
    public let remaining: Int
    public let total: Int
    public var coinSize: CGFloat
    public var spacing: CGFloat
    public var onDarkSurface: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        remaining: Int,
        total: Int,
        coinSize: CGFloat = 20,
        spacing: CGFloat = 5,
        onDarkSurface: Bool = false
    ) {
        self.remaining = remaining
        self.total = total
        self.coinSize = coinSize
        self.spacing = spacing
        self.onDarkSurface = onDarkSurface
    }

    public var body: some View {
        HStack(alignment: .center, spacing: spacing) {
            ForEach(0..<total, id: \.self) { index in
                let filled = index < remaining
                FreeTokenCoinView(
                    state: filled ? .filled : (onDarkSurface ? .emptyOnDark : .empty),
                    size: coinSize
                )
                .animation(FreeMotion.uiAnimation(reduceMotion: reduceMotion), value: filled)
            }
        }
    }
}

/// HUD capsule showing minted coins up to `total`, expanding smoothly to `🪙 ×N` above `total`.
public struct FreeTokenCoinsPebble: View {
    public let remaining: Int
    public let total: Int
    public var coinSize: CGFloat
    public var emptyAccessibilityLabel: String
    public var accessibilityLabelFormat: (Int) -> String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        remaining: Int,
        total: Int,
        coinSize: CGFloat = 19,
        emptyAccessibilityLabel: String = "No retry coins left, final chance",
        accessibilityLabelFormat: @escaping (Int) -> String = { "\($0) retry coins remaining" }
    ) {
        self.remaining = remaining
        self.total = total
        self.coinSize = coinSize
        self.emptyAccessibilityLabel = emptyAccessibilityLabel
        self.accessibilityLabelFormat = accessibilityLabelFormat
    }

    public var body: some View {
        Group {
            if remaining > total {
                HStack(alignment: .center, spacing: 5) {
                    FreeTokenCoinView(state: .filled, size: coinSize)
                    Text("×\(remaining)")
                        .font(.system(.subheadline, design: .rounded, weight: .heavy).monospacedDigit())
                        .foregroundStyle(.freeLabel)
                        .contentTransition(reduceMotion ? .opacity : .numericText(value: Double(remaining)))
                }
            } else {
                FreeTokenCoinRow(
                    remaining: remaining,
                    total: total,
                    coinSize: coinSize,
                    spacing: 5,
                    onDarkSurface: false
                )
            }
        }
        .padding(.horizontal, 10)
        .frame(minHeight: 34)
        .background(.freeStageSurface, in: .capsule)
        .overlay {
            if remaining == 0 {
                Capsule()
                    .strokeBorder(Color.freeCoral.opacity(0.55), lineWidth: 1.5)
            } else if remaining > total {
                Capsule()
                    .strokeBorder(Color.freeSun.opacity(0.75), lineWidth: 1.5)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(remaining == 0 ? emptyAccessibilityLabel : accessibilityLabelFormat(remaining))
    }
}

// MARK: - Celebratory milestone toast banner

/// Non-blocking golden celebration pill that springs in from the top of the stage when a
/// player earns a bonus coin, crosses a score milestone, or unlocks a reward.
public struct FreeMilestoneBanner<Leading: View>: View {
    public let title: String
    public let subtitle: String?
    public let useDynamic: Bool
    @ViewBuilder public let leading: Leading

    @State private var appeared = false
    @State private var spun = false

    public init(
        title: String,
        subtitle: String? = nil,
        useDynamic: Bool = true,
        @ViewBuilder leading: () -> Leading
    ) {
        self.title = title
        self.subtitle = subtitle
        self.useDynamic = useDynamic
        self.leading = leading()
    }

    public var body: some View {
        HStack(alignment: .center, spacing: 11) {
            ZStack {
                Circle()
                    .fill(Color.freeMidnight.opacity(0.16))
                    .frame(width: 36, height: 36)

                leading
                    .rotation3DEffect(
                        .degrees(useDynamic && spun ? 360 : 0),
                        axis: (x: 0, y: 1, z: 0)
                    )
                    .shadow(color: Color.freeMidnight.opacity(0.28), radius: 4, y: 2)
            }

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(.headline, design: .rounded, weight: .black))
                    .foregroundStyle(.freeOnSun)
                    .lineLimit(1)

                if let subtitle {
                    Text(subtitle)
                        .font(.system(.caption, design: .rounded, weight: .bold).monospacedDigit())
                        .foregroundStyle(Color.freeOnSun.opacity(0.76))
                        .lineLimit(1)
                }
            }

            Image(systemName: "sparkles")
                .font(.system(.headline, design: .rounded, weight: .bold))
                .foregroundStyle(.freeCoral)
                .accessibilityHidden(true)
        }
        .padding(.leading, 10)
        .padding(.trailing, 16)
        .padding(.vertical, 9)
        .background {
            Capsule()
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 1.0, green: 0.91, blue: 0.36),
                            .freeSun,
                            Color(red: 0.97, green: 0.74, blue: 0.16),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay {
                    Capsule()
                        .strokeBorder(Color.freeCloud50.opacity(0.85), lineWidth: 2.0)
                }
                .shadow(color: Color.freeSun.opacity(0.55), radius: 16, y: 6)
                .shadow(color: Color.freeMidnight.opacity(0.22), radius: 8, y: 4)
        }
        .scaleEffect(appeared ? 1.0 : (useDynamic ? 0.62 : 0.96))
        .offset(y: appeared ? 0 : (useDynamic ? -26 : 0))
        .opacity(appeared ? 1 : 0)
        .onAppear {
            if useDynamic {
                withAnimation(.spring(duration: 0.44, bounce: 0.46)) {
                    appeared = true
                }
                withAnimation(.easeInOut(duration: 0.65).delay(0.10)) {
                    spun = true
                }
            } else {
                withAnimation(.easeOut(duration: 0.2)) {
                    appeared = true
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
    }
}

public extension FreeMilestoneBanner where Leading == FreeTokenCoinView {
    /// Convenience milestone banner displaying a spinning FreeKit minted gold coin.
    init(title: String, subtitle: String? = nil, useDynamic: Bool = true) {
        self.init(title: title, subtitle: subtitle, useDynamic: useDynamic) {
            FreeTokenCoinView(state: .filled, size: 28)
        }
    }
}

// MARK: - Live challenge card

/// Compact objective strip pairing an accented emblem, title, live progress counter,
/// animated progress bar, and optional trailing constraint badge (timer / moves / custom).
public struct FreeChallengeCard<Trailing: View>: View {
    public let symbol: String
    public let accentColor: Color
    public let foregroundOnAccent: Color
    public let title: String
    public let progressLabel: String
    public let progress: Double
    public let numericValue: Double
    public let useDynamic: Bool
    @ViewBuilder public let trailing: Trailing

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        symbol: String,
        accentColor: Color,
        foregroundOnAccent: Color,
        title: String,
        progressLabel: String,
        progress: Double,
        numericValue: Double = 0,
        useDynamic: Bool = true,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.symbol = symbol
        self.accentColor = accentColor
        self.foregroundOnAccent = foregroundOnAccent
        self.title = title
        self.progressLabel = progressLabel
        self.progress = progress
        self.numericValue = numericValue
        self.useDynamic = useDynamic
        self.trailing = trailing()
    }

    public var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: FreeRadius.md, style: .continuous)
                    .fill(accentColor)
                    .frame(width: 40, height: 40)

                Image(systemName: symbol)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(foregroundOnAccent)
            }
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(title)
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .foregroundStyle(.freeLabel)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)

                    Spacer(minLength: 4)

                    Text(progressLabel)
                        .font(.system(.caption, design: .rounded, weight: .bold).monospacedDigit())
                        .foregroundStyle(.freeLabelSecondary)
                        .lineLimit(1)
                        .contentTransition(reduceMotion ? .opacity : .numericText(value: numericValue))
                }

                FreeProgressBar(
                    progress: progress,
                    colors: [accentColor],
                    height: 6,
                    useDynamic: useDynamic
                )
            }

            trailing
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(.freeStageSurface, in: .rect(cornerRadius: FreeRadius.lg, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

public extension FreeChallengeCard where Trailing == EmptyView {
    init(
        symbol: String,
        accentColor: Color,
        foregroundOnAccent: Color,
        title: String,
        progressLabel: String,
        progress: Double,
        numericValue: Double = 0,
        useDynamic: Bool = true
    ) {
        self.init(
            symbol: symbol,
            accentColor: accentColor,
            foregroundOnAccent: foregroundOnAccent,
            title: title,
            progressLabel: progressLabel,
            progress: progress,
            numericValue: numericValue,
            useDynamic: useDynamic
        ) { EmptyView() }
    }
}
