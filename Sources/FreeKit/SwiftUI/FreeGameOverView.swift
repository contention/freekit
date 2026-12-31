//  FreeGameOverView.swift
//  Choreographed end-of-run overlay for FreeKit games: frosted canvas scrim, living
//  ambient/confetti backdrop, animated score count-up card with Best comparison gauge,
//  run stat tiles, and breathing shimmering CTA or single-finger tap-anywhere restart.

import SwiftUI

// MARK: - Run stat model & tile

/// One metric shown in the end-of-run summary row.
public struct FreeRunStat: Identifiable, Sendable {
    public let id: String
    public let symbol: String
    public let tint: Color
    public let value: String
    public let label: String

    public init(id: String? = nil, symbol: String, tint: Color, value: String, label: String) {
        self.id = id ?? "\(symbol)_\(label)"
        self.symbol = symbol
        self.tint = tint
        self.value = value
        self.label = label
    }
}

/// Compact stat card on a run summary or end-of-game screen.
public struct FreeRunStatTile: View {
    public let stat: FreeRunStat

    public init(_ stat: FreeRunStat) {
        self.stat = stat
    }

    public init(symbol: String, tint: Color, value: String, label: String) {
        self.stat = FreeRunStat(symbol: symbol, tint: tint, value: value, label: label)
    }

    public var body: some View {
        VStack(spacing: 6) {
            Image(systemName: stat.symbol)
                .font(.system(.headline, design: .rounded, weight: .bold))
                .foregroundStyle(stat.tint)
                .accessibilityHidden(true)

            Text(stat.value)
                .font(.system(.title3, design: .rounded, weight: .bold).monospacedDigit())
                .foregroundStyle(.freeLabel)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            Text(stat.label)
                .font(.system(.caption, design: .rounded, weight: .medium))
                .foregroundStyle(.freeLabelSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity)
        .background(.freeStageSurface, in: .rect(cornerRadius: FreeRadius.lg, style: .continuous))
    }
}

// MARK: - Signature action pills

/// Primary or secondary FreeKit game-stage CTA capsule with optional diagonal sheen sweep.
public struct FreeActionPill<Content: View>: View {
    public enum Emphasis: Sendable {
        case primary
        case secondary
    }

    public let emphasis: Emphasis
    public var showsSheen: Bool
    public var minHeight: CGFloat
    public var fullWidth: Bool
    @ViewBuilder public let content: Content

    public init(
        emphasis: Emphasis = .primary,
        showsSheen: Bool = true,
        minHeight: CGFloat? = nil,
        fullWidth: Bool = false,
        @ViewBuilder content: () -> Content
    ) {
        self.emphasis = emphasis
        self.showsSheen = showsSheen
        self.minHeight = minHeight ?? (emphasis == .primary ? 54 : 46)
        self.fullWidth = fullWidth
        self.content = content()
    }

    public var body: some View {
        let isPrimary = emphasis == .primary
        content
            .foregroundStyle(isPrimary ? .freeOnTint : .freeLabel)
            .padding(.horizontal, isPrimary ? 24 : 22)
            .padding(.vertical, isPrimary ? 10 : 0)
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: minHeight)
            .background(isPrimary ? .freeTint : .freeStageSurface, in: .capsule)
            .overlay {
                if isPrimary, showsSheen {
                    FreeSheenSweepOverlay()
                        .clipShape(.capsule)
                }
            }
            .shadow(color: isPrimary ? Color.freeTint.opacity(0.35) : .clear, radius: isPrimary ? 14 : 0, y: isPrimary ? 6 : 0)
    }
}

// MARK: - End-of-run overlay

/// Choreographed end-of-run summary overlay layered over a finished game stage.
///
/// Supports two interaction models:
/// - **Tap anywhere** (`tapAnywhereAction != nil`): installs a shell-safe `FreeOneFingerTap`
///   so a single-finger tap restarts while FreeKit's two-finger tap still opens the menu,
///   rendering a shimmering primary capsule prompt below the stats.
/// - **Explicit buttons** (`tapAnywhereAction == nil`): renders the supplied `actions` slot
///   (for example, Retry Level + Start Again) once the reveal settles.
public struct FreeGameOverView<Emblem: View, Actions: View>: View {
    public let headline: LocalizedStringKey
    public let subheadline: LocalizedStringKey?
    public let scoreTitle: LocalizedStringKey
    public let score: Int
    public let bestScore: Int
    public let bestBeforeGame: Int
    public let isNewBest: Bool
    public let isCelebratory: Bool
    public let isCloseToBest: Bool
    public let stats: [FreeRunStat]
    public let useDynamic: Bool
    public let entranceDelay: Double
    public let interactionDelay: Double
    public let horizontalMargin: CGFloat
    public let tapAnywherePrompt: LocalizedStringKey
    public let tapAnywhereAccessibilityHint: LocalizedStringKey
    public let tapAnywhereAction: (() -> Void)?
    @ViewBuilder public let emblem: () -> Emblem
    @ViewBuilder public let actions: (_ acceptsInput: Bool) -> Actions

    @State private var acceptsTap = false
    @State private var cardVisible = false
    @State private var statsVisible = false
    @State private var ctaVisible = false
    @State private var ctaBreathing = false
    @State private var countUpStart: Date? = nil
    @State private var finishedCountUp = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var effectiveDynamic: Bool { useDynamic && !reduceMotion }
    private var beatMargin: Int { max(0, score - bestBeforeGame) }
    private var remainingToBest: Int { max(0, bestScore - score) }

    public init(
        headline: LocalizedStringKey,
        subheadline: LocalizedStringKey? = nil,
        scoreTitle: LocalizedStringKey = "FINAL SCORE",
        score: Int,
        bestScore: Int,
        bestBeforeGame: Int = 0,
        isNewBest: Bool,
        isCelebratory: Bool? = nil,
        isCloseToBest: Bool? = nil,
        stats: [FreeRunStat] = [],
        useDynamic: Bool = true,
        entranceDelay: Double = 0.45,
        interactionDelay: Double = 0.95,
        horizontalMargin: CGFloat = FreeSpace.s5,
        tapAnywherePrompt: LocalizedStringKey = "Tap anywhere to play again",
        tapAnywhereAccessibilityHint: LocalizedStringKey = "Starts a new game",
        tapAnywhereAction: (() -> Void)? = nil,
        @ViewBuilder emblem: @escaping () -> Emblem,
        @ViewBuilder actions: @escaping (_ acceptsInput: Bool) -> Actions
    ) {
        self.headline = headline
        self.subheadline = subheadline
        self.scoreTitle = scoreTitle
        self.score = score
        self.bestScore = bestScore
        self.bestBeforeGame = bestBeforeGame
        self.isNewBest = isNewBest
        self.isCelebratory = isCelebratory ?? isNewBest
        self.isCloseToBest = isCloseToBest ?? (!isNewBest && bestScore > 0 && score * 100 >= bestScore * 80)
        self.stats = stats
        self.useDynamic = useDynamic
        self.entranceDelay = entranceDelay
        self.interactionDelay = interactionDelay
        self.horizontalMargin = horizontalMargin
        self.tapAnywherePrompt = tapAnywherePrompt
        self.tapAnywhereAccessibilityHint = tapAnywhereAccessibilityHint
        self.tapAnywhereAction = tapAnywhereAction
        self.emblem = emblem
        self.actions = actions
    }

    public var body: some View {
        let isTapAnywhere = tapAnywhereAction != nil

        ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)
                .ignoresSafeArea()
            Color.freeCanvas
                .opacity(0.76)
                .ignoresSafeArea()

            if effectiveDynamic {
                FreeBackdropCanvas(style: isCelebratory ? .celebration : .ambient)
                    .ignoresSafeArea()
            }

            GeometryReader { proxy in
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 22) {
                        heroHeader

                        scoreCard
                            .scaleEffect(cardVisible ? 1 : (effectiveDynamic ? 0.86 : 1))
                            .offset(y: cardVisible ? 0 : (effectiveDynamic ? 22 : 0))
                            .opacity(cardVisible ? 1 : 0)

                        if !stats.isEmpty {
                            HStack(spacing: 10) {
                                ForEach(stats) { stat in
                                    FreeRunStatTile(stat)
                                }
                            }
                            .offset(y: statsVisible ? 0 : (effectiveDynamic ? 18 : 0))
                            .opacity(statsVisible ? 1 : 0)
                        }

                        ctaSection
                            .scaleEffect(ctaVisible ? (ctaBreathing ? 1.035 : 1.0) : (effectiveDynamic ? 0.88 : 1))
                            .opacity(ctaVisible ? 1 : 0)
                    }
                    .padding(.horizontal, horizontalMargin)
                    .padding(.vertical, 28)
                    .frame(maxWidth: 440)
                    .frame(maxWidth: .infinity, minHeight: proxy.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            .accessibilityElement(children: isTapAnywhere ? .combine : .contain)
            .accessibilityAddTraits(isTapAnywhere ? .isButton : [])
            .accessibilityHint(isTapAnywhere ? tapAnywhereAccessibilityHint : "")
            .modifier(OptionalTapAccessibilityAction(action: tapAnywhereAction))
        }
        .overlay {
            if let tapAnywhereAction {
                FreeOneFingerTap {
                    guard acceptsTap else { return }
                    FreeHaptics.pop(0.75)
                    tapAnywhereAction()
                }
                .ignoresSafeArea()
                .accessibilityHidden(true)
            }
        }
        .freeFadeIn(delay: entranceDelay)
        .task {
            try? await Task.sleep(for: .seconds(entranceDelay + 0.08))
            await MainActor.run {
                withAnimation(effectiveDynamic ? .spring(duration: 0.48, bounce: 0.34) : .easeInOut(duration: 0.25)) {
                    cardVisible = true
                }
                countUpStart = .now
                if !effectiveDynamic {
                    finishedCountUp = true
                }
            }

            try? await Task.sleep(for: .seconds(0.18))
            await MainActor.run {
                withAnimation(effectiveDynamic ? .spring(duration: 0.45, bounce: 0.32) : .easeInOut(duration: 0.25)) {
                    statsVisible = true
                }
            }

            if effectiveDynamic {
                try? await Task.sleep(for: .seconds(0.50))
                await MainActor.run {
                    finishedCountUp = true
                    if isCelebratory {
                        FreeHaptics.celebrate()
                    } else {
                        FreeHaptics.pop(0.65)
                    }
                }
            }

            let remainingWait = max(0.05, interactionDelay - (entranceDelay + 0.76))
            try? await Task.sleep(for: .seconds(remainingWait))
            await MainActor.run {
                acceptsTap = true
                withAnimation(effectiveDynamic ? .spring(duration: 0.42, bounce: 0.36) : .easeInOut(duration: 0.25)) {
                    ctaVisible = true
                }
                if effectiveDynamic {
                    withAnimation(.easeInOut(duration: 1.35).repeatForever(autoreverses: true).delay(0.35)) {
                        ctaBreathing = true
                    }
                }
            }
        }
    }

    private var heroHeader: some View {
        VStack(spacing: 12) {
            emblem()

            VStack(spacing: 4) {
                Text(headline)
                    .font(.system(.title, design: .rounded, weight: .bold))
                    .foregroundStyle(.freeLabel)
                    .multilineTextAlignment(.center)

                if let subheadline {
                    Text(subheadline)
                        .font(FreeTypography.reading)
                        .foregroundStyle(.freeLabelSecondary)
                }
            }
        }
        .scaleEffect(cardVisible ? 1 : (effectiveDynamic ? 0.80 : 1))
        .opacity(cardVisible ? 1 : 0)
    }

    private var scoreCard: some View {
        VStack(spacing: 16) {
            VStack(spacing: 4) {
                Text(scoreTitle)
                    .font(.system(.caption, design: .rounded, weight: .bold))
                    .tracking(1.4)
                    .foregroundStyle(.freeLabelSecondary)

                animatedScoreText
                    .scaleEffect(finishedCountUp && effectiveDynamic ? 1.0 : (effectiveDynamic ? 0.96 : 1.0))
                    .animation(.spring(duration: 0.32, bounce: 0.45), value: finishedCountUp)
            }

            bestComparisonSection
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 24)
        .frame(maxWidth: .infinity)
        .background {
            RoundedRectangle(cornerRadius: FreeRadius.xl, style: .continuous)
                .fill(.freeStageSurface)
                .overlay {
                    if isNewBest {
                        RoundedRectangle(cornerRadius: FreeRadius.xl, style: .continuous)
                            .strokeBorder(
                                LinearGradient(
                                    colors: [.freeSun, .freeCoral, .freeMint],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 2.5
                            )
                    }
                }
                .shadow(
                    color: isNewBest
                        ? Color.freeSun.opacity(0.28)
                        : Color.black.opacity(0.10),
                    radius: isNewBest ? 24 : 16,
                    y: 10
                )
        }
    }

    @ViewBuilder private var animatedScoreText: some View {
        if effectiveDynamic, let start = countUpStart, !finishedCountUp {
            TimelineView(.animation) { timeline in
                let elapsed = max(0, timeline.date.timeIntervalSince(start))
                let t = min(1.0, elapsed / 0.65)
                let eased = 1.0 - pow(1.0 - t, 3)
                let displayed = Int((Double(score) * eased).rounded())
                Text(displayed, format: .number)
                    .freeNumeralFont()
                    .foregroundStyle(.freeLabel)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
        } else {
            Text(score, format: .number)
                .freeNumeralFont()
                .foregroundStyle(.freeLabel)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
    }

    @ViewBuilder private var bestComparisonSection: some View {
        if isNewBest {
            HStack(spacing: 8) {
                Image(systemName: bestBeforeGame > 0 ? "trophy.fill" : "star.fill")
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                if bestBeforeGame > 0 {
                    Text("Beat your best by +\(beatMargin.formatted())")
                } else {
                    Text("Your first high score!")
                }
            }
            .font(.system(.subheadline, design: .rounded, weight: .bold))
            .foregroundStyle(.freeOnSun)
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .background(
                LinearGradient(colors: [.freeSun, .freeMint], startPoint: .leading, endPoint: .trailing),
                in: .capsule
            )
        } else if bestScore > 0 {
            let ratio = min(1.0, max(0.0, Double(score) / Double(bestScore)))
            VStack(spacing: 8) {
                HStack {
                    Label("Best \(bestScore.formatted())", systemImage: "trophy.fill")
                        .font(.system(.footnote, design: .rounded, weight: .semibold))
                        .foregroundStyle(.freeLabelSecondary)
                    Spacer()
                    Text("\(remainingToBest.formatted()) to beat")
                        .font(.system(.footnote, design: .rounded, weight: .bold).monospacedDigit())
                        .foregroundStyle(isCloseToBest ? .freeCoral : .freeTint)
                }

                GeometryReader { proxy in
                    let targetWidth = proxy.size.width * (statsVisible ? ratio : 0)
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(.freeFill)
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: isCloseToBest
                                        ? [.freeMint, .freeSun, .freeCoral]
                                        : [.freeOcean, .freeMint],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: max(targetWidth > 0 ? 8 : 0, targetWidth))
                            .animation(
                                effectiveDynamic ? .spring(duration: 0.72, bounce: 0.16) : .easeInOut(duration: 0.25),
                                value: statsVisible
                            )
                    }
                }
                .frame(height: 10)
            }
            .padding(.top, 4)
        }
    }

    @ViewBuilder private var ctaSection: some View {
        if tapAnywhereAction != nil {
            FreeActionPill(emphasis: .primary, showsSheen: effectiveDynamic && acceptsTap) {
                HStack(spacing: 10) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(.headline, design: .rounded, weight: .bold))
                    Text(tapAnywherePrompt)
                        .font(.system(.headline, design: .rounded, weight: .semibold))
                }
            }
            .padding(.top, 4)
            .accessibilityHidden(true)
        } else {
            actions(acceptsTap)
                .padding(.top, 4)
        }
    }
}

private struct OptionalTapAccessibilityAction: ViewModifier {
    let action: (() -> Void)?

    func body(content: Content) -> some View {
        if let action {
            content.accessibilityAction { action() }
        } else {
            content
        }
    }
}

/// Default hero emblem for `FreeGameOverView`: `FreeCrownEmblem` when celebratory,
/// `FreeMosaicEmblem` otherwise.
public struct FreeGameOverDefaultEmblem: View {
    public let isCelebratory: Bool
    public let isCloseToBest: Bool
    public let useDynamic: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(isCelebratory: Bool, isCloseToBest: Bool, useDynamic: Bool) {
        self.isCelebratory = isCelebratory
        self.isCloseToBest = isCloseToBest
        self.useDynamic = useDynamic
    }

    public var body: some View {
        let active = useDynamic && !reduceMotion
        if isCelebratory {
            FreeCrownEmblem(useDynamic: active)
        } else {
            FreeMosaicEmblem(isHighlighted: isCloseToBest, useDynamic: active)
        }
    }
}

public extension FreeGameOverView where Emblem == FreeGameOverDefaultEmblem {
    /// Convenience initializer using FreeKit's default emblems (`FreeCrownEmblem` when
    /// celebratory, `FreeMosaicEmblem` otherwise).
    init(
        headline: LocalizedStringKey,
        subheadline: LocalizedStringKey? = nil,
        scoreTitle: LocalizedStringKey = "FINAL SCORE",
        score: Int,
        bestScore: Int,
        bestBeforeGame: Int = 0,
        isNewBest: Bool,
        isCelebratory: Bool? = nil,
        isCloseToBest: Bool? = nil,
        stats: [FreeRunStat] = [],
        useDynamic: Bool = true,
        entranceDelay: Double = 0.45,
        interactionDelay: Double = 0.95,
        horizontalMargin: CGFloat = FreeSpace.s5,
        tapAnywherePrompt: LocalizedStringKey = "Tap anywhere to play again",
        tapAnywhereAccessibilityHint: LocalizedStringKey = "Starts a new game",
        tapAnywhereAction: (() -> Void)? = nil,
        @ViewBuilder actions: @escaping (_ acceptsInput: Bool) -> Actions
    ) {
        let celebratory = isCelebratory ?? isNewBest
        let close = isCloseToBest ?? (!isNewBest && bestScore > 0 && score * 100 >= bestScore * 80)
        self.init(
            headline: headline,
            subheadline: subheadline,
            scoreTitle: scoreTitle,
            score: score,
            bestScore: bestScore,
            bestBeforeGame: bestBeforeGame,
            isNewBest: isNewBest,
            isCelebratory: celebratory,
            isCloseToBest: close,
            stats: stats,
            useDynamic: useDynamic,
            entranceDelay: entranceDelay,
            interactionDelay: interactionDelay,
            horizontalMargin: horizontalMargin,
            tapAnywherePrompt: tapAnywherePrompt,
            tapAnywhereAccessibilityHint: tapAnywhereAccessibilityHint,
            tapAnywhereAction: tapAnywhereAction,
            emblem: {
                FreeGameOverDefaultEmblem(
                    isCelebratory: celebratory,
                    isCloseToBest: close,
                    useDynamic: useDynamic
                )
            },
            actions: actions
        )
    }
}

public extension FreeGameOverView where Emblem == FreeGameOverDefaultEmblem, Actions == EmptyView {
    /// Tap-anywhere convenience initializer using FreeKit's default emblems.
    init(
        headline: LocalizedStringKey,
        subheadline: LocalizedStringKey? = nil,
        scoreTitle: LocalizedStringKey = "FINAL SCORE",
        score: Int,
        bestScore: Int,
        bestBeforeGame: Int = 0,
        isNewBest: Bool,
        isCelebratory: Bool? = nil,
        isCloseToBest: Bool? = nil,
        stats: [FreeRunStat] = [],
        useDynamic: Bool = true,
        entranceDelay: Double = 0.45,
        interactionDelay: Double = 0.95,
        horizontalMargin: CGFloat = FreeSpace.s5,
        tapAnywherePrompt: LocalizedStringKey = "Tap anywhere to play again",
        tapAnywhereAccessibilityHint: LocalizedStringKey = "Starts a new game",
        tapAnywhereAction: @escaping () -> Void
    ) {
        self.init(
            headline: headline,
            subheadline: subheadline,
            scoreTitle: scoreTitle,
            score: score,
            bestScore: bestScore,
            bestBeforeGame: bestBeforeGame,
            isNewBest: isNewBest,
            isCelebratory: isCelebratory,
            isCloseToBest: isCloseToBest,
            stats: stats,
            useDynamic: useDynamic,
            entranceDelay: entranceDelay,
            interactionDelay: interactionDelay,
            horizontalMargin: horizontalMargin,
            tapAnywherePrompt: tapAnywherePrompt,
            tapAnywhereAccessibilityHint: tapAnywhereAccessibilityHint,
            tapAnywhereAction: tapAnywhereAction
        ) { _ in EmptyView() }
    }
}
