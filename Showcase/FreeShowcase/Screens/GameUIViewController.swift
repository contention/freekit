import FreeKit
import SwiftUI
import UIKit

/// Interactive SwiftUI catalogue screen showcasing FreeKit's shared game HUD primitives,
/// celebration effects, emblems, stage banners, game-over summary, and procedural audio.
@MainActor
final class GameUIViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Game UI & audio"
        view.backgroundColor = Free.canvas

        let host = UIHostingController(rootView: GameUICatalogueView())
        addChild(host)
        host.view.translatesAutoresizingMaskIntoConstraints = false
        host.view.backgroundColor = .clear
        view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        host.didMove(toParent: self)
    }
}

private struct GameUICatalogueView: View {
    @State private var streak = 3
    @State private var progress = 0.72
    @State private var coins = 3
    @State private var showGameOver = false
    @State private var showStageCard = false

    var body: some View {
        ZStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    section("HUD pebbles & gauges") {
                        HStack(spacing: 8) {
                            FreeLevelBadge(level: 7)
                            FreeComboPebble(streak: streak, graceRemaining: 2, graceTotal: 3)
                            FreeTokenCoinsPebble(remaining: coins, total: 3)
                        }

                        HStack(spacing: 8) {
                            FreeStatPebble(symbol: "trophy.fill", symbolColor: .freeOcean, label: "Best") {
                                Text(12_450, format: .number)
                            }
                            FreeStatPebble(
                                symbol: "crown.fill",
                                symbolColor: .freeOnSun,
                                label: "New best",
                                background: .freeSun,
                                labelStyle: .freeOnSun,
                                valueStyle: .freeOnSun
                            )
                        }

                        FreeProgressBar.bestChase(progress: progress, isNewBest: progress >= 1, useDynamic: true)

                        HStack(spacing: 8) {
                            FreePressureBadge(kind: .timer(remaining: 5.4, isRunning: true))
                            FreePressureBadge(kind: .moves(remaining: 2))
                            FreePressureBadge(
                                kind: .custom(
                                    symbol: "water.waves",
                                    text: "Rises in 2",
                                    accessibilityLabel: "Rises in 2 moves",
                                    isUrgent: false
                                )
                            )
                        }

                        FreeChallengeCard(
                            symbol: "star.fill",
                            accentColor: .freeSun,
                            foregroundOnAccent: .freeOnSun,
                            title: "Clear 6 stars",
                            progressLabel: "4 / 6",
                            progress: 4.0 / 6.0,
                            numericValue: 4
                        ) {
                            FreePressureBadge(kind: .timer(remaining: 18, isRunning: false))
                        }

                        HStack(spacing: 12) {
                            Button("Cycle combo") {
                                streak = streak >= 5 ? 2 : streak + 1
                                FreeHaptics.pop()
                                FreeAudio.shared.playChime(intensity: 1, streak: streak)
                            }
                            .buttonStyle(.borderedProminent)

                            Button("Step progress") {
                                progress = progress >= 1 ? 0.35 : min(1, progress + 0.25)
                                coins = coins == 0 ? 4 : coins - 1
                                FreeHaptics.tick()
                            }
                            .buttonStyle(.bordered)
                        }
                    }

                    section("Milestone banner & emblems") {
                        FreeMilestoneBanner(title: "1 coin earned!", subtitle: "10,000 pts bonus")
                            .frame(maxWidth: .infinity)

                        HStack(spacing: 32) {
                            FreeCrownEmblem(useDynamic: true)
                            FreeMosaicEmblem(isHighlighted: true, useDynamic: true)
                        }
                        .frame(maxWidth: .infinity)
                    }

                    section("Overlays & cards") {
                        HStack(spacing: 12) {
                            Button("Preview Game Over") {
                                FreeHaptics.celebrate()
                                FreeAudio.shared.playGameOver(isNewBest: true)
                                showGameOver = true
                            }
                            .buttonStyle(.borderedProminent)

                            Button("Preview Stage Card") {
                                FreeHaptics.pop()
                                FreeAudio.shared.playLevelClear(level: 3)
                                showStageCard = true
                            }
                            .buttonStyle(.bordered)
                        }
                    }

                    section("Shell buttons & colour-blind pieces") {
                        HStack(spacing: 12) {
                            FreeMenuButton(style: .compact) {}
                            FreeMenuButton(style: .labeled()) {}
                            FreeUndoButton(style: .compact) {}
                            FreeUndoButton(style: .compact, isEnabled: false) {}
                        }

                        HStack(spacing: 10) {
                            ForEach(0..<5, id: \.self) { index in
                                RoundedRectangle(cornerRadius: FreeRadius.md, style: .continuous)
                                    .fill(.freePiece(index))
                                    .frame(width: 48, height: 48)
                                    .overlay {
                                        Image(systemName: Free.pieceSymbol(index))
                                            .font(.system(size: 18, weight: .bold))
                                            .foregroundStyle(.freeOnPiece(index))
                                    }
                            }
                        }
                    }

                    section("Procedural audio (FreeAudio)") {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 110))], spacing: 10) {
                            audioButton("Snap") { FreeAudio.shared.playSnap() }
                            audioButton("Place") { FreeAudio.shared.playPlace() }
                            audioButton("Chime ×1") { FreeAudio.shared.playChime(intensity: 1, streak: 1) }
                            audioButton("Chime ×3") { FreeAudio.shared.playChime(intensity: 3, streak: 4) }
                            audioButton("Coin") { FreeAudio.shared.playCoinEarned() }
                            audioButton("Level clear") { FreeAudio.shared.playLevelClear(level: 2) }
                            audioButton("Timer alert") { FreeAudio.shared.playTimerAlert() }
                            audioButton("Sparkle") { FreeAudio.shared.playSparkle() }
                            audioButton("Ball clack") { FreeAudio.shared.playBallClack(speed: 14) }
                            audioButton("Wall thud") { FreeAudio.shared.playWallThud(speed: 12) }
                            audioButton("Bounce ping") { FreeAudio.shared.playBouncePing(bright: true, rallyCount: 3) }
                            audioButton("Pop") { FreeAudio.shared.playPop(step: Int.random(in: 0..<8), total: 8) }
                            audioButton("Scale note") { FreeAudio.shared.playScaleNote(noteIndex: Int.random(in: 0..<FreeAudio.pentatonicScaleCount)) }
                            audioButton("Chord bloom") { FreeAudio.shared.playChordBloom(noteIndex: 5, level: 1.0) }
                            audioButton("Sustained note") {
                                let scale = FreeScale.majorPentatonic(rootMIDI: 60)
                                let midi = scale.midiNote(at: Int.random(in: 0..<8))
                                FreeAudio.shared.playNote(midi: midi, timbre: .feltRhodes, envelope: .sustainedKeys, hold: 0.12)
                            }
                            audioButton("Singing bowl") {
                                FreeAudio.shared.playNote(midi: 55, timbre: .singingBowl, envelope: .bell, hold: 0.25, volume: 0.50)
                            }
                            audioButton("Strum chord") {
                                let notes = FreeScale.majorPentatonic(rootMIDI: 60).chordMIDI(from: 0, degrees: [0, 2, 4, 5])
                                FreeAudio.shared.playChord(midiNotes: notes, timbre: .feltRhodes, envelope: .sustainedKeys)
                            }
                        }
                    }
                }
                .padding(FreeSpace.s5)
            }
            .background(.freeCanvas)

            if showStageCard {
                Color.black.opacity(0.35)
                    .ignoresSafeArea()
                    .onTapGesture { showStageCard = false }

                FreeStageCard(
                    style: .celebration,
                    gradientColors: FreeStageGradient.celebration(for: 1),
                    cornerRadius: FreeRadius.lg,
                    useDynamic: true,
                    accessibilityLabel: "Level 3 cleared preview. Tap to dismiss.",
                    onDismiss: { showStageCard = false }
                ) { motion in
                    VStack(spacing: 8) {
                        Text("LEVEL 3")
                            .font(.system(.callout, design: .rounded, weight: .heavy))
                            .tracking(2.0)
                            .foregroundStyle(.freeSun)
                        Text("CLEARED!")
                            .font(.system(size: 36, weight: .black, design: .rounded))
                            .foregroundStyle(.freeCloud50)
                        FreeHeroBonusChip(icon: "sparkles", text: "+500", background: .freeSun, foreground: .freeOnSun)
                    }
                    .scaleEffect(motion.badgePopped ? 1 : 0.6)
                } footer: { _ in
                    FreeStageFooterStrip {
                        HStack {
                            Text("Tap card to dismiss")
                                .font(.system(.headline, design: .rounded, weight: .bold))
                                .foregroundStyle(.freeCloud50)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .foregroundStyle(Color.freeCloud50.opacity(0.7))
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                    }
                }
                .frame(width: 320, height: 340)
            }

            if showGameOver {
                FreeGameOverView(
                    headline: "New high score!",
                    subheadline: "No moves left",
                    score: 14_820,
                    bestScore: 14_820,
                    bestBeforeGame: 12_450,
                    isNewBest: true,
                    stats: [
                        FreeRunStat(symbol: "square.grid.2x2.fill", tint: .freeMint, value: "42", label: "Lines"),
                        FreeRunStat(symbol: "flame.fill", tint: .freeCoral, value: "×5", label: "Best combo"),
                        FreeRunStat(symbol: "bolt.fill", tint: .freeOcean, value: "68", label: "Moves"),
                    ],
                    entranceDelay: 0.05,
                    interactionDelay: 0.45,
                    tapAnywherePrompt: "Tap anywhere to close",
                    tapAnywhereAction: { showGameOver = false }
                )
            }
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(FreeTypography.title)
                .foregroundStyle(.freeLabel)
            content()
        }
    }

    private func audioButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(.subheadline, design: .rounded, weight: .semibold))
                .frame(maxWidth: .infinity, minHeight: 38)
        }
        .buttonStyle(.bordered)
    }
}
