//  FreeAudio.swift
//  Lock-free procedural `.ambient` game audio synthesizer for the FreeKit series.
//
//  Powered by a single real-time `AVAudioSourceNode` 32-voice PCM mixer so audio
//  playback never stalls a 60/120 fps `CADisplayLink`, even under 100-ball cascades.
//  Requires zero bundled audio files, honours the Ring/Silent switch, mixes cleanly
//  with other audio, and pairs naturally with `FreeHaptics`.

import AVFAudio
import OSLog
import QuartzCore

/// Opaque handle to a custom procedural mono clip registered with `FreeAudio`.
///
/// Clips remain valid across audio route or sample-rate changes: `FreeAudio` invokes
/// the clip's generator again automatically whenever the hardware format changes.
public struct FreeAudioClip: Hashable, Sendable {
    let id: Int
}

/// Shared procedural game sound engine for FreeKit apps.
///
/// Provides three layers of sound design on one lock-free real-time mixer:
/// - **Puzzle & arcade voices:** organic wooden snaps and tile clacks, rotating warm
///   marimba/Rhodes harmonic progressions, celesta fanfares, coin chimes, and escalating
///   mechanical clockwork ticks.
/// - **Physics, tactile & musical voices:** velocity-scaled sphere clacks, dampened wall
///   thuds, obstacle taps, fingertip grab detents, rally-climbing bounce pings, bubbly
///   pops, two-octave pentatonic keyboard notes & chord blooms, and rate-governed
///   generative collision melodies — with zero-allocation per-source cooldowns and
///   crowd-density shedding.
/// - **Custom procedural clips:** register app-specific mono synthesis curves via
///   `registerClip(_:)` without spinning up a second `AVAudioEngine`.
///
/// Uses `AVAudioSession` category `.ambient` with `.mixWithOthers` so Silent Mode mutes
/// effects and podcasts/music keep playing uninterrupted.
@MainActor
public final class FreeAudio {
    public static let shared = FreeAudio()

    // MARK: - Public tuning constants

    /// Ball-to-ball collisions slower than this (in points per frame) are silent so
    /// resting clusters never buzz.
    nonisolated public static let minClackSpeed: CGFloat = 2.0
    /// Wall/obstacle impacts slower than this are silent.
    nonisolated public static let minWallSpeed: CGFloat = 1.2
    /// Impact speed at which both volume and sharpness reach full intensity.
    nonisolated public static let maxImpactSpeed: CGFloat = 24.0

    /// Two full octaves of C major pentatonic (C3 → C5) stored as semitone offsets
    /// relative to C4 (261.63 Hz). Used by `playScaleNote` and `playChordBloom`.
    nonisolated public static let pentatonicScaleSemitones: [Double] = [
        -12, -10, -8, -5, -3, 0, 2, 4, 7, 9, 12,
    ]
    nonisolated public static var pentatonicScaleCount: Int { pentatonicScaleSemitones.count }

    // MARK: - Configuration & state

    /// Master enable switch (typically bound to `FreeSetting.soundEffects()`).
    /// Setting this to `false` immediately silences active voices and pauses the engine.
    public var isEnabled = true {
        didSet {
            guard isEnabled != oldValue else { return }
            if !isEnabled {
                silenceAndPause()
            }
        }
    }

    /// Warm stereo cross-delay ambience send (`0...1`, defaults to `0` = off).
    /// High-passes below ~190 Hz so kicks and sub-bass remain tight while melodies,
    /// chords, and upper percussion bloom in stereo space.
    public var ambience: Float = 0 {
        didSet {
            let clamped = min(max(ambience, 0), 1)
            if clamped != ambience {
                ambience = clamped
                return
            }
            guard clamped != oldValue else { return }
            mixerState?.pushSynth(FreeAudioSynthCommand(kind: .setAmbience, volume: clamped))
        }
    }

    /// Diffuse stereo concert-hall reverb send for foreground `.sfx` voices (`0...1`, defaults to `0`).
    /// Uses a lock-free Schroeder/Freeverb hall diffuser with 16 ms pre-delay and 160 Hz bass high-pass.
    public var hallReverb: Float = 0 {
        didSet {
            let clamped = min(max(hallReverb, 0), 1)
            if clamped != hallReverb {
                hallReverb = clamped
                return
            }
            guard clamped != oldValue else { return }
            mixerState?.pushSynth(FreeAudioSynthCommand(kind: .setHallReverb, volume: clamped))
        }
    }

    /// Diffuse stereo concert-hall reverb send for background `.bed` voices (`0...1`, defaults to `0.65`).
    public var bedReverb: Float = 0.65 {
        didSet {
            let clamped = min(max(bedReverb, 0), 1)
            if clamped != bedReverb {
                bedReverb = clamped
                return
            }
            guard clamped != oldValue else { return }
            mixerState?.pushSynth(FreeAudioSynthCommand(kind: .setBedReverb, volume: clamped))
        }
    }

    /// Current target gain for the continuous background `.bed` bus (`0...1`, defaults to `1.0`).
    /// Use `setBedVolume(_:fadeSeconds:)` for smooth click-free fade-ins, fade-outs, and ducking.
    public private(set) var bedVolume: Float = 1.0

    /// Smoothly ramps the background `.bed` bus gain toward `volume` (`0...1`) over `fadeSeconds`.
    public func setBedVolume(_ volume: Float, fadeSeconds: Double = 0.6) {
        let clamped = min(max(volume, 0), 1)
        bedVolume = clamped
        mixerState?.pushSynth(FreeAudioSynthCommand(
            kind: .setBedVolume,
            volume: clamped,
            glideSeconds: max(0, fadeSeconds)
        ))
    }

    /// Transitions every currently active voice on the background `.bed` bus into its release tail
    /// without interrupting foreground `.sfx` cues.
    public func releaseBedVoices() {
        mixerState?.pushSynth(FreeAudioSynthCommand(kind: .releaseBedVoices))
    }

    private static let logger = Logger(subsystem: "com.contention.freekit", category: "Audio")

    private static let clackTiers = 8
    private static let wallTiers = 6
    private static let obstacleTiers = 5
    private static let pitchVariants: [Double] = [0.955, 0.985, 1.0, 1.022, 1.05]

    private static let fastCooldown: CFTimeInterval = 0.028
    private static let gentleCooldown: CFTimeInterval = 0.075
    private static let gentleSpeedCutoff: CGFloat = 5.0
    private static let densityWindow: CFTimeInterval = 0.11

    /// Rotating warm chord progressions (MIDI note offsets relative to C4 = 60).
    /// Moving through Cmaj9 -> Fmaj9 -> G6/9 -> Am9 keeps consecutive clears harmonious yet fresh.
    private static let chordProgressions: [[Double]] = [
        [0, 4, 7, 11, 14, 19],  // Cmaj9
        [5, 9, 12, 16, 19, 24], // Fmaj9
        [7, 11, 14, 16, 19, 23],// G6/9
        [9, 12, 16, 19, 23, 24],// Am9
    ]

    private static let singleLineMotifs: [[(index: Int, delay: Double, gain: Double, pan: Float)]] = [
        [(0, 0.000, 0.78, -0.20), (2, 0.042, 0.68, 0.15), (4, 0.090, 0.46, 0.35)],
        [(1, 0.000, 0.74, 0.20), (2, 0.038, 0.64, -0.10), (5, 0.082, 0.48, -0.35)],
        [(0, 0.000, 0.80, -0.25), (3, 0.048, 0.66, 0.25)],
        [(2, 0.000, 0.74, 0.15), (4, 0.040, 0.62, -0.15), (5, 0.085, 0.45, 0.30)],
    ]

    /// Semitone lift per combo streak step (climbing a musical scale up to +12 semitones).
    private static let streakSemitoneLift: [Double] = [0, 2, 4, 5, 7, 9, 11, 12]

    private let engine = AVAudioEngine()
    private var sourceNode: AVAudioSourceNode?
    private var mixerState: FreeAudioMixerState?
    private var sampleRate: Double = 48_000
    private var isConfigured = false
    private var isEngineRunning = false
    private var wantsPhysicsBank = false
    private var wantsDrumBank = false

    // Core arcade/puzzle clip indices (always built at startup).
    private var snapClips: [Int] = []
    private var snapBrightClip = -1
    private var placeClips: [Int] = []
    private var dealTickClip = -1
    private var clockTickClip = -1
    private var clockTockClip = -1
    private var clockUrgentClip = -1
    private var clearPopClips: [Int] = []
    private var levelBoomClip = -1
    private var confettiClips: [Int] = []

    // Lazy physics, tactile & musical clip bank (built only when requested or used).
    private var physicsBankLoaded = false
    private var clackStart = -1
    private var wallStart = -1
    private var obstacleStart = -1
    private var grabStart = -1
    private var bounceBrightClip = -1
    private var bounceWarmClip = -1
    private var bubblyPopClip = -1
    private var scaleNoteClip = -1
    private var chordBloomClip = -1
    private var melodyChimeClip = -1

    // Lazy procedural drum kit bank (19 velocity-tiered mono clips).
    private var drumBankLoaded = false
    private var drumKickStart = -1
    private var drumSnareStart = -1
    private var drumClosedHatStart = -1
    private var drumOpenHatStart = -1
    private var drumClapStart = -1
    private var drumTomStart = -1
    private var drumRimStart = -1
    private var drumShakerStart = -1

    // Lazily cached melodic voices (keyed by quantized MIDI/sustain/brightness).
    private var voiceCache: [String: Int] = [:]
    private var bellCache: [String: Int] = [:]

    // Registered custom procedural clips (retained so route changes can re-render them).
    private var customGenerators: [@Sendable (Double) -> [Float]] = []
    private var customClipIndices: [Int] = []

    // Counters, fast PRNG, zero-alloc cooldown ring & density window.
    private var chimeCounter = 0
    private var placeCounter = 0
    private var snapCounter = 0
    private var nextSynthVoiceID: UInt64 = 1
    private var rngState: UInt64 = 0xD6E8_FEB8_6659_FD93
    private var cooldownKeys = [UInt64](repeating: 0, count: 32)
    private var cooldownTimes = [CFTimeInterval](repeating: 0, count: 32)
    private var cooldownCursor = 0
    private var recentImpactTimes = [CFTimeInterval](repeating: 0, count: 16)
    private var recentImpactCursor = 0
    private var lastMelodyNoteTime: CFTimeInterval = 0
    private var melodyStepCounter = 0

    private init() {
        NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.isEngineRunning = false
                self?.engine.stop()
            }
        }

        NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange,
            object: engine,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.handleConfigurationChange()
            }
        }
    }

    // MARK: - Lifecycle & spatial helpers

    /// Configures the `.ambient` audio session, warms up the audio engine, and synthesizes core
    /// buffers. Pass `includePhysics: true` in physics-heavy games or `includeDrums: true` in
    /// rhythm/generative music apps to pre-warm those banks up front (otherwise they synthesize
    /// lazily on first use).
    public func prepare(includePhysics: Bool = false, includeDrums: Bool = false) {
        if includePhysics {
            wantsPhysicsBank = true
        }
        if includeDrums {
            wantsDrumBank = true
        }
        guard isEnabled else { return }
        configureIfNeeded()
        if includePhysics {
            ensurePhysicsBankLoaded()
        }
        if includeDrums {
            ensureDrumBankLoaded()
        }
        startEngineIfNeeded()
    }

    /// Clears per-source cooldowns and recent impact density tracking (call when switching modes).
    public func resetCooldowns() {
        for i in cooldownKeys.indices {
            cooldownKeys[i] = 0
            cooldownTimes[i] = 0
        }
        cooldownCursor = 0
        for i in recentImpactTimes.indices {
            recentImpactTimes[i] = 0
        }
        recentImpactCursor = 0
        lastMelodyNoteTime = 0
    }

    /// Maps an `x` coordinate within `bounds` into a subtle stereo pan (`-maxPan ... +maxPan`).
    nonisolated public static func stereoPan(forX x: CGFloat, in bounds: CGRect, maxPan: Float = 0.65) -> Float {
        guard bounds.width > 1 else { return 0 }
        let normalised = ((x - bounds.minX) / bounds.width) * 2 - 1
        return Float(min(max(normalised, -1), 1)) * maxPan
    }

    // MARK: - Custom procedural clips

    /// Registers a custom mono procedural clip generator receiving the active hardware sample rate.
    ///
    /// Safe to call at any time (before or after `prepare()`). If the audio route later changes
    /// sample rate, `FreeAudio` re-invokes `generator` automatically.
    public func registerClip(_ generator: @escaping @Sendable (_ sampleRate: Double) -> [Float]) -> FreeAudioClip {
        let id = customGenerators.count
        customGenerators.append(generator)
        if let mixerState {
            let clipIndex = mixerState.appendClip(FreeAudioClipBuffer(mono: generator(sampleRate))) ?? -1
            customClipIndices.append(clipIndex)
        } else {
            customClipIndices.append(-1)
        }
        return FreeAudioClip(id: id)
    }

    /// Plays a custom clip previously registered with `registerClip(_:)`.
    public func playClip(
        _ clip: FreeAudioClip,
        volume: Float = 0.5,
        pan: Float = 0,
        rate: Float = 1.0,
        delaySeconds: Double = 0
    ) {
        guard isEnabled, clip.id >= 0, clip.id < customGenerators.count else { return }
        ensureReadyForPlayback()
        guard isEngineRunning, let mixerState, clip.id < customClipIndices.count else { return }
        let clipIndex = customClipIndices[clip.id]
        guard clipIndex >= 0 else { return }
        let delayFrames = max(0, Int((delaySeconds * sampleRate).rounded()))
        enqueueMono(
            clipIndex: clipIndex,
            volume: volume,
            pan: clampedPan(pan),
            rate: max(0.1, rate),
            delayFrames: delayFrames,
            state: mixerState
        )
    }

    // MARK: - Real-time generative synthesizer

    /// Starts a live sustaining synthesizer voice tuned to `midi` (`60` = C4).
    ///
    /// The voice follows `envelope.attack` and `envelope.decay` into `envelope.sustainLevel`
    /// and continues sounding until you call `noteOff(_:)` (at which point it fades smoothly
    /// over `envelope.release` seconds). Returns `nil` if audio is currently disabled.
    @discardableResult
    public func noteOn(
        midi: Double,
        timbre: FreeSynthTimbre = .feltRhodes,
        envelope: FreeEnvelope = .sustainedKeys,
        volume: Float = 0.45,
        pan: Float = 0,
        bus: FreeAudioBus = .sfx
    ) -> FreeAudioVoice? {
        noteOn(
            frequency: FreeScale.frequency(forMIDI: midi),
            timbre: timbre,
            envelope: envelope,
            volume: volume,
            pan: pan,
            bus: bus
        )
    }

    /// Starts a live sustaining synthesizer voice at an exact `frequency` in Hz.
    @discardableResult
    public func noteOn(
        frequency: Double,
        timbre: FreeSynthTimbre = .feltRhodes,
        envelope: FreeEnvelope = .sustainedKeys,
        volume: Float = 0.45,
        pan: Float = 0,
        bus: FreeAudioBus = .sfx
    ) -> FreeAudioVoice? {
        guard isEnabled, frequency > 10 else { return nil }
        ensureReadyForPlayback()
        guard isEngineRunning, let mixerState else { return nil }

        let id = allocateSynthVoiceID()
        mixerState.pushSynth(FreeAudioSynthCommand(
            kind: .noteOn,
            bus: bus,
            voiceID: id,
            frequency: frequency,
            volume: max(0, volume),
            pan: clampedPan(pan),
            delayFrames: 0,
            autoReleaseFrames: -1,
            timbre: timbre,
            envelope: envelope
        ))
        return FreeAudioVoice(id: id)
    }

    /// Transitions a live voice started by `noteOn(...)` into its `envelope.release` tail.
    public func noteOff(_ voice: FreeAudioVoice) {
        guard let mixerState, voice.id != 0 else { return }
        mixerState.pushSynth(FreeAudioSynthCommand(kind: .noteOff, voiceID: voice.id))
    }

    /// Smoothly glides a live voice's pitch toward `midi` over `glideSeconds`.
    public func setVoicePitch(_ voice: FreeAudioVoice, midi: Double, glideSeconds: Double = 0.04) {
        setVoicePitch(voice, frequency: FreeScale.frequency(forMIDI: midi), glideSeconds: glideSeconds)
    }

    /// Smoothly glides a live voice's pitch toward `frequency` (Hz) over `glideSeconds`.
    public func setVoicePitch(_ voice: FreeAudioVoice, frequency: Double, glideSeconds: Double = 0.04) {
        guard let mixerState, voice.id != 0, frequency > 10 else { return }
        mixerState.pushSynth(FreeAudioSynthCommand(
            kind: .setPitch,
            voiceID: voice.id,
            frequency: frequency,
            glideSeconds: max(0, glideSeconds)
        ))
    }

    /// Smoothly updates a live voice's stereo pan position (`-0.65 ... +0.65`).
    public func setVoicePan(_ voice: FreeAudioVoice, pan: Float) {
        guard let mixerState, voice.id != 0 else { return }
        mixerState.pushSynth(FreeAudioSynthCommand(kind: .setPan, voiceID: voice.id, pan: clampedPan(pan)))
    }

    /// Smoothly glides a live voice's amplitude toward `volume` over `glideSeconds`.
    public func setVoiceVolume(_ voice: FreeAudioVoice, volume: Float, glideSeconds: Double = 0.04) {
        guard let mixerState, voice.id != 0 else { return }
        mixerState.pushSynth(FreeAudioSynthCommand(
            kind: .setVolume,
            voiceID: voice.id,
            volume: max(0, volume),
            glideSeconds: max(0, glideSeconds)
        ))
    }

    /// Smoothly glides a live voice's low-pass filter openness (`0.05...1.0`) over `glideSeconds`.
    public func setVoiceBrightness(_ voice: FreeAudioVoice, brightness: Double, glideSeconds: Double = 0.05) {
        guard let mixerState, voice.id != 0 else { return }
        mixerState.pushSynth(FreeAudioSynthCommand(
            kind: .setBrightness,
            voiceID: voice.id,
            brightness: min(max(brightness, 0.05), 1.0),
            glideSeconds: max(0, glideSeconds)
        ))
    }

    /// Plays a procedural drum or percussion hit with velocity-responsive timbre and dynamics.
    ///
    /// - Parameters:
    ///   - voice: The drum kit piece (`.kick`, `.snare`, `.closedHat`, `.openHat`, `.clap`, `.tom`, `.rim`, `.shaker`).
    ///   - velocity: Hit intensity (`0...1`), scaling both loudness and brightness/punch.
    ///   - pan: Stereo placement (`-0.65 ... +0.65`).
    ///   - pitch: Playback rate multiplier (`0.5...2.0`), especially expressive on `.tom`, `.rim`, and `.snare`.
    ///   - delaySeconds: Optional sample-accurate scheduling offset.
    public func playDrum(
        _ voice: FreeDrumVoice,
        velocity: Float = 0.8,
        pan: Float = 0,
        pitch: Float = 1.0,
        delaySeconds: Double = 0
    ) {
        let clampedVel = min(max(velocity, 0), 1)
        guard isEnabled, clampedVel >= 0.03 else { return }
        ensureDrumsReady()
        guard isEngineRunning, let mixerState else { return }

        let (start, tiers, baseGain): (Int, Int, Float)
        switch voice {
        case .kick:
            (start, tiers, baseGain) = (drumKickStart, 3, 0.86)
        case .snare:
            (start, tiers, baseGain) = (drumSnareStart, 3, 0.68)
        case .closedHat:
            (start, tiers, baseGain) = (drumClosedHatStart, 3, 0.44)
        case .openHat:
            (start, tiers, baseGain) = (drumOpenHatStart, 2, 0.42)
        case .clap:
            (start, tiers, baseGain) = (drumClapStart, 2, 0.54)
        case .tom:
            (start, tiers, baseGain) = (drumTomStart, 2, 0.72)
        case .rim:
            (start, tiers, baseGain) = (drumRimStart, 2, 0.52)
        case .shaker:
            (start, tiers, baseGain) = (drumShakerStart, 2, 0.36)
        }
        guard start >= 0 else { return }

        let tier = tierIndex(sharpness: Double(clampedVel), count: tiers)
        let volume = baseGain * (0.14 + 0.86 * pow(clampedVel, 1.25))
        let clampedPitch = min(max(pitch, 0.5), 2.0)
        // Tiny organic pitch humanization (+/- 1.2%) so repeated wall bounces never sound robotic.
        let microJitter = Float(0.988 + 0.024 * nextRandomUnit())
        let delayFrames = max(0, Int((delaySeconds * sampleRate).rounded()))

        enqueueMono(
            clipIndex: start + tier,
            volume: volume,
            pan: clampedPan(pan),
            rate: clampedPitch * microJitter,
            delayFrames: delayFrames,
            state: mixerState
        )
    }

    /// Transitions every currently held synthesizer voice into its release tail (useful when
    /// switching modes or cancelling touches).
    public func releaseAllVoices() {
        mixerState?.pushSynth(FreeAudioSynthCommand(kind: .releaseAll))
    }

    /// Plays a one-shot generative note with full control over pitch, timbre, ADSR envelope,
    /// gate `hold` duration, stereo pan, optional sample-accurate `delaySeconds`, and output `bus`.
    public func playNote(
        midi: Double,
        timbre: FreeSynthTimbre = .feltRhodes,
        envelope: FreeEnvelope = .keys,
        hold: Double = 0.08,
        volume: Float = 0.45,
        pan: Float = 0,
        delaySeconds: Double = 0,
        bus: FreeAudioBus = .sfx
    ) {
        playNote(
            frequency: FreeScale.frequency(forMIDI: midi),
            timbre: timbre,
            envelope: envelope,
            hold: hold,
            volume: volume,
            pan: pan,
            delaySeconds: delaySeconds,
            bus: bus
        )
    }

    /// Plays a one-shot generative note at an exact `frequency` in Hz.
    public func playNote(
        frequency: Double,
        timbre: FreeSynthTimbre = .feltRhodes,
        envelope: FreeEnvelope = .keys,
        hold: Double = 0.08,
        volume: Float = 0.45,
        pan: Float = 0,
        delaySeconds: Double = 0,
        bus: FreeAudioBus = .sfx
    ) {
        guard isEnabled, frequency > 10 else { return }
        ensureReadyForPlayback()
        guard isEngineRunning, let mixerState else { return }

        let id = allocateSynthVoiceID()
        let delayFrames = max(0, Int((delaySeconds * sampleRate).rounded()))
        let holdFrames = max(1, Int((max(envelope.attack, hold) * sampleRate).rounded()))
        mixerState.pushSynth(FreeAudioSynthCommand(
            kind: .noteOn,
            bus: bus,
            voiceID: id,
            frequency: frequency,
            volume: max(0, volume),
            pan: clampedPan(pan),
            delayFrames: delayFrames,
            autoReleaseFrames: holdFrames,
            timbre: timbre,
            envelope: envelope
        ))
    }

    /// Plays a generative chord with optional gentle strumming (`strumSeconds`) and automatic
    /// stereo spread across the chord's notes, sharing a single app-supplied timbre and envelope.
    public func playChord(
        midiNotes: [Double],
        timbre: FreeSynthTimbre = .feltRhodes,
        envelope: FreeEnvelope = .sustainedKeys,
        hold: Double = 0.12,
        strumSeconds: Double = 0.025,
        volume: Float = 0.34,
        pan: Float = 0,
        spread: Float = 0.28,
        bus: FreeAudioBus = .sfx
    ) {
        guard isEnabled, !midiNotes.isEmpty else { return }
        ensureReadyForPlayback()
        guard isEngineRunning else { return }

        let count = midiNotes.count
        let perNoteGain = volume / sqrt(Float(count))
        for (index, midi) in midiNotes.enumerated() {
            let fraction: Float = count > 1 ? (Float(index) / Float(count - 1)) * 2 - 1 : 0
            let notePan = clampedPan(pan + fraction * spread)
            playNote(
                midi: midi,
                timbre: timbre,
                envelope: envelope,
                hold: hold,
                volume: perNoteGain,
                pan: notePan,
                delaySeconds: Double(index) * max(0, strumSeconds),
                bus: bus
            )
        }
    }

    private func allocateSynthVoiceID() -> UInt64 {
        let id = nextSynthVoiceID
        nextSynthVoiceID &+= 1
        if nextSynthVoiceID == 0 { nextSynthVoiceID = 1 }
        return id
    }

    // MARK: - Puzzle & arcade voices

    /// Crisp wooden hover/selection detent; pass `bright: true` for a shimmering anticipation pluck
    /// (for example when hovering a line-clearing drop or valid match).
    public func playSnap(bright: Bool = false) {
        guard isEnabled else { return }
        ensureReadyForPlayback()
        guard isEngineRunning, let mixerState else { return }
        if bright, snapBrightClip >= 0 {
            enqueueStereo(clipIndex: snapBrightClip, volume: 0.56, pan: 0, delaySeconds: 0, state: mixerState)
            return
        }
        guard !snapClips.isEmpty else { return }
        let clip = snapClips[snapCounter % snapClips.count]
        snapCounter += 1
        enqueueStereo(clipIndex: clip, volume: 0.34, pan: 0, delaySeconds: 0, state: mixerState)
    }

    /// Warm organic ceramic/wood tile placement clack.
    public func playPlace() {
        guard isEnabled else { return }
        ensureReadyForPlayback()
        guard isEngineRunning, let mixerState, !placeClips.isEmpty else { return }
        let clip = placeClips[placeCounter % placeClips.count]
        placeCounter += 1
        enqueueStereo(clipIndex: clip, volume: 0.76, pan: 0, delaySeconds: 0, state: mixerState)
    }

    /// Harmonic marimba/Rhodes reward chime that rotates through warm chord voicings and climbs
    /// pitch with `streak` and `intensity` (pass `isSpecial: true` for a two-octave cascade).
    public func playChime(intensity: Int = 1, streak: Int = 1, isSpecial: Bool = false, tint: Int = 0) {
        guard isEnabled else { return }
        ensureReadyForPlayback()
        guard isEngineRunning, let mixerState else { return }

        if !clearPopClips.isEmpty {
            let popIdx = min(max(intensity - 1, 0), clearPopClips.count - 1)
            enqueueStereo(
                clipIndex: clearPopClips[popIdx],
                volume: intensity >= 2 ? 0.68 : 0.52,
                pan: 0,
                delaySeconds: 0,
                state: mixerState
            )
        }

        let progressionIndex = (chimeCounter + (streak <= 1 ? abs(tint) : 0)) % Self.chordProgressions.count
        let voicing = Self.chordProgressions[progressionIndex]
        let motifIndex = chimeCounter % Self.singleLineMotifs.count
        chimeCounter += 1

        let streakIndex = min(max(streak - 1, 0), Self.streakSemitoneLift.count - 1)
        let lift = Self.streakSemitoneLift[streakIndex]
        let baseMidi = 67.0 + lift

        if isSpecial {
            scheduleRichNote(midi: baseMidi - 12, delay: 0.00, volume: 0.60, sustain: 0.95, brightness: 0.45, pan: 0)
            let notes = [0, 1, 2, 3, 4, 5]
            for (step, idx) in notes.enumerated() {
                let pan = Float(-0.45 + 0.90 * (Double(step) / Double(notes.count - 1)))
                scheduleRichNote(
                    midi: baseMidi + voicing[idx],
                    delay: Double(step) * 0.048,
                    volume: 0.74,
                    sustain: 0.78,
                    brightness: 0.78,
                    pan: pan
                )
            }
            scheduleRichNote(midi: baseMidi + voicing[0] + 12, delay: 0.30, volume: 0.70, sustain: 0.90, brightness: 0.88, pan: 0)
            return
        }

        let brightness = min(0.92, 0.52 + Double(streakIndex) * 0.06 + Double(min(intensity, 4) - 1) * 0.12)

        switch intensity {
        case ...1:
            scheduleRichNote(midi: baseMidi + voicing[0] - 12, delay: 0, volume: 0.42, sustain: 0.52, brightness: 0.28, pan: 0)
            let motif = Self.singleLineMotifs[motifIndex]
            for (i, step) in motif.enumerated() {
                let jitter = Double((chimeCounter &+ i) % 3) * 0.004
                scheduleRichNote(
                    midi: baseMidi + voicing[step.index],
                    delay: step.delay + jitter,
                    volume: step.gain,
                    sustain: 0.58,
                    brightness: brightness,
                    pan: step.pan
                )
            }

        case 2:
            scheduleRichNote(midi: baseMidi + voicing[0] - 12, delay: 0, volume: 0.54, sustain: 0.72, brightness: 0.34, pan: 0)
            let indices = [0, 1, 2, 4]
            let pans: [Float] = [-0.38, -0.12, 0.16, 0.40]
            for (step, idx) in indices.enumerated() {
                scheduleRichNote(
                    midi: baseMidi + voicing[idx],
                    delay: Double(step) * 0.044,
                    volume: 0.78 - Double(step) * 0.04,
                    sustain: 0.68,
                    brightness: brightness,
                    pan: pans[step]
                )
            }

        default:
            scheduleRichNote(midi: baseMidi + voicing[0] - 12, delay: 0, volume: 0.60, sustain: 0.85, brightness: 0.38, pan: -0.15)
            scheduleRichNote(midi: baseMidi + voicing[2] - 12, delay: 0.02, volume: 0.44, sustain: 0.78, brightness: 0.32, pan: 0.15)
            let indices = [0, 1, 2, 3, 4, 5]
            for (step, idx) in indices.enumerated() {
                let pan = Float(-0.48 + 0.96 * (Double(step) / Double(indices.count - 1)))
                scheduleRichNote(
                    midi: baseMidi + voicing[idx],
                    delay: Double(step) * 0.038,
                    volume: 0.78 - Double(step) * 0.03,
                    sustain: 0.76,
                    brightness: min(0.95, brightness + 0.10),
                    pan: pan
                )
            }
        }
    }

    /// Ascending three-note chime when passing a previous high score.
    public func playNewBest() {
        guard isEnabled else { return }
        ensureReadyForPlayback()
        guard isEngineRunning else { return }
        let notes: [(Double, Double, Float)] = [(79, 0.18, -0.25), (83, 0.25, 0.10), (86, 0.32, 0.30)]
        for (midi, delay, pan) in notes {
            scheduleRichNote(midi: midi, delay: delay, volume: 0.66, sustain: 0.72, brightness: 0.82, pan: pan)
        }
    }

    /// Celebratory level-clear fanfare: warm sub-bloom, Rhodes pad, celesta fanfare transposing
    /// smoothly across levels, and stereo-panned confetti pops.
    public func playLevelClear(level: Int = 1) {
        guard isEnabled else { return }
        ensureReadyForPlayback()
        guard isEngineRunning, let mixerState else { return }

        if levelBoomClip >= 0 {
            enqueueStereo(clipIndex: levelBoomClip, volume: 0.76, pan: 0, delaySeconds: 0, state: mixerState)
        }

        let keyOffsets: [Double] = [0, 2, 4, 5, 7]
        let lift = keyOffsets[(max(level - 1, 0)) % keyOffsets.count]
        let root = 60.0 + lift

        scheduleRichNote(midi: root, delay: 0.00, volume: 0.56, sustain: 1.15, brightness: 0.42, pan: -0.25)
        scheduleRichNote(midi: root + 7, delay: 0.02, volume: 0.44, sustain: 1.10, brightness: 0.48, pan: 0.25)

        let fanfare: [(offset: Double, delay: Double, vol: Double, sustain: Double, pan: Float)] = [
            (12, 0.015, 0.62, 0.42, -0.35),
            (16, 0.085, 0.66, 0.44, -0.12),
            (19, 0.155, 0.72, 0.52, 0.15),
            (23, 0.220, 0.68, 0.65, 0.35),
            (24, 0.295, 0.84, 1.05, 0.00),
            (28, 0.340, 0.66, 0.98, -0.30),
            (31, 0.385, 0.60, 1.05, 0.30),
        ]
        for step in fanfare {
            scheduleFanfareBell(
                midi: root + step.offset,
                delay: step.delay,
                volume: step.vol,
                sustain: step.sustain,
                pan: step.pan
            )
        }

        if !confettiClips.isEmpty {
            let pops: [(delay: Double, pan: Float, vol: Float)] = [
                (0.11, -0.55, 0.46),
                (0.24, 0.50, 0.44),
                (0.37, -0.35, 0.40),
                (0.50, 0.42, 0.36),
            ]
            for (idx, p) in pops.enumerated() {
                enqueueStereo(
                    clipIndex: confettiClips[idx % confettiClips.count],
                    volume: p.vol,
                    pan: p.pan,
                    delaySeconds: p.delay,
                    state: mixerState
                )
            }
        }
    }

    /// Sparkling arcade coin-earned ping (ascending B5 -> E6 -> G#6 celesta).
    public func playCoinEarned() {
        guard isEnabled else { return }
        ensureReadyForPlayback()
        guard isEngineRunning else { return }
        scheduleFanfareBell(midi: 83, delay: 0.04, volume: 0.68, sustain: 0.34, pan: -0.18)
        scheduleFanfareBell(midi: 88, delay: 0.12, volume: 0.78, sustain: 0.68, pan: 0.18)
        scheduleFanfareBell(midi: 92, delay: 0.19, volume: 0.56, sustain: 0.76, pan: 0.00)
    }

    /// Upbeat coin-insert & fresh-try chime when retrying a level or spending a token.
    public func playRetry(isFinalChance: Bool = false) {
        guard isEnabled else { return }
        ensureReadyForPlayback()
        guard isEngineRunning, let mixerState else { return }
        if let place = placeClips.first {
            enqueueStereo(clipIndex: place, volume: 0.72, pan: 0, delaySeconds: 0, state: mixerState)
        }
        let baseMidi = isFinalChance ? 67.0 : 69.0
        scheduleFanfareBell(midi: baseMidi + 12, delay: 0.00, volume: 0.58, sustain: 0.36, pan: -0.18)
        scheduleFanfareBell(midi: baseMidi + 17, delay: 0.075, volume: 0.64, sustain: 0.52, pan: 0.18)
        scheduleRichNote(midi: baseMidi, delay: 0.12, volume: 0.52, sustain: 0.55, brightness: 0.55, pan: 0.0)
    }

    /// Crystalline high twinkle for collecting special targets, stars, or defusing hazards.
    public func playSparkle() {
        guard isEnabled else { return }
        ensureReadyForPlayback()
        guard isEngineRunning else { return }
        scheduleRichNote(midi: 88, delay: 0.05, volume: 0.45, sustain: 0.45, brightness: 0.92, pan: 0.22)
        scheduleRichNote(midi: 91, delay: 0.11, volume: 0.42, sustain: 0.48, brightness: 0.94, pan: -0.22)
    }

    /// Crisp glassy crack or full crystal shatter.
    public func playCrack(shattered: Bool = false) {
        guard isEnabled else { return }
        ensureReadyForPlayback()
        guard isEngineRunning else { return }
        scheduleFanfareBell(midi: shattered ? 93 : 86, delay: 0.02, volume: 0.50, sustain: shattered ? 0.42 : 0.24, pan: -0.25)
        if shattered {
            scheduleFanfareBell(midi: 96, delay: 0.07, volume: 0.46, sustain: 0.48, pan: 0.25)
        }
    }

    /// Low rolling wave thud for hazard pushes, rising floors, or heavy shifts.
    public func playLowWave() {
        guard isEnabled else { return }
        ensureReadyForPlayback()
        guard isEngineRunning else { return }
        scheduleRichNote(midi: 48, delay: 0.02, volume: 0.58, sustain: 0.45, brightness: 0.22, pan: 0)
        scheduleRichNote(midi: 52, delay: 0.08, volume: 0.44, sustain: 0.38, brightness: 0.26, pan: 0)
    }

    /// Escalating mechanical clockwork tick-tock for countdown timers.
    public func playClockTick(remaining: Double, total: Double, isWholeSecond: Bool, isTick: Bool) {
        guard isEnabled else { return }
        ensureReadyForPlayback()
        guard isEngineRunning, let mixerState else { return }

        let elapsedRatio = total > 0 ? min(1.0, max(0.0, 1.0 - remaining / total)) : 0.5
        let pan: Float = isTick ? -0.14 : 0.14
        let tickOrTock = isTick ? clockTickClip : clockTockClip

        if remaining <= 5.0 {
            let urgency = min(1.0, max(0.0, (5.0 - remaining) / 5.0))
            let baseVol: Float = isWholeSecond ? (0.64 + Float(urgency) * 0.24) : (0.34 + Float(urgency) * 0.16)
            if isWholeSecond, clockUrgentClip >= 0 {
                enqueueStereo(clipIndex: clockUrgentClip, volume: baseVol, pan: pan * 1.4, delaySeconds: 0, state: mixerState)
            } else if tickOrTock >= 0 {
                enqueueStereo(clipIndex: tickOrTock, volume: baseVol, pan: pan * 1.2, delaySeconds: 0, state: mixerState)
            }
        } else if remaining <= 10.0 {
            let ramp = Float((10.0 - remaining) / 5.0)
            let vol: Float = 0.42 + ramp * 0.18
            if tickOrTock >= 0 {
                enqueueStereo(clipIndex: tickOrTock, volume: vol, pan: pan * 1.2, delaySeconds: 0, state: mixerState)
            }
            if isTick, clockUrgentClip >= 0 {
                enqueueStereo(clipIndex: clockUrgentClip, volume: 0.16 + ramp * 0.18, pan: pan * 1.2, delaySeconds: 0, state: mixerState)
            }
        } else if remaining <= 15.0 {
            let ramp = Float((15.0 - remaining) / 5.0)
            let vol: Float = 0.24 + ramp * 0.16
            if tickOrTock >= 0 {
                enqueueStereo(clipIndex: tickOrTock, volume: vol, pan: pan, delaySeconds: 0, state: mixerState)
            }
        } else {
            let vol: Float = 0.13 + Float(elapsedRatio) * 0.10
            if tickOrTock >= 0 {
                enqueueStereo(clipIndex: tickOrTock, volume: vol, pan: pan * 0.7, delaySeconds: 0, state: mixerState)
            }
        }
    }

    /// Attention-grabbing double stopwatch bell ping when a timed level or alert appears.
    public func playTimerAlert() {
        guard isEnabled else { return }
        ensureReadyForPlayback()
        guard isEngineRunning, let mixerState else { return }
        if dealTickClip >= 0 {
            enqueueStereo(clipIndex: dealTickClip, volume: 0.65, pan: 0, delaySeconds: 0, state: mixerState)
        }
        scheduleFanfareBell(midi: 79, delay: 0.00, volume: 0.62, sustain: 0.36, pan: -0.20)
        scheduleFanfareBell(midi: 84, delay: 0.11, volume: 0.68, sustain: 0.52, pan: 0.20)
    }

    /// Energetic "GO!" ping when a countdown clock starts.
    public func playTimerGo() {
        guard isEnabled else { return }
        ensureReadyForPlayback()
        guard isEngineRunning else { return }
        scheduleFanfareBell(midi: 76, delay: 0.00, volume: 0.55, sustain: 0.28, pan: -0.15)
        scheduleFanfareBell(midi: 83, delay: 0.055, volume: 0.65, sustain: 0.45, pan: 0.15)
    }

    /// Stereo-panned staggered ticks when dealing a fresh set of pieces or cards.
    public func playDeal(count: Int = 3, stagger: Double = 0.06) {
        guard isEnabled, count > 0 else { return }
        ensureReadyForPlayback()
        guard isEngineRunning, let mixerState, dealTickClip >= 0 else { return }
        for index in 0..<count {
            let fraction = count > 1 ? Double(index) / Double(count - 1) : 0.5
            let pan = Float(-0.28 + 0.56 * fraction)
            let delay = 0.06 + Double(index) * stagger
            enqueueStereo(clipIndex: dealTickClip, volume: 0.26, pan: pan, delaySeconds: delay, state: mixerState)
        }
    }

    /// End-of-run cadence: warm celebratory fanfare on a new best, or a gentle descending triad.
    public func playGameOver(isNewBest: Bool) {
        guard isEnabled else { return }
        ensureReadyForPlayback()
        guard isEngineRunning else { return }
        if isNewBest {
            let fanfare: [(Double, Double, Float)] = [
                (60, 0.16, -0.25), (64, 0.22, -0.10), (67, 0.28, 0.10), (72, 0.35, 0.25), (76, 0.43, 0),
            ]
            for (midi, delay, pan) in fanfare {
                scheduleRichNote(midi: midi, delay: delay, volume: 0.68, sustain: 0.85, brightness: 0.80, pan: pan)
            }
            return
        }
        scheduleRichNote(midi: 67, delay: 0.16, volume: 0.56, sustain: 0.55, brightness: 0.38, pan: -0.15)
        scheduleRichNote(midi: 64, delay: 0.34, volume: 0.52, sustain: 0.68, brightness: 0.32, pan: 0.15)
        scheduleRichNote(midi: 60, delay: 0.52, volume: 0.58, sustain: 0.85, brightness: 0.26, pan: 0)
    }

    // MARK: - Physics, tactile & musical voices

    /// Heavy billiard/sphere clack with velocity-scaled volume and sharpness, per-source
    /// cooldown, crowd-density shedding, and sub-frame timing scatter.
    public func playBallClack(speed: CGFloat, pan: Float = 0, sourceKey: UInt64 = 0, crowdGain: Float = 1.0) {
        guard isEnabled, speed >= Self.minClackSpeed else { return }
        let now = CACurrentMediaTime()
        if sourceKey != 0 {
            let cooldown = speed < Self.gentleSpeedCutoff ? Self.gentleCooldown : Self.fastCooldown
            guard allowPlay(for: sourceKey, now: now, cooldown: cooldown) else { return }
        }
        ensurePhysicsReady()
        guard isEngineRunning, let mixerState, clackStart >= 0 else { return }

        let norm = normalizedIntensity(for: speed, minSpeed: Self.minClackSpeed)
        let density = recentDensity(at: now)
        if density >= 5, norm < 0.45 {
            let keepChance = max(0.22, 0.80 - Double(density - 4) * 0.10)
            if nextRandomUnit() > keepChance { return }
        }
        recordImpact(at: now)

        let sharpness = min(max(pow(norm, 1.10) + (nextRandomUnit() - 0.5) * 0.10, 0), 1)
        let gainJitter = Float(0.86 + 0.26 * nextRandomUnit())
        let densityDuck: Float = density >= 4 ? max(0.62, 1.0 - Float(density - 3) * 0.05) : 1.0
        let volume = Float(0.005 + 0.95 * pow(norm, 1.55)) * crowdGain * gainJitter * densityDuck
        let tier = tierIndex(sharpness: sharpness, count: Self.clackTiers)
        let variant = nextRandomIndex(Self.pitchVariants.count)
        let clipIndex = clackStart + tier * Self.pitchVariants.count + variant
        let rate = Float(0.88 + 0.25 * nextRandomUnit())
        let delayFrames = subFrameDelay(density: density)
        enqueueMono(clipIndex: clipIndex, volume: volume, pan: clampedPan(pan), rate: rate, delayFrames: delayFrames, state: mixerState)
    }

    /// Dampened screen-edge thud or tighter obstacle/bumper tap with velocity-scaled sharpness.
    public func playWallThud(speed: CGFloat, pan: Float = 0, isObstacle: Bool = false, sourceKey: UInt64 = 0, crowdGain: Float = 1.0) {
        guard isEnabled, speed >= Self.minWallSpeed else { return }
        let now = CACurrentMediaTime()
        if sourceKey != 0 {
            let cooldown = speed < Self.gentleSpeedCutoff ? Self.gentleCooldown : Self.fastCooldown
            guard allowPlay(for: sourceKey, now: now, cooldown: cooldown) else { return }
        }
        ensurePhysicsReady()
        guard isEngineRunning, let mixerState, wallStart >= 0, obstacleStart >= 0 else { return }

        let norm = normalizedIntensity(for: speed, minSpeed: Self.minWallSpeed)
        let density = recentDensity(at: now)
        if density >= 4, norm < 0.40 {
            let keepChance = max(0.20, 0.78 - Double(density - 3) * 0.11)
            if nextRandomUnit() > keepChance { return }
        }
        recordImpact(at: now)

        let sharpness = min(max(pow(norm, 1.05) + (nextRandomUnit() - 0.5) * 0.10, 0), 1)
        let baseGain: Double = isObstacle ? 0.84 : 0.90
        let gainJitter = Float(0.85 + 0.28 * nextRandomUnit())
        let densityDuck: Float = density >= 4 ? max(0.60, 1.0 - Float(density - 3) * 0.05) : 1.0
        let volume = Float(0.008 + baseGain * pow(norm, 1.40)) * crowdGain * gainJitter * densityDuck
        let tierCount = isObstacle ? Self.obstacleTiers : Self.wallTiers
        let tier = tierIndex(sharpness: sharpness, count: tierCount)
        let variant = nextRandomIndex(Self.pitchVariants.count)
        let base = isObstacle ? obstacleStart : wallStart
        let clipIndex = base + tier * Self.pitchVariants.count + variant
        let rate = Float(0.87 + 0.26 * nextRandomUnit())
        let delayFrames = subFrameDelay(density: density)
        enqueueMono(clipIndex: clipIndex, volume: volume, pan: clampedPan(pan), rate: rate, delayFrames: delayFrames, state: mixerState)
    }

    /// Feather-soft fingertip pick-up detent when grabbing a piece or ball.
    public func playGrab(pan: Float = 0) {
        guard isEnabled else { return }
        ensurePhysicsReady()
        guard isEngineRunning, let mixerState, grabStart >= 0 else { return }
        let variant = nextRandomIndex(Self.pitchVariants.count)
        let rate = Float(0.95 + 0.10 * nextRandomUnit())
        enqueueMono(clipIndex: grabStart + variant, volume: 0.16, pan: clampedPan(pan), rate: rate, delayFrames: 0, state: mixerState)
    }

    /// Warm resonant paddle/bumper bounce tone that climbs subtly along a pentatonic lift
    /// as `rallyCount` grows. Pass `bright: true` for player hits and `false` for opponent/bumper hits.
    public func playBouncePing(bright: Bool = true, rallyCount: Int = 0, pan: Float = 0) {
        guard isEnabled else { return }
        ensurePhysicsReady()
        guard isEngineRunning, let mixerState else { return }
        let clipIndex = bright ? bounceBrightClip : bounceWarmClip
        guard clipIndex >= 0 else { return }

        let liftSteps: [Double] = [0, 0, 2, 4, 5, 7, 9, 10, 12]
        let semitones = liftSteps[min(max(rallyCount, 0), liftSteps.count - 1)]
        let baseSemis: Double = bright ? 5.0 : 0.0
        let rate = Float(pow(2.0, (baseSemis + semitones * 0.5) / 12.0))
        enqueueMono(clipIndex: clipIndex, volume: bright ? 0.52 : 0.44, pan: clampedPan(pan), rate: rate, delayFrames: 0, state: mixerState)
    }

    /// Celebratory bubbly pop ascending a pentatonic scale with `step` (great for bubbles,
    /// eruptions, or multi-piece bursts).
    public func playPop(step: Int = 0, total: Int = 1, pan: Float = 0) {
        guard isEnabled else { return }
        ensurePhysicsReady()
        guard isEngineRunning, let mixerState, bubblyPopClip >= 0 else { return }
        let pentatonic: [Double] = [0, 2, 4, 7, 9, 12, 14, 16]
        let safeStep = max(step, 0)
        let semis = pentatonic[safeStep % pentatonic.count]
        let rate = Float(pow(2.0, semis / 12.0) * (0.98 + 0.04 * nextRandomUnit()))
        let volume: Float = total > 12 ? 0.32 : 0.42
        enqueueMono(clipIndex: bubblyPopClip, volume: volume, pan: clampedPan(pan), rate: rate, delayFrames: 0, state: mixerState)
    }

    /// Warm felt-Rhodes keyboard note along `pentatonicScaleSemitones` (C3 at index 0 → C5 at top).
    public func playScaleNote(noteIndex: Int, pan: Float = 0, isGlissando: Bool = false) {
        guard isEnabled else { return }
        ensurePhysicsReady()
        guard isEngineRunning, let mixerState, scaleNoteClip >= 0 else { return }
        let idx = min(max(noteIndex, 0), Self.pentatonicScaleSemitones.count - 1)
        let semis = Self.pentatonicScaleSemitones[idx]
        let rate = Float(pow(2.0, semis / 12.0))
        let bassLift: Float = idx < 4 ? Float(1.0 + Double(4 - idx) * 0.05) : 1.0
        let volume: Float = (isGlissando ? 0.30 : 0.46) * bassLift
        enqueueMono(clipIndex: scaleNoteClip, volume: min(volume, 0.62), pan: clampedPan(pan), rate: rate, delayFrames: 0, state: mixerState)
    }

    /// Harmonized add9 chord bloom tuned to `noteIndex` along `pentatonicScaleSemitones`.
    public func playChordBloom(noteIndex: Int, level: CGFloat = 1.0, pan: Float = 0) {
        guard isEnabled, level >= 0.32 else { return }
        ensurePhysicsReady()
        guard isEngineRunning, let mixerState, chordBloomClip >= 0 else { return }
        let idx = min(max(noteIndex, 0), Self.pentatonicScaleSemitones.count - 1)
        let clamped = min(max(Double((level - 0.32) / 0.68), 0), 1)
        let semis = min(Self.pentatonicScaleSemitones[idx], 7.0)
        let rate = Float(pow(2.0, semis / 12.0))
        let volume = Float(0.20 + 0.40 * pow(clamped, 0.85))
        enqueueMono(clipIndex: chordBloomClip, volume: volume, pan: clampedPan(pan), rate: rate, delayFrames: 0, state: mixerState)
    }

    /// Generative pentatonic marimba/Rhodes collision voice, rate-governed so high-density
    /// cascades stay musical and crisp at 60 fps.
    public func playMelodyNote(
        speed: CGFloat,
        yFraction: CGFloat,
        isWall: Bool = false,
        pan: Float = 0,
        sourceKey: UInt64 = 0,
        crowdGain: Float = 1.0
    ) {
        let minSpeed = isWall ? Self.minWallSpeed : Self.minClackSpeed
        guard isEnabled, speed >= minSpeed else { return }
        let now = CACurrentMediaTime()
        guard now - lastMelodyNoteTime >= 0.048 else { return }
        if sourceKey != 0 {
            guard allowPlay(for: sourceKey ^ 0xA0B1_C2D3_E4F5_6789, now: now, cooldown: 0.090) else { return }
        }
        ensurePhysicsReady()
        guard isEngineRunning, let mixerState, melodyChimeClip >= 0 else { return }

        let density = recentDensity(at: now)
        let norm = normalizedIntensity(for: speed, minSpeed: minSpeed)
        if density >= 6, norm < 0.35, nextRandomUnit() > 0.45 { return }
        lastMelodyNoteTime = now
        recordImpact(at: now)

        let scale: [Double] = [-5, -3, 0, 2, 4, 7, 9, 12, 14, 16]
        let heightPos = min(max(Double(yFraction), 0), 1)
        let baseIndex = Int((heightPos * Double(scale.count - 1)).rounded())
        let jitter = (melodyStepCounter % 3) - 1
        melodyStepCounter &+= 1
        let idx = min(max(baseIndex + (nextRandomUnit() < 0.35 ? jitter : 0), 0), scale.count - 1)
        let semis = scale[idx] + (isWall ? -5.0 : 0.0)

        let rate = Float(pow(2.0, semis / 12.0))
        let densityDuck: Float = density >= 4 ? max(0.55, 1.0 - Float(density - 3) * 0.06) : 1.0
        let volume = Float(0.03 + (isWall ? 0.28 : 0.36) * pow(norm, 1.25)) * crowdGain * densityDuck
        enqueueMono(clipIndex: melodyChimeClip, volume: volume, pan: clampedPan(pan), rate: rate, delayFrames: 0, state: mixerState)
    }

    // MARK: - Scheduling & panning

    private func enqueueMono(
        clipIndex: Int,
        volume: Float,
        pan: Float,
        rate: Float,
        delayFrames: Int,
        state: FreeAudioMixerState
    ) {
        guard clipIndex >= 0 else { return }
        let angle = (pan + 1.0) * (Float.pi * 0.25)
        let gainL = cos(angle) * volume
        let gainR = sin(angle) * volume
        state.push(FreeAudioVoiceCommand(
            clipIndex: clipIndex,
            gainL: gainL,
            gainR: gainR,
            rate: rate,
            delayFrames: delayFrames
        ))
    }

    private func enqueueStereo(
        clipIndex: Int,
        volume: Float,
        pan: Float,
        delaySeconds: Double,
        state: FreeAudioMixerState
    ) {
        guard clipIndex >= 0 else { return }
        let clamped = min(max(pan, -1), 1)
        let gainL = volume * min(1, 1 - clamped)
        let gainR = volume * min(1, 1 + clamped)
        let delayFrames = delaySeconds > 0 ? Int((delaySeconds * sampleRate).rounded()) : 0
        state.push(FreeAudioVoiceCommand(
            clipIndex: clipIndex,
            gainL: gainL,
            gainR: gainR,
            rate: 1.0,
            delayFrames: delayFrames
        ))
    }

    private func scheduleRichNote(
        midi: Double,
        delay: Double,
        volume: Double,
        sustain: Double,
        brightness: Double,
        pan: Float
    ) {
        guard let mixerState else { return }
        let freq = 440.0 * pow(2.0, (midi - 69.0) / 12.0)
        let cacheKey = "\(Int((midi * 10).rounded()))_\(Int((sustain * 100).rounded()))_\(Int((brightness * 10).rounded()))"
        let clipIndex: Int
        if let cached = voiceCache[cacheKey] {
            clipIndex = cached
        } else {
            let buffer = FreeAudioSynthesis.makeRichVoice(
                sampleRate: sampleRate,
                frequency: freq,
                duration: sustain,
                brightness: brightness
            )
            guard let appended = mixerState.appendClip(buffer) else { return }
            voiceCache[cacheKey] = appended
            clipIndex = appended
        }
        enqueueStereo(clipIndex: clipIndex, volume: Float(volume), pan: pan, delaySeconds: delay, state: mixerState)
    }

    private func scheduleFanfareBell(
        midi: Double,
        delay: Double,
        volume: Double,
        sustain: Double,
        pan: Float
    ) {
        guard let mixerState else { return }
        let freq = 440.0 * pow(2.0, (midi - 69.0) / 12.0)
        let cacheKey = "bell_\(Int((midi * 10).rounded()))_\(Int((sustain * 100).rounded()))"
        let clipIndex: Int
        if let cached = bellCache[cacheKey] {
            clipIndex = cached
        } else {
            let buffer = FreeAudioSynthesis.makeFanfareBell(
                sampleRate: sampleRate,
                frequency: freq,
                duration: sustain
            )
            guard let appended = mixerState.appendClip(buffer) else { return }
            bellCache[cacheKey] = appended
            clipIndex = appended
        }
        enqueueStereo(clipIndex: clipIndex, volume: Float(volume), pan: pan, delaySeconds: delay, state: mixerState)
    }

    // MARK: - Engine setup

    private func ensureReadyForPlayback() {
        if !isEngineRunning {
            prepare(includePhysics: wantsPhysicsBank, includeDrums: wantsDrumBank)
        }
    }

    private func ensurePhysicsReady() {
        wantsPhysicsBank = true
        if !isEngineRunning {
            prepare(includePhysics: true, includeDrums: wantsDrumBank)
        } else if !physicsBankLoaded {
            ensurePhysicsBankLoaded()
        }
    }

    private func ensureDrumsReady() {
        wantsDrumBank = true
        if !isEngineRunning {
            prepare(includePhysics: wantsPhysicsBank, includeDrums: true)
        } else if !drumBankLoaded {
            ensureDrumBankLoaded()
        }
    }

    private func configureIfNeeded() {
        guard !isConfigured else { return }
        isConfigured = true
        activateAudioSession()
        rebuildGraphAndBuffers()
    }

    private func activateAudioSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
        } catch {
            Self.logger.error("Failed to configure AVAudioSession: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func rebuildGraphAndBuffers() {
        isEngineRunning = false
        engine.stop()
        if let existing = sourceNode {
            engine.detach(existing)
            sourceNode = nil
        }

        let sessionRate = AVAudioSession.sharedInstance().sampleRate
        let resolvedRate = sessionRate > 0 ? sessionRate : 48_000
        sampleRate = resolvedRate

        voiceCache.removeAll()
        bellCache.removeAll()
        physicsBankLoaded = false
        clackStart = -1
        wallStart = -1
        obstacleStart = -1
        grabStart = -1
        bounceBrightClip = -1
        bounceWarmClip = -1
        bubblyPopClip = -1
        scaleNoteClip = -1
        chordBloomClip = -1
        melodyChimeClip = -1
        drumBankLoaded = false
        drumKickStart = -1
        drumSnareStart = -1
        drumClosedHatStart = -1
        drumOpenHatStart = -1
        drumClapStart = -1
        drumTomStart = -1
        drumRimStart = -1
        drumShakerStart = -1

        var initialClips: [FreeAudioClipBuffer] = []
        initialClips.reserveCapacity((wantsPhysicsBank ? 140 : 28) + (wantsDrumBank ? 20 : 0))

        snapClips = [0.97, 1.0, 1.04].map { mult in
            let idx = initialClips.count
            initialClips.append(FreeAudioSynthesis.makeTick(
                sampleRate: resolvedRate,
                frequency: 760 * mult,
                endFrequency: 560 * mult,
                duration: 0.022
            ))
            return idx
        }

        snapBrightClip = initialClips.count
        initialClips.append(FreeAudioSynthesis.makeHoverClearPreview(sampleRate: resolvedRate))

        placeClips = [0.96, 1.0, 1.045].map { mult in
            let idx = initialClips.count
            initialClips.append(FreeAudioSynthesis.makeWoodTileClack(sampleRate: resolvedRate, pitchScale: mult))
            return idx
        }

        dealTickClip = initialClips.count
        initialClips.append(FreeAudioSynthesis.makeTick(
            sampleRate: resolvedRate,
            frequency: 600,
            endFrequency: 440,
            duration: 0.020
        ))

        clockTickClip = initialClips.count
        initialClips.append(FreeAudioSynthesis.makeClockEscapement(
            sampleRate: resolvedRate,
            primaryFreq: 1320,
            bodyFreq: 540,
            metallic: 0.22
        ))

        clockTockClip = initialClips.count
        initialClips.append(FreeAudioSynthesis.makeClockEscapement(
            sampleRate: resolvedRate,
            primaryFreq: 1020,
            bodyFreq: 420,
            metallic: 0.16
        ))

        clockUrgentClip = initialClips.count
        initialClips.append(FreeAudioSynthesis.makeClockEscapement(
            sampleRate: resolvedRate,
            primaryFreq: 1760,
            bodyFreq: 760,
            metallic: 0.52
        ))

        clearPopClips = [1.0, 1.35, 1.7].map { intensity in
            let idx = initialClips.count
            initialClips.append(FreeAudioSynthesis.makeClearPop(sampleRate: resolvedRate, intensity: intensity))
            return idx
        }

        levelBoomClip = initialClips.count
        initialClips.append(FreeAudioSynthesis.makeLevelBoom(sampleRate: resolvedRate))

        confettiClips = [0.92, 1.08, 1.24, 1.40].map { pitch in
            let idx = initialClips.count
            initialClips.append(FreeAudioSynthesis.makeConfettiPop(sampleRate: resolvedRate, pitchScale: pitch))
            return idx
        }

        if wantsPhysicsBank {
            let physicsClips = buildPhysicsBankBuffers(sampleRate: resolvedRate)
            assignPhysicsBankOffsets(startingAt: initialClips.count)
            initialClips.append(contentsOf: physicsClips)
            physicsBankLoaded = true
        }

        if wantsDrumBank {
            let drumClips = buildDrumBankBuffers(sampleRate: resolvedRate)
            assignDrumBankOffsets(startingAt: initialClips.count)
            initialClips.append(contentsOf: drumClips)
            drumBankLoaded = true
        }

        customClipIndices = customGenerators.map { generator in
            let idx = initialClips.count
            initialClips.append(FreeAudioClipBuffer(mono: generator(resolvedRate)))
            return idx
        }

        let format = AVAudioFormat(standardFormatWithSampleRate: resolvedRate, channels: 2)!
        let state = FreeAudioMixerState(initialClips: initialClips, sampleRate: resolvedRate)
        if ambience > 0.001 {
            state.pushSynth(FreeAudioSynthCommand(kind: .setAmbience, volume: ambience))
        }
        if hallReverb > 0.001 {
            state.pushSynth(FreeAudioSynthCommand(kind: .setHallReverb, volume: hallReverb))
        }
        state.pushSynth(FreeAudioSynthCommand(kind: .setBedReverb, volume: bedReverb))
        state.pushSynth(FreeAudioSynthCommand(kind: .setBedVolume, volume: bedVolume, glideSeconds: 0))
        mixerState = state

        let node = AVAudioSourceNode(format: format) { _, _, frameCount, audioBufferList -> OSStatus in
            state.render(frameCount: Int(frameCount), into: audioBufferList)
            return noErr
        }

        engine.attach(node)
        let mixer = engine.mainMixerNode
        mixer.outputVolume = 0.90
        engine.connect(node, to: mixer, format: format)
        sourceNode = node
    }

    private func ensurePhysicsBankLoaded() {
        guard !physicsBankLoaded, let mixerState else { return }
        let buffers = buildPhysicsBankBuffers(sampleRate: sampleRate)
        guard let start = mixerState.appendClips(buffers) else { return }
        assignPhysicsBankOffsets(startingAt: start)
        physicsBankLoaded = true
    }

    private func ensureDrumBankLoaded() {
        guard !drumBankLoaded, let mixerState else { return }
        let buffers = buildDrumBankBuffers(sampleRate: sampleRate)
        guard let start = mixerState.appendClips(buffers) else { return }
        assignDrumBankOffsets(startingAt: start)
        drumBankLoaded = true
    }

    private func buildDrumBankBuffers(sampleRate: Double) -> [FreeAudioClipBuffer] {
        var clips: [FreeAudioClipBuffer] = []
        clips.reserveCapacity(19)

        for s in [0.18, 0.55, 0.95] {
            clips.append(FreeAudioSynthesis.makeDrumKick(sampleRate: sampleRate, sharpness: s))
        }
        for s in [0.18, 0.55, 0.95] {
            clips.append(FreeAudioSynthesis.makeDrumSnare(sampleRate: sampleRate, sharpness: s))
        }
        for s in [0.20, 0.55, 0.95] {
            clips.append(FreeAudioSynthesis.makeDrumHiHat(sampleRate: sampleRate, sharpness: s, open: false))
        }
        for s in [0.35, 0.85] {
            clips.append(FreeAudioSynthesis.makeDrumHiHat(sampleRate: sampleRate, sharpness: s, open: true))
        }
        for s in [0.30, 0.85] {
            clips.append(FreeAudioSynthesis.makeDrumClap(sampleRate: sampleRate, sharpness: s))
        }
        for s in [0.25, 0.85] {
            clips.append(FreeAudioSynthesis.makeDrumTom(sampleRate: sampleRate, sharpness: s))
        }
        for s in [0.25, 0.85] {
            clips.append(FreeAudioSynthesis.makeDrumRim(sampleRate: sampleRate, sharpness: s))
        }
        for s in [0.25, 0.85] {
            clips.append(FreeAudioSynthesis.makeDrumShaker(sampleRate: sampleRate, sharpness: s))
        }
        return clips
    }

    private func assignDrumBankOffsets(startingAt start: Int) {
        var cursor = start
        drumKickStart = cursor; cursor += 3
        drumSnareStart = cursor; cursor += 3
        drumClosedHatStart = cursor; cursor += 3
        drumOpenHatStart = cursor; cursor += 2
        drumClapStart = cursor; cursor += 2
        drumTomStart = cursor; cursor += 2
        drumRimStart = cursor; cursor += 2
        drumShakerStart = cursor
    }

    private func buildPhysicsBankBuffers(sampleRate: Double) -> [FreeAudioClipBuffer] {
        var clips: [FreeAudioClipBuffer] = []
        let variantCount = Self.pitchVariants.count
        clips.reserveCapacity((Self.clackTiers + Self.wallTiers + Self.obstacleTiers + 1) * variantCount + 6)

        for tier in 0..<Self.clackTiers {
            let sharpness = Double(tier) / Double(max(Self.clackTiers - 1, 1))
            for pitch in Self.pitchVariants {
                clips.append(FreeAudioSynthesis.makePoolBallClack(sampleRate: sampleRate, sharpness: sharpness, pitchScale: pitch))
            }
        }

        for tier in 0..<Self.wallTiers {
            let sharpness = Double(tier) / Double(max(Self.wallTiers - 1, 1))
            for pitch in Self.pitchVariants {
                clips.append(FreeAudioSynthesis.makeWallThud(sampleRate: sampleRate, sharpness: sharpness, pitchScale: pitch))
            }
        }

        for tier in 0..<Self.obstacleTiers {
            let sharpness = Double(tier) / Double(max(Self.obstacleTiers - 1, 1))
            for pitch in Self.pitchVariants {
                clips.append(FreeAudioSynthesis.makeObstacleTap(sampleRate: sampleRate, sharpness: sharpness, pitchScale: pitch))
            }
        }

        for pitch in Self.pitchVariants {
            clips.append(FreeAudioSynthesis.makeGrabTick(sampleRate: sampleRate, pitchScale: pitch))
        }

        clips.append(FreeAudioSynthesis.makeBouncePing(sampleRate: sampleRate, baseFreq: 440.0, bright: true))
        clips.append(FreeAudioSynthesis.makeBouncePing(sampleRate: sampleRate, baseFreq: 330.0, bright: false))
        clips.append(FreeAudioSynthesis.makeBubblyPop(sampleRate: sampleRate))
        clips.append(FreeAudioSynthesis.makeScaleNote(sampleRate: sampleRate))
        clips.append(FreeAudioSynthesis.makeChordBloom(sampleRate: sampleRate))
        clips.append(FreeAudioSynthesis.makeMelodyChime(sampleRate: sampleRate))
        return clips
    }

    private func assignPhysicsBankOffsets(startingAt start: Int) {
        let variants = Self.pitchVariants.count
        var cursor = start
        clackStart = cursor
        cursor += Self.clackTiers * variants
        wallStart = cursor
        cursor += Self.wallTiers * variants
        obstacleStart = cursor
        cursor += Self.obstacleTiers * variants
        grabStart = cursor
        cursor += variants
        bounceBrightClip = cursor
        bounceWarmClip = cursor + 1
        bubblyPopClip = cursor + 2
        scaleNoteClip = cursor + 3
        chordBloomClip = cursor + 4
        melodyChimeClip = cursor + 5
    }

    private func handleConfigurationChange() {
        isEngineRunning = false
        engine.stop()
        guard isConfigured else { return }
        rebuildGraphAndBuffers()
        if isEnabled {
            startEngineIfNeeded()
        }
    }

    private func startEngineIfNeeded() {
        guard !isEngineRunning else { return }
        activateAudioSession()
        engine.prepare()
        do {
            try engine.start()
            isEngineRunning = true
        } catch {
            isEngineRunning = false
            Self.logger.error("Failed to start AVAudioEngine: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func silenceAndPause() {
        mixerState?.clearAll()
        if isEngineRunning {
            engine.pause()
            isEngineRunning = false
        }
    }

    // MARK: - Cooldowns, density & PRNG

    private func allowPlay(for key: UInt64, now: CFTimeInterval, cooldown: CFTimeInterval) -> Bool {
        for i in cooldownKeys.indices where cooldownKeys[i] == key {
            if now - cooldownTimes[i] < cooldown {
                return false
            }
            cooldownTimes[i] = now
            return true
        }
        cooldownKeys[cooldownCursor] = key
        cooldownTimes[cooldownCursor] = now
        cooldownCursor = (cooldownCursor + 1) % cooldownKeys.count
        return true
    }

    private func recentDensity(at now: CFTimeInterval) -> Int {
        var count = 0
        for t in recentImpactTimes where now - t < Self.densityWindow {
            count += 1
        }
        return count
    }

    private func recordImpact(at now: CFTimeInterval) {
        recentImpactTimes[recentImpactCursor] = now
        recentImpactCursor = (recentImpactCursor + 1) % recentImpactTimes.count
    }

    /// Single isolated impacts fire with 0 ms latency; rapid multi-ball cascades get
    /// randomized sub-frame sample offsets (0–15 ms) to break 60 Hz frame-lock buzzing.
    private func subFrameDelay(density: Int) -> Int {
        guard density >= 1 else { return 0 }
        let maxSeconds = density >= 4 ? 0.015 : 0.008
        return Int(nextRandomUnit() * maxSeconds * sampleRate)
    }

    private func nextRandomUnit() -> Double {
        rngState ^= rngState << 13
        rngState ^= rngState >> 7
        rngState ^= rngState << 17
        return Double(rngState & 0x001F_FFFF_FFFF_FFFF) / Double(0x0020_0000_0000_0000)
    }

    private func nextRandomIndex(_ count: Int) -> Int {
        guard count > 1 else { return 0 }
        return Int(nextRandomUnit() * Double(count)) % count
    }

    private func normalizedIntensity(for speed: CGFloat, minSpeed: CGFloat) -> Double {
        let span = Self.maxImpactSpeed - minSpeed
        guard span > 0 else { return 1 }
        return min(max(Double((speed - minSpeed) / span), 0), 1)
    }

    private func tierIndex(sharpness: Double, count: Int) -> Int {
        guard count > 1 else { return 0 }
        return min(max(Int((sharpness * Double(count - 1)).rounded()), 0), count - 1)
    }

    private func clampedPan(_ pan: Float) -> Float {
        min(max(pan, -0.65), 0.65)
    }
}
