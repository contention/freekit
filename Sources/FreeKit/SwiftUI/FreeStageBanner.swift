//  FreeStageBanner.swift
//  Full-stage gradient transition cards (celebration / alert / notice), bonus chips,
//  and dark translucent footer strips for FreeKit games.

import SwiftUI

/// Animation state passed to the hero and footer slots of a `FreeStageCard`.
public struct FreeStageCardMotion: Sendable {
    public let elapsed: Double
    public let badgePopped: Bool
    public let footerPopped: Bool
    public let badgeWobble: Double
    public let starSpin: Double
    public let useDynamic: Bool
}

/// Curated multi-colour FreeKit gradients for full-stage transition cards.
public enum FreeStageGradient {
    /// Four rotating celebratory FreeKit gradients keyed by level or milestone number.
    public static func celebration(for step: Int) -> [Color] {
        switch ((step % 4) + 4) % 4 {
        case 1: [.freeCoral, .freeSun, .freeMint]
        case 2: [.freeOcean, .freeMint, .freeSun]
        case 3: [.freeCoral, .freeOcean, .freeMint]
        default: [.freeSun, .freeCoral, .freeOcean]
        }
    }

    /// High-urgency coral/sun gradient for timed notices.
    public static let timedAlert: [Color] = [.freeCoral, .freeSun, .freeCoral]

    /// Crisp ocean/mint/sun gradient for move-limit or tactical notices.
    public static let tacticalAlert: [Color] = [.freeOcean, .freeMint, .freeSun]
}

/// Full-stage vibrant FreeKit transition card covering a board or play area:
/// multi-colour gradient base, subtle contrast vignette, animated celebration or radar
/// backdrop, luminous rim border, playful slam-and-rock motion, and staggered spring reveal.
public struct FreeStageCard<Hero: View, Footer: View>: View {
    public enum Style: Sendable {
        /// Joyful level-clear or win celebration (sunburst wedges + shockwaves + 5-colour confetti).
        case celebration
        /// Urgent timed or constraint alert (pulsing radar rings + clock ticks + golden rim).
        case alert
    }

    public let style: Style
    public let gradientColors: [Color]
    public let cornerRadius: CGFloat
    public let useDynamic: Bool
    public let accessibilityLabel: String
    public let onDismiss: () -> Void
    @ViewBuilder public let hero: (FreeStageCardMotion) -> Hero
    @ViewBuilder public let footer: (FreeStageCardMotion) -> Footer

    @State private var startTime = Date.now
    @State private var cardPopped = false
    @State private var badgePopped = false
    @State private var footerPopped = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var effectiveDynamic: Bool { useDynamic && !reduceMotion }

    public init(
        style: Style,
        gradientColors: [Color],
        cornerRadius: CGFloat = FreeRadius.lg,
        useDynamic: Bool = true,
        accessibilityLabel: String,
        onDismiss: @escaping () -> Void,
        @ViewBuilder hero: @escaping (FreeStageCardMotion) -> Hero,
        @ViewBuilder footer: @escaping (FreeStageCardMotion) -> Footer
    ) {
        self.style = style
        self.gradientColors = gradientColors.isEmpty ? [.freeCoral, .freeSun, .freeMint] : gradientColors
        self.cornerRadius = cornerRadius
        self.useDynamic = useDynamic
        self.accessibilityLabel = accessibilityLabel
        self.onDismiss = onDismiss
        self.hero = hero
        self.footer = footer
    }

    /// Standard rotating 4-variant celebratory FreeKit gradient based on a level or milestone number.
    public static func celebrationGradient(for step: Int) -> [Color] {
        switch ((step % 4) + 4) % 4 {
        case 1: [.freeCoral, .freeSun, .freeMint]
        case 2: [.freeOcean, .freeMint, .freeSun]
        case 3: [.freeCoral, .freeOcean, .freeMint]
        default: [.freeSun, .freeCoral, .freeOcean]
        }
    }

    public var body: some View {
        let isCelebration = style == .celebration

        TimelineView(.animation(paused: !effectiveDynamic)) { timeline in
            let elapsed = max(0, timeline.date.timeIntervalSince(startTime))
            let slamWobble = sin(elapsed * 16.0) * exp(-elapsed * 3.8) * 4.2
            let idleRock: Double = isCelebration ? sin(elapsed * 5.2) * 1.35 : sin(elapsed * 7.0) * 1.15
            let cardAngle: Double = effectiveDynamic ? (slamWobble + idleRock) : 0
            let badgeWobble: Double = effectiveDynamic ? sin(elapsed * 8.5 + 0.6) * 2.6 : 0
            let starSpin: Double = effectiveDynamic ? elapsed * 1.4 : 0
            let motion = FreeStageCardMotion(
                elapsed: elapsed,
                badgePopped: badgePopped,
                footerPopped: footerPopped,
                badgeWobble: badgeWobble,
                starSpin: starSpin,
                useDynamic: effectiveDynamic
            )

            ZStack {
                // 1. Vivid full-stage gradient base
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: gradientColors,
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )

                // Subtle contrast vignette so foreground typography stays razor-sharp
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(
                        RadialGradient(
                            colors: [
                                Color.freeMidnight.opacity(isCelebration ? 0.10 : 0.22),
                                Color.freeMidnight.opacity(isCelebration ? 0.42 : 0.56),
                            ],
                            center: .center,
                            startRadius: 20,
                            endRadius: 240
                        )
                    )

                // 2. Animated celebration confetti or radar rings
                if effectiveDynamic {
                    if isCelebration {
                        FreeCelebrationCanvas(elapsed: elapsed)
                            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                    } else {
                        FreeRadarCanvas(elapsed: elapsed)
                            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                    }
                }

                // 3. Luminous rim border
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: isCelebration
                                ? [Color.white.opacity(0.75), Color.freeSun.opacity(0.55), Color.white.opacity(0.25)]
                                : [.freeSun, Color.white.opacity(0.85), Color.freeSun.opacity(0.75)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: isCelebration ? 3.5 : 4.0
                    )

                // 4. Hero & footer content
                VStack(spacing: 14) {
                    Spacer(minLength: 4)

                    hero(motion)

                    Spacer(minLength: 4)

                    footer(motion)
                        .offset(y: footerPopped ? 0 : (effectiveDynamic ? (isCelebration ? 24 : 20) : 0))
                        .scaleEffect(footerPopped ? 1.0 : (effectiveDynamic ? 0.88 : 1.0))
                        .opacity(footerPopped ? 1.0 : 0)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 18)
            }
            .shadow(color: Color.freeMidnight.opacity(0.32), radius: 22, y: 12)
            .rotationEffect(.degrees(cardAngle))
            .scaleEffect(cardPopped ? 1.0 : (effectiveDynamic ? 0.42 : 0.96))
            .opacity(cardPopped ? 1.0 : 0)
        }
        .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .onTapGesture(perform: onDismiss)
        .onAppear {
            startTime = .now
            if effectiveDynamic {
                withAnimation(.spring(duration: 0.42, bounce: 0.48)) {
                    cardPopped = true
                }
                withAnimation(.spring(duration: 0.46, bounce: 0.52).delay(0.08)) {
                    badgePopped = true
                }
                withAnimation(.spring(duration: 0.44, bounce: 0.36).delay(0.16)) {
                    footerPopped = true
                }
            } else {
                withAnimation(.easeOut(duration: 0.2)) {
                    cardPopped = true
                    badgePopped = true
                    footerPopped = true
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(accessibilityLabel)
    }
}

/// High-contrast celebratory bonus pill (e.g. `✨ +500`, `⚡ +120 speed`).
public struct FreeHeroBonusChip: View {
    public let icon: String
    public let text: String
    public let background: Color
    public let foreground: Color

    public init(icon: String, text: String, background: Color, foreground: Color) {
        self.icon = icon
        self.text = text
        self.background = background
        self.foreground = foreground
    }

    public var body: some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(.caption, design: .rounded, weight: .bold))
            Text(text)
                .font(.system(.subheadline, design: .rounded, weight: .heavy).monospacedDigit())
        }
        .foregroundStyle(foreground)
        .padding(.horizontal, 13)
        .padding(.vertical, 6)
        .background(background, in: .capsule)
        .shadow(color: Color.freeMidnight.opacity(0.24), radius: 6, y: 3)
    }
}

/// Dark translucent midnight footer strip used at the bottom of a `FreeStageCard` for
/// "UP NEXT" previews or objective reminders.
public struct FreeStageFooterStrip<Content: View>: View {
    public var cornerRadius: CGFloat
    public var showsBorder: Bool
    @ViewBuilder public let content: Content

    public init(
        cornerRadius: CGFloat = FreeRadius.lg,
        showsBorder: Bool = true,
        @ViewBuilder content: () -> Content
    ) {
        self.cornerRadius = cornerRadius
        self.showsBorder = showsBorder
        self.content = content()
    }

    public var body: some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Color.freeMidnight.opacity(0.76))
                    .overlay {
                        if showsBorder {
                            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.22), lineWidth: 1.2)
                        }
                    }
            )
    }
}

/// Punchy mint "GO" CTA capsule displayed at the bottom of alert/intro stage cards.
public struct FreeStageBannerButton: View {
    public let symbol: String
    public let title: LocalizedStringKey
    public let elapsed: Double
    public let useDynamic: Bool

    public init(
        symbol: String = "play.fill",
        title: LocalizedStringKey,
        elapsed: Double = 0,
        useDynamic: Bool = true
    ) {
        self.symbol = symbol
        self.title = title
        self.elapsed = elapsed
        self.useDynamic = useDynamic
    }

    public var body: some View {
        let breath: CGFloat = useDynamic ? CGFloat(1.0 + sin(elapsed * 5.0) * 0.03) : 1.0
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(.subheadline, design: .rounded, weight: .black))
            Text(title)
                .font(.system(.headline, design: .rounded, weight: .heavy))
        }
        .foregroundStyle(.freeOnMint)
        .padding(.horizontal, 22)
        .frame(maxWidth: .infinity, minHeight: 44)
        .background(.freeMint, in: .capsule)
        .shadow(color: Color.freeMidnight.opacity(0.28), radius: 8, y: 4)
        .scaleEffect(breath)
    }
}
