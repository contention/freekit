//  FreeAudio.swift
//  Procedural `.ambient` game audio synthesizer for the FreeKit series.
//  Requires zero bundled audio files, respects the Ring/Silent switch, mixes cleanly
//  with other audio, and pairs naturally with `FreeHaptics`.

import AVFAudio
import OSLog

/// Shared procedural game sound engine for FreeKit apps: organic wooden clicks and tile
/// clacks, rotating warm marimba/Rhodes harmonic progressions, crystalline celesta fanfares,
/// coin chimes, and escalating mechanical clockwork ticks.
///
/// Uses `AVAudioSession` category `.ambient` with `.mixWithOthers` so Silent Mode mutes
/// effects and podcasts/music keep playing uninterrupted.
@MainActor
public final class FreeAudio {
    public static let shared = FreeAudio()

    private static let logger = Logger(subsystem: "com.contention.freekit", category: "Audio")
    private static let voiceCount = 14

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
    private var format: AVAudioFormat
    private var sampleRate: Double = 48_000
    private var players: [AVAudioPlayerNode] = []
    private var nextVoice = 0
    private var isConfigured = false

    private var chimeCounter = 0
    private var placeCounter = 0
    private var snapCounter = 0

    private var snapBuffers: [AVAudioPCMBuffer] = []
    private var snapBrightBuffer: AVAudioPCMBuffer?
    private var placeBuffers: [AVAudioPCMBuffer] = []
    private var dealTickBuffer: AVAudioPCMBuffer?
    private var clockTickBuffer: AVAudioPCMBuffer?
    private var clockTockBuffer: AVAudioPCMBuffer?
    private var clockUrgentBuffer: AVAudioPCMBuffer?
    private var clearPopBuffers: [AVAudioPCMBuffer] = []
    private var levelBoomBuffer: AVAudioPCMBuffer?
    private var confettiCrackles: [AVAudioPCMBuffer] = []
    private var voiceCache: [String: AVAudioPCMBuffer] = [:]
    private var bellCache: [String: AVAudioPCMBuffer] = [:]

    private init() {
        format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)!

        NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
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

    /// Configures the `.ambient` audio session, warms up the audio engine, and synthesizes core buffers.
    /// Call when a drag or play interaction starts so the first sound plays with zero latency.
    public func prepare() {
        configureIfNeeded()
        startEngineIfNeeded()
    }

    /// Crisp wooden hover/selection detent; pass `bright: true` for a shimmering anticipation pluck
    /// (for example when hovering a line-clearing drop or valid match).
    public func playSnap(bright: Bool = false) {
        prepare()
        if bright, let snapBrightBuffer {
            play(snapBrightBuffer, volume: 0.56, pan: 0)
            return
        }
        guard !snapBuffers.isEmpty else { return }
        let buffer = snapBuffers[snapCounter % snapBuffers.count]
        snapCounter += 1
        play(buffer, volume: 0.34, pan: 0)
    }

    /// Warm organic ceramic/wood tile placement clack.
    public func playPlace() {
        prepare()
        guard !placeBuffers.isEmpty else { return }
        let buffer = placeBuffers[placeCounter % placeBuffers.count]
        placeCounter += 1
        play(buffer, volume: 0.76, pan: 0)
    }

    /// Harmonic marimba/Rhodes reward chime that rotates through warm chord voicings and climbs
    /// pitch with `streak` and `intensity` (e.g. number of lines/matches cleared; pass `isSpecial: true`
    /// for a two-octave perfect-clear cascade).
    public func playChime(intensity: Int = 1, streak: Int = 1, isSpecial: Bool = false, tint: Int = 0) {
        prepare()

        if !clearPopBuffers.isEmpty {
            let popIdx = min(max(intensity - 1, 0), clearPopBuffers.count - 1)
            play(clearPopBuffers[popIdx], volume: intensity >= 2 ? 0.68 : 0.52, pan: 0)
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
        prepare()
        let notes: [(Double, Double, Float)] = [(79, 0.18, -0.25), (83, 0.25, 0.10), (86, 0.32, 0.30)]
        for (midi, delay, pan) in notes {
            scheduleRichNote(midi: midi, delay: delay, volume: 0.66, sustain: 0.72, brightness: 0.82, pan: pan)
        }
    }

    /// Celebratory level-clear fanfare: warm sub-bloom, Rhodes pad, celesta fanfare transposing
    /// smoothly across levels, and stereo-panned confetti pops.
    public func playLevelClear(level: Int = 1) {
        prepare()

        if let levelBoomBuffer {
            play(levelBoomBuffer, volume: 0.76, pan: 0)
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

        if !confettiCrackles.isEmpty {
            let pops: [(delay: Double, pan: Float, vol: Float)] = [
                (0.11, -0.55, 0.46),
                (0.24, 0.50, 0.44),
                (0.37, -0.35, 0.40),
                (0.50, 0.42, 0.36),
            ]
            for (idx, p) in pops.enumerated() {
                let buf = confettiCrackles[idx % confettiCrackles.count]
                Task { @MainActor [weak self] in
                    try? await Task.sleep(for: .seconds(p.delay))
                    self?.play(buf, volume: p.vol, pan: p.pan)
                }
            }
        }
    }

    /// Sparkling arcade coin-earned ping (ascending B5 -> E6 -> G#6 celesta).
    public func playCoinEarned() {
        prepare()
        scheduleFanfareBell(midi: 83, delay: 0.04, volume: 0.68, sustain: 0.34, pan: -0.18)
        scheduleFanfareBell(midi: 88, delay: 0.12, volume: 0.78, sustain: 0.68, pan: 0.18)
        scheduleFanfareBell(midi: 92, delay: 0.19, volume: 0.56, sustain: 0.76, pan: 0.00)
    }

    /// Upbeat coin-insert & fresh-try chime when retrying a level or spending a token.
    public func playRetry(isFinalChance: Bool = false) {
        prepare()
        if let place = placeBuffers.first {
            play(place, volume: 0.72, pan: 0)
        }
        let baseMidi = isFinalChance ? 67.0 : 69.0
        scheduleFanfareBell(midi: baseMidi + 12, delay: 0.00, volume: 0.58, sustain: 0.36, pan: -0.18)
        scheduleFanfareBell(midi: baseMidi + 17, delay: 0.075, volume: 0.64, sustain: 0.52, pan: 0.18)
        scheduleRichNote(midi: baseMidi, delay: 0.12, volume: 0.52, sustain: 0.55, brightness: 0.55, pan: 0.0)
    }

    /// Crystalline high twinkle for collecting special targets, stars, or defusing hazards.
    public func playSparkle() {
        prepare()
        scheduleRichNote(midi: 88, delay: 0.05, volume: 0.45, sustain: 0.45, brightness: 0.92, pan: 0.22)
        scheduleRichNote(midi: 91, delay: 0.11, volume: 0.42, sustain: 0.48, brightness: 0.94, pan: -0.22)
    }

    /// Crisp glassy crack or full crystal shatter.
    public func playCrack(shattered: Bool = false) {
        prepare()
        scheduleFanfareBell(midi: shattered ? 93 : 86, delay: 0.02, volume: 0.50, sustain: shattered ? 0.42 : 0.24, pan: -0.25)
        if shattered {
            scheduleFanfareBell(midi: 96, delay: 0.07, volume: 0.46, sustain: 0.48, pan: 0.25)
        }
    }

    /// Low rolling wave thud for hazard pushes, rising floors, or heavy shifts.
    public func playLowWave() {
        prepare()
        scheduleRichNote(midi: 48, delay: 0.02, volume: 0.58, sustain: 0.45, brightness: 0.22, pan: 0)
        scheduleRichNote(midi: 52, delay: 0.08, volume: 0.44, sustain: 0.38, brightness: 0.26, pan: 0)
    }

    /// Escalating mechanical clockwork tick-tock for countdown timers.
    public func playClockTick(remaining: Double, total: Double, isWholeSecond: Bool, isTick: Bool) {
        prepare()

        let elapsedRatio = total > 0 ? min(1.0, max(0.0, 1.0 - remaining / total)) : 0.5
        let pan: Float = isTick ? -0.14 : 0.14

        if remaining <= 5.0 {
            let urgency = min(1.0, max(0.0, (5.0 - remaining) / 5.0))
            let baseVol: Float = isWholeSecond ? (0.64 + Float(urgency) * 0.24) : (0.34 + Float(urgency) * 0.16)
            if isWholeSecond, let urgent = clockUrgentBuffer {
                play(urgent, volume: baseVol, pan: pan * 1.4)
            } else if let buf = isTick ? clockTickBuffer : clockTockBuffer {
                play(buf, volume: baseVol, pan: pan * 1.2)
            }
        } else if remaining <= 10.0 {
            let ramp = Float((10.0 - remaining) / 5.0)
            let vol: Float = 0.42 + ramp * 0.18
            if let buf = isTick ? clockTickBuffer : clockTockBuffer {
                play(buf, volume: vol, pan: pan * 1.2)
            }
            if isTick, let urgent = clockUrgentBuffer {
                play(urgent, volume: 0.16 + ramp * 0.18, pan: pan * 1.2)
            }
        } else if remaining <= 15.0 {
            let ramp = Float((15.0 - remaining) / 5.0)
            let vol: Float = 0.24 + ramp * 0.16
            if let buf = isTick ? clockTickBuffer : clockTockBuffer {
                play(buf, volume: vol, pan: pan)
            }
        } else {
            let vol: Float = 0.13 + Float(elapsedRatio) * 0.10
            if let buf = isTick ? clockTickBuffer : clockTockBuffer {
                play(buf, volume: vol, pan: pan * 0.7)
            }
        }
    }

    /// Attention-grabbing double stopwatch bell ping when a timed level or alert appears.
    public func playTimerAlert() {
        prepare()
        if let tick = dealTickBuffer {
            play(tick, volume: 0.65, pan: 0)
        }
        scheduleFanfareBell(midi: 79, delay: 0.00, volume: 0.62, sustain: 0.36, pan: -0.20)
        scheduleFanfareBell(midi: 84, delay: 0.11, volume: 0.68, sustain: 0.52, pan: 0.20)
    }

    /// Energetic "GO!" ping when a countdown clock starts.
    public func playTimerGo() {
        prepare()
        scheduleFanfareBell(midi: 76, delay: 0.00, volume: 0.55, sustain: 0.28, pan: -0.15)
        scheduleFanfareBell(midi: 83, delay: 0.055, volume: 0.65, sustain: 0.45, pan: 0.15)
    }

    /// Stereo-panned staggered ticks when dealing a fresh set of pieces or cards.
    public func playDeal(count: Int = 3, stagger: Double = 0.06) {
        prepare()
        guard let dealTickBuffer, count > 0 else { return }
        for index in 0..<count {
            let fraction = count > 1 ? Double(index) / Double(count - 1) : 0.5
            let pan = Float(-0.28 + 0.56 * fraction)
            let delay = 0.06 + Double(index) * stagger
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(delay))
                self?.play(dealTickBuffer, volume: 0.26, pan: pan)
            }
        }
    }

    /// End-of-run cadence: warm celebratory fanfare on a new best, or a gentle descending triad.
    public func playGameOver(isNewBest: Bool) {
        prepare()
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

    // MARK: - Engine setup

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
        let sessionRate = AVAudioSession.sharedInstance().sampleRate
        let resolvedRate = sessionRate > 0 ? sessionRate : 48_000
        sampleRate = resolvedRate
        format = AVAudioFormat(standardFormatWithSampleRate: resolvedRate, channels: 2)!

        for node in players {
            node.stop()
            engine.detach(node)
        }
        players.removeAll()
        voiceCache.removeAll()
        bellCache.removeAll()

        let mixer = engine.mainMixerNode
        mixer.outputVolume = 1.0
        for _ in 0..<Self.voiceCount {
            let node = AVAudioPlayerNode()
            engine.attach(node)
            engine.connect(node, to: mixer, format: format)
            players.append(node)
        }

        snapBuffers = [0.97, 1.0, 1.04].compactMap { mult in
            makeTickBuffer(frequency: 760 * mult, endFrequency: 560 * mult, duration: 0.022)
        }
        snapBrightBuffer = makeHoverClearPreviewBuffer()
        placeBuffers = [0.96, 1.0, 1.045].compactMap { mult in
            makeWoodTileClackBuffer(pitchScale: mult)
        }
        dealTickBuffer = makeTickBuffer(frequency: 600, endFrequency: 440, duration: 0.020)

        clockTickBuffer = makeClockEscapementBuffer(primaryFreq: 1320, bodyFreq: 540, metallic: 0.22)
        clockTockBuffer = makeClockEscapementBuffer(primaryFreq: 1020, bodyFreq: 420, metallic: 0.16)
        clockUrgentBuffer = makeClockEscapementBuffer(primaryFreq: 1760, bodyFreq: 760, metallic: 0.52)

        clearPopBuffers = [1.0, 1.35, 1.7].compactMap { makeClearPopBuffer(intensity: $0) }
        levelBoomBuffer = makeLevelBoomBuffer()
        confettiCrackles = [0.92, 1.08, 1.24, 1.40].compactMap { makeConfettiPopBuffer(pitchScale: $0) }
    }

    private func handleConfigurationChange() {
        engine.stop()
        guard isConfigured else { return }
        activateAudioSession()
        rebuildGraphAndBuffers()
        startEngineIfNeeded()
    }

    private func startEngineIfNeeded() {
        guard !engine.isRunning else { return }
        activateAudioSession()
        engine.prepare()
        do {
            try engine.start()
        } catch {
            Self.logger.error("Failed to start AVAudioEngine: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func scheduleRichNote(
        midi: Double,
        delay: Double,
        volume: Double,
        sustain: Double,
        brightness: Double,
        pan: Float
    ) {
        let freq = 440.0 * pow(2.0, (midi - 69.0) / 12.0)
        let cacheKey = "\(Int((midi * 10).rounded()))_\(Int((sustain * 100).rounded()))_\(Int((brightness * 10).rounded()))"
        let buffer: AVAudioPCMBuffer?
        if let cached = voiceCache[cacheKey] {
            buffer = cached
        } else {
            let generated = makeRichVoiceBuffer(frequency: freq, duration: sustain, brightness: brightness)
            if let generated {
                if voiceCache.count > 96 { voiceCache.removeAll() }
                voiceCache[cacheKey] = generated
            }
            buffer = generated
        }
        guard let buffer else { return }

        if delay <= 0 {
            play(buffer, volume: Float(volume), pan: pan)
        } else {
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(delay))
                self?.play(buffer, volume: Float(volume), pan: pan)
            }
        }
    }

    private func scheduleFanfareBell(
        midi: Double,
        delay: Double,
        volume: Double,
        sustain: Double,
        pan: Float
    ) {
        let freq = 440.0 * pow(2.0, (midi - 69.0) / 12.0)
        let cacheKey = "bell_\(Int((midi * 10).rounded()))_\(Int((sustain * 100).rounded()))"
        let buffer: AVAudioPCMBuffer?
        if let cached = bellCache[cacheKey] {
            buffer = cached
        } else {
            let generated = makeFanfareBellBuffer(frequency: freq, duration: sustain)
            if let generated {
                if bellCache.count > 64 { bellCache.removeAll() }
                bellCache[cacheKey] = generated
            }
            buffer = generated
        }
        guard let buffer else { return }

        if delay <= 0 {
            play(buffer, volume: Float(volume), pan: pan)
        } else {
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(delay))
                self?.play(buffer, volume: Float(volume), pan: pan)
            }
        }
    }

    private func play(_ buffer: AVAudioPCMBuffer, volume: Float, pan: Float) {
        guard !players.isEmpty else { return }
        startEngineIfNeeded()
        guard engine.isRunning else { return }

        let node = players[nextVoice]
        nextVoice = (nextVoice + 1) % players.count
        node.stop()
        node.volume = volume
        node.pan = pan
        node.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
        node.play()
    }

    // MARK: - Procedural synthesis

    private func makeTickBuffer(frequency: Double, endFrequency: Double, duration: Double) -> AVAudioPCMBuffer? {
        let frameCount = AVAudioFrameCount(sampleRate * duration)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let left = buffer.floatChannelData?[0],
              let right = buffer.floatChannelData?[1] else { return nil }
        buffer.frameLength = frameCount

        var phase = 0.0
        for i in 0..<Int(frameCount) {
            let t = Double(i) / sampleRate
            let p = t / duration
            let freq = frequency + (endFrequency - frequency) * p
            phase += 2.0 * .pi * freq / sampleRate

            let attack = min(1.0, t / 0.0012)
            let decay = exp(-t / (duration * 0.30))
            let sample = Float(sin(phase) * attack * decay * 0.88)
            left[i] = sample
            right[i] = sample
        }
        return buffer
    }

    private func makeHoverClearPreviewBuffer() -> AVAudioPCMBuffer? {
        let duration = 0.075
        let frameCount = AVAudioFrameCount(sampleRate * duration)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let left = buffer.floatChannelData?[0],
              let right = buffer.floatChannelData?[1] else { return nil }
        buffer.frameLength = frameCount

        let twoPi = 2.0 * .pi
        for i in 0..<Int(frameCount) {
            let t = Double(i) / sampleRate
            let attack = min(1.0, t / 0.002)
            let tail = min(1.0, max(0.0, (duration - t) / 0.012))
            let toneA = sin(twoPi * 1046.5 * t) * exp(-t / 0.028) * 0.55
            let toneB = sin(twoPi * 1567.98 * t) * exp(-t / 0.022) * 0.38
            let s = Float((toneA + toneB) * attack * tail * 0.90)
            left[i] = s
            right[i] = s
        }
        return buffer
    }

    private func makeWoodTileClackBuffer(pitchScale: Double) -> AVAudioPCMBuffer? {
        let duration = 0.085
        let frameCount = AVAudioFrameCount(sampleRate * duration)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let left = buffer.floatChannelData?[0],
              let right = buffer.floatChannelData?[1] else { return nil }
        buffer.frameLength = frameCount

        var phaseLow = 0.0
        var phaseMid = 0.0
        var phaseClick = 0.0
        var noiseState: UInt64 = 0x9E37_79B9_7F4A_7C15
        var lpNoise = 0.0

        for i in 0..<Int(frameCount) {
            let t = Double(i) / sampleRate
            let lowFreq = (210.0 + 190.0 * exp(-t / 0.014)) * pitchScale
            let midFreq = (520.0 + 140.0 * exp(-t / 0.009)) * pitchScale
            let clickFreq = 1120.0 * pitchScale
            phaseLow += 2.0 * .pi * lowFreq / sampleRate
            phaseMid += 2.0 * .pi * midFreq / sampleRate
            phaseClick += 2.0 * .pi * clickFreq / sampleRate

            noiseState = noiseState &* 6364136223846793005 &+ 1
            let white = (Double(Int64(bitPattern: noiseState) >> 33) / Double(Int32.max))
            lpNoise = lpNoise * 0.72 + white * 0.28

            let attack = min(1.0, t / 0.0014)
            let body = sin(phaseLow) * exp(-t / 0.024) * 0.62
            let wood = sin(phaseMid) * exp(-t / 0.012) * 0.34
            let knock = sin(phaseClick) * exp(-t / 0.005) * 0.22
            let tap = lpNoise * exp(-t / 0.004) * 0.32

            let shaped = tanh((body + wood + knock + tap) * attack * 1.15) * 0.92
            left[i] = Float(shaped)
            right[i] = Float(shaped)
        }
        return buffer
    }

    private func makeClearPopBuffer(intensity: Double) -> AVAudioPCMBuffer? {
        let duration = 0.14 + 0.04 * (intensity - 1.0)
        let frameCount = AVAudioFrameCount(sampleRate * duration)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let left = buffer.floatChannelData?[0],
              let right = buffer.floatChannelData?[1] else { return nil }
        buffer.frameLength = frameCount

        var phasePop = 0.0
        var phaseSweep = 0.0
        var noiseState: UInt64 = 0x517C_C1B7_2722_0A95
        var bpNoise = 0.0

        for i in 0..<Int(frameCount) {
            let t = Double(i) / sampleRate
            let p = t / duration
            let popFreq = 280.0 + 640.0 * (1.0 - exp(-t / 0.032))
            let sweepFreq = 900.0 + 1600.0 * p
            phasePop += 2.0 * .pi * popFreq / sampleRate
            phaseSweep += 2.0 * .pi * sweepFreq / sampleRate

            noiseState = noiseState &* 6364136223846793005 &+ 1
            let white = (Double(Int64(bitPattern: noiseState) >> 33) / Double(Int32.max))
            bpNoise = bpNoise * 0.62 + white * 0.38

            let attack = min(1.0, t / 0.002)
            let pop = sin(phasePop) * exp(-t / 0.036) * 0.62
            let sweep = sin(phaseSweep) * sin(min(1.0, p) * .pi) * exp(-t / 0.075) * 0.24 * intensity
            let air = bpNoise * exp(-t / (0.045 * intensity)) * 0.22

            let sampleL = Float(tanh((pop + sweep + air) * attack * 1.1) * 0.88)
            let sampleR = Float(tanh((pop + sweep * 0.92 - air * 0.85) * attack * 1.1) * 0.88)
            left[i] = sampleL
            right[i] = sampleR
        }
        return buffer
    }

    private func makeRichVoiceBuffer(frequency: Double, duration: Double, brightness: Double) -> AVAudioPCMBuffer? {
        let frameCount = AVAudioFrameCount(sampleRate * duration)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let left = buffer.floatChannelData?[0],
              let right = buffer.floatChannelData?[1] else { return nil }
        buffer.frameLength = frameCount

        let detune = 0.0024
        var phaseL = 0.0
        var phaseR = 0.0
        var phaseSub = 0.0
        var phaseHarm2 = 0.0
        var phaseHarm3 = 0.0
        var phaseBar = 0.0
        var noiseState: UInt64 = 0xD1B5_4A32_D192_ED03
        var malletNoise = 0.0

        let twoPiOverSR = 2.0 * .pi / sampleRate
        let subMix = frequency > 360 ? 0.22 : 0.08
        let harmonicBright = 0.45 + 0.55 * brightness

        for i in 0..<Int(frameCount) {
            let t = Double(i) / sampleRate
            let pitchEnv = 1.0 + 0.013 * exp(-t / 0.012)
            let f = frequency * pitchEnv

            phaseL += f * (1.0 + detune) * twoPiOverSR
            phaseR += f * (1.0 - detune) * twoPiOverSR
            phaseSub += (f * 0.5) * twoPiOverSR
            phaseHarm2 += (f * 2.0) * twoPiOverSR
            phaseHarm3 += (f * 3.0) * twoPiOverSR
            phaseBar += (f * 3.98) * twoPiOverSR

            noiseState = noiseState &* 6364136223846793005 &+ 1
            let white = (Double(Int64(bitPattern: noiseState) >> 33) / Double(Int32.max))
            malletNoise = malletNoise * 0.65 + white * 0.35

            let attack = min(1.0, t / 0.0032)
            let tail = min(1.0, max(0.0, (duration - t) / 0.032))
            let envMain = exp(-t / (duration * 0.44))
            let envWarm = exp(-t / (duration * 0.28))
            let envBright = exp(-t / (duration * 0.16))
            let envBar = exp(-t / 0.055)
            let envMallet = exp(-t / 0.005)

            let body = sin(phaseSub) * envWarm * subMix
            let h2 = sin(phaseHarm2) * envBright * (0.28 * harmonicBright)
            let h3 = sin(phaseHarm3) * exp(-t / (duration * 0.10)) * (0.14 * harmonicBright)
            let bar = sin(phaseBar) * envBar * (0.13 * harmonicBright)
            let mallet = malletNoise * envMallet * 0.16

            let common = body + h2 + h3 + bar + mallet
            let rawL = (sin(phaseL) * envMain * 0.66 + common) * attack * tail
            let rawR = (sin(phaseR) * envMain * 0.66 + common) * attack * tail

            left[i] = Float(tanh(rawL * 1.18) * 0.92)
            right[i] = Float(tanh(rawR * 1.18) * 0.92)
        }
        return buffer
    }

    private func makeLevelBoomBuffer() -> AVAudioPCMBuffer? {
        let duration = 0.42
        let frameCount = AVAudioFrameCount(sampleRate * duration)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let left = buffer.floatChannelData?[0],
              let right = buffer.floatChannelData?[1] else { return nil }
        buffer.frameLength = frameCount

        var phaseSub = 0.0
        var phaseWhoosh = 0.0
        var noiseState: UInt64 = 0xCAFE_BABE_1234_5678
        var lp = 0.0
        let twoPiOverSR = 2.0 * .pi / sampleRate

        for i in 0..<Int(frameCount) {
            let t = Double(i) / sampleRate
            let p = t / duration
            let subFreq = 62.0 + 103.0 * exp(-t / 0.055)
            let whooshFreq = 420.0 + 1530.0 * p * p
            phaseSub += subFreq * twoPiOverSR
            phaseWhoosh += whooshFreq * twoPiOverSR

            noiseState = noiseState &* 6364136223846793005 &+ 1
            let white = Double(Int64(bitPattern: noiseState) >> 33) / Double(Int32.max)
            lp = lp * 0.55 + white * 0.45

            let attack = min(1.0, t / 0.005)
            let tail = min(1.0, max(0.0, (duration - t) / 0.06))
            let sub = sin(phaseSub) * exp(-t / 0.14) * 0.65
            let whoosh = sin(phaseWhoosh) * sin(min(1.0, p) * .pi) * exp(-t / 0.22) * 0.26
            let sparkleAir = lp * sin(min(1.0, p) * .pi) * exp(-t / 0.18) * 0.18

            let l = Float(tanh((sub + whoosh + sparkleAir) * attack * tail * 1.15) * 0.90)
            let r = Float(tanh((sub + whoosh * 0.94 - sparkleAir * 0.85) * attack * tail * 1.15) * 0.90)
            left[i] = l
            right[i] = r
        }
        return buffer
    }

    private func makeFanfareBellBuffer(frequency: Double, duration: Double) -> AVAudioPCMBuffer? {
        let frameCount = AVAudioFrameCount(sampleRate * duration)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let left = buffer.floatChannelData?[0],
              let right = buffer.floatChannelData?[1] else { return nil }
        buffer.frameLength = frameCount

        var phaseL = 0.0
        var phaseR = 0.0
        var phaseOct = 0.0
        var phaseFifth = 0.0
        var phaseBell = 0.0
        let twoPiOverSR = 2.0 * .pi / sampleRate

        for i in 0..<Int(frameCount) {
            let t = Double(i) / sampleRate
            let shimmer = 1.0 + 0.055 * sin(2.0 * .pi * 6.5 * t) * min(1.0, t / 0.18)

            phaseL += frequency * 1.0032 * twoPiOverSR
            phaseR += frequency * 0.9968 * twoPiOverSR
            phaseOct += (frequency * 2.0) * twoPiOverSR
            phaseFifth += (frequency * 3.0) * twoPiOverSR
            phaseBell += (frequency * 5.42) * twoPiOverSR

            let attack = min(1.0, t / 0.0022)
            let tail = min(1.0, max(0.0, (duration - t) / 0.05))
            let envMain = exp(-t / (duration * 0.48))
            let envOct = exp(-t / (duration * 0.28))
            let envFifth = exp(-t / (duration * 0.18))
            let envPing = exp(-t / 0.045)

            let oct = sin(phaseOct) * envOct * 0.34
            let fifth = sin(phaseFifth) * envFifth * 0.18
            let ping = sin(phaseBell) * envPing * 0.15

            let rawL = (sin(phaseL) * envMain * 0.62 + oct + fifth + ping) * shimmer * attack * tail
            let rawR = (sin(phaseR) * envMain * 0.62 + oct - fifth * 0.7 + ping) * shimmer * attack * tail
            left[i] = Float(tanh(rawL * 1.15) * 0.90)
            right[i] = Float(tanh(rawR * 1.15) * 0.90)
        }
        return buffer
    }

    private func makeConfettiPopBuffer(pitchScale: Double) -> AVAudioPCMBuffer? {
        let duration = 0.065
        let frameCount = AVAudioFrameCount(sampleRate * duration)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let left = buffer.floatChannelData?[0],
              let right = buffer.floatChannelData?[1] else { return nil }
        buffer.frameLength = frameCount

        var phase = 0.0
        var noiseState: UInt64 = 0x1357_9BDF_2468_ACE0 &* UInt64((pitchScale * 100).rounded())
        let twoPiOverSR = 2.0 * .pi / sampleRate

        for i in 0..<Int(frameCount) {
            let t = Double(i) / sampleRate
            let freq = (520.0 + 980.0 * (1.0 - exp(-t / 0.018))) * pitchScale
            phase += freq * twoPiOverSR

            noiseState = noiseState &* 6364136223846793005 &+ 1
            let white = Double(Int64(bitPattern: noiseState) >> 33) / Double(Int32.max)

            let attack = min(1.0, t / 0.001)
            let pop = sin(phase) * exp(-t / 0.018) * 0.65
            let snap = white * exp(-t / 0.008) * 0.35
            let s = Float(tanh((pop + snap) * attack * 1.1) * 0.85)
            left[i] = s
            right[i] = s
        }
        return buffer
    }

    private func makeClockEscapementBuffer(primaryFreq: Double, bodyFreq: Double, metallic: Double) -> AVAudioPCMBuffer? {
        let duration = 0.036
        let frameCount = AVAudioFrameCount(sampleRate * duration)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let left = buffer.floatChannelData?[0],
              let right = buffer.floatChannelData?[1] else { return nil }
        buffer.frameLength = frameCount

        var phaseA = 0.0
        var phaseB = 0.0
        var phaseMetal = 0.0
        var noiseState: UInt64 = 0x7777_5555_3333_1111 ^ UInt64(primaryFreq)
        let twoPiOverSR = 2.0 * .pi / sampleRate

        for i in 0..<Int(frameCount) {
            let t = Double(i) / sampleRate
            phaseA += primaryFreq * twoPiOverSR
            phaseB += bodyFreq * twoPiOverSR
            phaseMetal += (primaryFreq * 2.38) * twoPiOverSR

            noiseState = noiseState &* 6364136223846793005 &+ 1
            let white = Double(Int64(bitPattern: noiseState) >> 33) / Double(Int32.max)

            let attack = min(1.0, t / 0.0008)
            let click = sin(phaseA) * exp(-t / 0.0055) * 0.62
            let body = sin(phaseB) * exp(-t / 0.009) * 0.34
            let metal = sin(phaseMetal) * exp(-t / 0.011) * metallic
            let snap = white * exp(-t / 0.0022) * 0.28

            let s = Float(tanh((click + body + metal + snap) * attack * 1.15) * 0.90)
            left[i] = s
            right[i] = s
        }
        return buffer
    }
}
