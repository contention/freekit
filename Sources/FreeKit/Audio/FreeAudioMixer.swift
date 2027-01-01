//  FreeAudioMixer.swift
//  Lock-free real-time PCM + polyphonic ADSR synth mixer backing `FreeAudio`.
//
//  Renders pre-synthesized mono/stereo clips (32 voices) alongside real-time harmonic
//  ADSR synth voices (20 voices) inside a single `AVAudioSourceNode` render callback
//  with zero audio-thread heap allocations, zero ARC retains/releases, and non-blocking
//  command draining via `OSAllocatedUnfairLock.withLockIfAvailable`.

import AVFAudio
import os

/// Raw PCM audio data produced by a procedural synthesis generator.
struct FreeAudioClipBuffer: Sendable {
    let left: [Float]
    /// `nil` for mono clips (rendered by sharing `left` across both channels).
    let right: [Float]?

    init(mono samples: [Float]) {
        self.left = samples
        self.right = nil
    }

    init(left: [Float], right: [Float]) {
        self.left = left
        self.right = right
    }

    var isStereo: Bool { right != nil }
    var frameCount: Int { left.count }
}

/// Trigger command for a pre-rendered PCM clip enqueued by the main thread.
struct FreeAudioVoiceCommand {
    var clipIndex: Int = -1
    var gainL: Float = 0
    var gainR: Float = 0
    var rate: Float = 1
    var delayFrames: Int = 0
}

/// Trigger/modulation command for a real-time polyphonic synth voice or master ambience/reverb/bus.
struct FreeAudioSynthCommand {
    enum Kind: UInt8 {
        case none
        case noteOn
        case noteOff
        case setPitch
        case setPan
        case setVolume
        case setBrightness
        case setAmbience
        case setHallReverb
        case setBedReverb
        case setBedVolume
        case releaseAll
        case releaseBedVoices
    }

    var kind: Kind = .none
    var bus: FreeAudioBus = .sfx
    var voiceID: UInt64 = 0
    var frequency: Double = 440
    var volume: Float = 0
    var pan: Float = 0
    var brightness: Double = 1.0
    var delayFrames: Int = 0
    var autoReleaseFrames: Int = -1
    var glideSeconds: Double = 0
    var timbre = FreeSynthTimbre.feltRhodes
    var envelope = FreeEnvelope.keys
}

private struct FreeAudioActiveVoice {
    var clipIndex: Int = -1
    var position: Float = 0
    var rate: Float = 1
    var delayFrames: Int = 0
    var gainL: Float = 0
    var gainR: Float = 0
    var age: UInt64 = 0
}

private struct FreeAudioActiveSynthVoice {
    enum Stage: UInt8 {
        case attack
        case decay
        case sustain
        case release
    }

    var voiceID: UInt64 = 0
    var age: UInt64 = 0
    var delayFrames: Int = 0
    var autoReleaseFrames: Int = -1

    var frequency: Double = 440
    var targetFrequency: Double = 440
    var glideCoeff: Double = 1.0

    var volume: Float = 0
    var targetVolume: Float = 0
    var volumeGlideCoeff: Float = 1.0
    var panCos: Float = 0.70710678
    var panSin: Float = 0.70710678
    var targetPanCos: Float = 0.70710678
    var targetPanSin: Float = 0.70710678

    var phaseL: Double = 0
    var phaseR: Double = 0
    var phaseSub: Double = 0
    var phase2: Double = 0
    var phase3: Double = 0
    var phase4: Double = 0
    var tremoloPhase: Double = 0

    var subWeight: Double = 0
    var sawMix: Double = 0
    var brightness: Double = 1.0
    var targetBrightness: Double = 1.0
    var brightnessGlideCoeff: Double = 1.0
    var filterResonance: Double = 0
    var filterEnvAmount: Double = 0
    var filterEnv: Double = 1.0
    var filterEnvDecayMul: Double = 1.0
    var svfLowL: Double = 0
    var svfBandL: Double = 0
    var svfLowR: Double = 0
    var svfBandR: Double = 0

    var vibratoPhase: Double = 0
    var vibratoRate: Double = 0
    var vibratoDepth: Double = 0
    var vibratoRamp: Double = 0
    var vibratoRampStep: Double = 0

    var breathNoise: Double = 0
    var noiseState: UInt64 = 0x9E37_79B9_7F4A_7C15
    var breathLp: Double = 0
    var hammerNoise: Double = 0
    var hammerEnv: Double = 1.0
    var hammerDecayMul: Double = 1.0
    var hammerLp: Double = 0
    var hammerHp: Double = 0
    var h2Ratio: Double = 2.0
    var h3Ratio: Double = 3.0
    var h4Ratio: Double = 4.0

    var formantMix: Double = 0
    var f1LowL: Double = 0
    var f1BandL: Double = 0
    var f1LowR: Double = 0
    var f1BandR: Double = 0
    var f2LowL: Double = 0
    var f2BandL: Double = 0
    var f2LowR: Double = 0
    var f2BandR: Double = 0

    var h2Weight: Double = 0
    var h3Weight: Double = 0
    var h4Weight: Double = 0
    var h2Env: Double = 1
    var h3Env: Double = 1
    var h4Env: Double = 1
    var h2DecayMul: Double = 1
    var h3DecayMul: Double = 1
    var h4DecayMul: Double = 1
    var inharmonicRatio: Double = 4.0
    var detune: Double = 0
    var bendAmount: Double = 0
    var bendEnv: Double = 1
    var bendDecayMul: Double = 1
    var tremoloRate: Double = 0
    var tremoloDepth: Double = 0

    var stage: Stage = .attack
    var envLevel: Double = 0
    var attackStep: Double = 0
    var decayMul: Double = 1
    var sustainLevel: Double = 0.5
    var releaseMul: Double = 1
}

/// Real-time Karplus–Strong plucked string voice backed by a fixed slice inside `stringBuffers`.
private struct FreeAudioStringVoice {
    var active: Bool = false
    var age: UInt64 = 0
    var delayFrames: Int = 0
    var remainingFrames: Int = 0
    var writeIndex: Int = 0
    var delayLength: Double = 100
    var damping: Float = 0.28
    var feedbackGain: Float = 0.994
    var prevSample: Float = 0
    var bodyLp: Float = 0
    var gainL: Float = 0
    var gainR: Float = 0
}

private struct FreeAudioClipDescriptor {
    var samplesL: UnsafePointer<Float>? = nil
    var samplesR: UnsafePointer<Float>? = nil
    var count: Int = 0
    var isMono: Bool = true
}

private struct FreeAudioPendingClip {
    var index: Int = -1
    var descriptor = FreeAudioClipDescriptor()
}

private struct FreeAudioPendingState {
    static let commandCapacity = 64
    static let synthCommandCapacity = 64
    static let clipPublicationCapacity = 160

    var commands = [FreeAudioVoiceCommand](repeating: FreeAudioVoiceCommand(), count: commandCapacity)
    var commandCount = 0

    var synthCommands = [FreeAudioSynthCommand](repeating: FreeAudioSynthCommand(), count: synthCommandCapacity)
    var synthCommandCount = 0

    var newClips = [FreeAudioPendingClip](repeating: FreeAudioPendingClip(), count: clipPublicationCapacity)
    var newClipCount = 0

    var shouldClear = false

    mutating func push(_ command: FreeAudioVoiceCommand) {
        if commandCount < Self.commandCapacity {
            commands[commandCount] = command
            commandCount += 1
        } else {
            commands[Self.commandCapacity - 1] = command
        }
    }

    mutating func pushSynth(_ command: FreeAudioSynthCommand) {
        if synthCommandCount < Self.synthCommandCapacity {
            synthCommands[synthCommandCount] = command
            synthCommandCount += 1
        } else {
            synthCommands[Self.synthCommandCapacity - 1] = command
        }
    }

    mutating func publishClip(index: Int, descriptor: FreeAudioClipDescriptor) -> Bool {
        guard newClipCount < Self.clipPublicationCapacity else { return false }
        newClips[newClipCount] = FreeAudioPendingClip(index: index, descriptor: descriptor)
        newClipCount += 1
        return true
    }

    mutating func clearAll() {
        commandCount = 0
        synthCommandCount = 0
        shouldClear = true
    }
}

/// Real-time audio mixer state owned by a single `AVAudioSourceNode`.
///
/// - Main thread allocates immutable unmanaged PCM buffers, publishes their descriptors
///   under an unfair lock (~20 ns), and pushes tiny clip/synth command structs.
/// - Audio thread uses `withLockIfAvailable` so it **never** blocks on the main thread,
///   drains newly published clip descriptors before staged commands, and mixes up to
///   32 PCM voices + 20 real-time ADSR synth voices with zero heap allocations.
/// - Owned PCM buffers remain alive for the entire lifetime of `FreeAudioMixerState` and
///   are freed in `deinit` only after `AVAudioEngine` has stopped and detached the node.
final class FreeAudioMixerState: @unchecked Sendable {
    static let maxVoices = 32
    static let sfxSynthVoiceCount = 18
    static let bedSynthVoiceCount = 18
    static let maxSynthVoices = sfxSynthVoiceCount + bedSynthVoiceCount
    static let maxStringVoices = 12
    static let stringBufferSize = 1024 // Power of 2 for bitmask wrapping; down to ~47 Hz at 48 kHz
    static let maxClips = 512
    static let maxChunkFrames = 512

    private let sampleRate: Double
    private let twoPiOverSR: Double
    private let panSmoothing: Float
    private let pending = OSAllocatedUnfairLock(initialState: FreeAudioPendingState())

    // Main-thread-owned memory backing published clip descriptors (freed in `deinit`).
    private var ownedBuffers: [UnsafeMutableBufferPointer<Float>] = []
    private var nextClipIndex = 0

    // Audio-thread-only state (never touched outside `render` after `init`).
    private var audioClips = [FreeAudioClipDescriptor](repeating: FreeAudioClipDescriptor(), count: maxClips)
    private var voices = [FreeAudioActiveVoice](repeating: FreeAudioActiveVoice(), count: maxVoices)
    private var synthVoices = [FreeAudioActiveSynthVoice](repeating: FreeAudioActiveSynthVoice(), count: maxSynthVoices)
    private var stringVoices = [FreeAudioStringVoice](repeating: FreeAudioStringVoice(), count: maxStringVoices)
    private var stringBuffers = [Float](repeating: 0, count: maxStringVoices * stringBufferSize)
    private var stringRngState: UInt64 = 0x517C_C1B7_2722_0A95
    private var stagedCommands = [FreeAudioVoiceCommand](
        repeating: FreeAudioVoiceCommand(),
        count: FreeAudioPendingState.commandCapacity
    )
    private var stagedSynthCommands = [FreeAudioSynthCommand](
        repeating: FreeAudioSynthCommand(),
        count: FreeAudioPendingState.synthCommandCapacity
    )
    private var voiceAgeCounter: UInt64 = 0

    // Optional warm stereo cross-delay ambience bus (pre-allocated once, zero audio-thread allocs).
    private var ambienceLevel: Float = 0
    private var delayBufferL: [Float]
    private var delayBufferR: [Float]
    private let delayTapL: Int
    private let delayTapR: Int
    private let delayEarlyL: Int
    private let delayEarlyR: Int
    private var delayWriteIndex = 0
    private var delayHpStateL: Float = 0
    private var delayHpStateR: Float = 0
    private var delayLpStateL: Float = 0
    private var delayLpStateR: Float = 0
    private let delayHpAlpha: Float
    private let delayLpAlpha: Float
    private var delayActiveFrames = 0

    // Dedicated background `.bed` bus, stereo concert-hall reverb, and gentle master glue compressor.
    private var hallReverb: FreeAudioHallReverb
    private var hallReverbLevel: Float = 0
    private var bedReverbLevel: Float = 0.65
    private var bedGain: Float = 1.0
    private var targetBedGain: Float = 1.0
    private var bedGainGlideCoeff: Float = 1.0
    private var bedScratchL = [Float](repeating: 0, count: maxChunkFrames)
    private var bedScratchR = [Float](repeating: 0, count: maxChunkFrames)
    private var reverbSendL = [Float](repeating: 0, count: maxChunkFrames)
    private var reverbSendR = [Float](repeating: 0, count: maxChunkFrames)
    // Gentle 2.2 kHz presence-carve SVF on `.bed` bus so foreground SFX stay crystal clear.
    private var bedCarveLowL: Float = 0
    private var bedCarveBandL: Float = 0
    private var bedCarveLowR: Float = 0
    private var bedCarveBandR: Float = 0
    private let bedCarveA1: Float
    private let bedCarveA2: Float
    private let bedCarveA3: Float
    // Gentle master glue compressor state.
    private var compEnv: Float = 0
    private let compAttackAlpha: Float
    private let compReleaseAlpha: Float

    init(initialClips: [FreeAudioClipBuffer] = [], sampleRate: Double = 48_000) {
        self.sampleRate = sampleRate > 0 ? sampleRate : 48_000
        self.twoPiOverSR = (2.0 * .pi) / self.sampleRate
        self.panSmoothing = Float(1.0 - exp(-1.0 / (0.008 * self.sampleRate)))
        let tapL = max(64, Int((0.193 * self.sampleRate).rounded()))
        let tapR = max(64, Int((0.289 * self.sampleRate).rounded()))
        let bufLen = max(tapL, tapR) + 64
        self.delayTapL = tapL
        self.delayTapR = tapR
        self.delayEarlyL = max(32, Int((0.029 * self.sampleRate).rounded()))
        self.delayEarlyR = max(32, Int((0.047 * self.sampleRate).rounded()))
        self.delayBufferL = [Float](repeating: 0, count: bufLen)
        self.delayBufferR = [Float](repeating: 0, count: bufLen)
        self.delayHpAlpha = Float(1.0 - exp(-2.0 * .pi * 190.0 / self.sampleRate))
        self.delayLpAlpha = Float(1.0 - exp(-2.0 * .pi * 3100.0 / self.sampleRate))
        self.hallReverb = FreeAudioHallReverb(sampleRate: self.sampleRate)
        let carveG = Float(tan(.pi * min(2200.0, self.sampleRate * 0.30) / self.sampleRate))
        let carveK: Float = 1.25
        let cA1 = 1.0 / (1.0 + carveG * (carveG + carveK))
        self.bedCarveA1 = cA1
        self.bedCarveA2 = carveG * cA1
        self.bedCarveA3 = carveG * carveG * cA1
        self.compAttackAlpha = Float(1.0 - exp(-1.0 / (0.012 * self.sampleRate)))
        self.compReleaseAlpha = Float(1.0 - exp(-1.0 / (0.240 * self.sampleRate)))
        ownedBuffers.reserveCapacity(initialClips.count * 2)
        for buffer in initialClips {
            guard nextClipIndex < Self.maxClips else { break }
            let descriptor = allocateDescriptor(for: buffer)
            audioClips[nextClipIndex] = descriptor
            nextClipIndex += 1
        }
    }

    deinit {
        for buffer in ownedBuffers {
            buffer.deallocate()
        }
    }

    var remainingClipCapacity: Int {
        max(0, Self.maxClips - nextClipIndex)
    }

    /// Allocates and publishes a new clip while the mixer is live.
    func appendClip(_ buffer: FreeAudioClipBuffer) -> Int? {
        guard nextClipIndex < Self.maxClips else { return nil }
        let index = nextClipIndex
        let descriptor = allocateDescriptor(for: buffer)
        let published = pending.withLock { state in
            state.publishClip(index: index, descriptor: descriptor)
        }
        guard published else { return nil }
        nextClipIndex += 1
        return index
    }

    /// Allocates and publishes a batch of clips in a single lock acquisition.
    func appendClips(_ buffers: [FreeAudioClipBuffer]) -> Int? {
        guard !buffers.isEmpty, nextClipIndex + buffers.count <= Self.maxClips else { return nil }
        let startIndex = nextClipIndex
        let descriptors = buffers.map { allocateDescriptor(for: $0) }
        let published = pending.withLock { state -> Bool in
            guard state.newClipCount + descriptors.count <= FreeAudioPendingState.clipPublicationCapacity else {
                return false
            }
            for (offset, descriptor) in descriptors.enumerated() {
                _ = state.publishClip(index: startIndex + offset, descriptor: descriptor)
            }
            return true
        }
        guard published else { return nil }
        nextClipIndex += buffers.count
        return startIndex
    }

    func push(_ command: FreeAudioVoiceCommand) {
        pending.withLock { $0.push(command) }
    }

    func pushSynth(_ command: FreeAudioSynthCommand) {
        pending.withLock { $0.pushSynth(command) }
    }

    func clearAll() {
        pending.withLock { $0.clearAll() }
    }

    // MARK: - Real-time render callback (audio thread)

    func render(frameCount: Int, into audioBufferList: UnsafeMutablePointer<AudioBufferList>) {
        // Non-blocking drain: clip descriptors are always installed before voice commands.
        let drained: (shouldClear: Bool, clipCount: Int, synthCount: Int) = pending.withLockIfAvailable { state in
            if state.newClipCount > 0 {
                for i in 0..<state.newClipCount {
                    let entry = state.newClips[i]
                    if entry.index >= 0, entry.index < Self.maxClips {
                        audioClips[entry.index] = entry.descriptor
                    }
                }
                state.newClipCount = 0
            }

            let clear = state.shouldClear
            state.shouldClear = false

            let cCount = state.commandCount
            for i in 0..<cCount {
                stagedCommands[i] = state.commands[i]
            }
            state.commandCount = 0

            let sCount = state.synthCommandCount
            for i in 0..<sCount {
                stagedSynthCommands[i] = state.synthCommands[i]
            }
            state.synthCommandCount = 0

            return (clear, cCount, sCount)
        } ?? (false, 0, 0)

        if drained.shouldClear {
            for i in 0..<Self.maxVoices {
                voices[i].clipIndex = -1
            }
            for i in 0..<Self.maxSynthVoices {
                synthVoices[i].voiceID = 0
            }
            for i in 0..<Self.maxStringVoices {
                stringVoices[i].active = false
            }
            clearDelayBus()
            hallReverb.clear()
            bedCarveLowL = 0; bedCarveBandL = 0
            bedCarveLowR = 0; bedCarveBandR = 0
            compEnv = 0
        }

        for i in 0..<drained.clipCount {
            activateClip(stagedCommands[i])
        }
        for i in 0..<drained.synthCount {
            applySynthCommand(stagedSynthCommands[i])
        }

        let buffers = UnsafeMutableAudioBufferListPointer(audioBufferList)
        guard buffers.count >= 2,
              let leftPtr = buffers[0].mData?.assumingMemoryBound(to: Float.self),
              let rightPtr = buffers[1].mData?.assumingMemoryBound(to: Float.self)
        else { return }

        leftPtr.initialize(repeating: 0, count: frameCount)
        rightPtr.initialize(repeating: 0, count: frameCount)

        // Render in fixed <=512-frame chunks so scratch buses never allocate on the audio thread.
        var offset = 0
        while offset < frameCount {
            let chunk = min(Self.maxChunkFrames, frameCount - offset)
            let outL = leftPtr.advanced(by: offset)
            let outR = rightPtr.advanced(by: offset)
            renderChunk(frameCount: chunk, leftPtr: outL, rightPtr: outR)
            offset += chunk
        }
    }

    private func renderChunk(
        frameCount: Int,
        leftPtr: UnsafeMutablePointer<Float>,
        rightPtr: UnsafeMutablePointer<Float>
    ) {
        // 1. Foreground `.sfx` bus: PCM clips, Karplus–Strong strings, and `.sfx` synth voices (0..<18).
        var sfxActive = renderClipVoices(frameCount: frameCount, leftPtr: leftPtr, rightPtr: rightPtr)
        if renderSynthVoices(
            voiceRange: 0..<Self.sfxSynthVoiceCount,
            frameCount: frameCount,
            leftPtr: leftPtr,
            rightPtr: rightPtr
        ) {
            sfxActive = true
        }
        if renderStringVoices(frameCount: frameCount, leftPtr: leftPtr, rightPtr: rightPtr) {
            sfxActive = true
        }

        if ambienceLevel > 0.001 || delayActiveFrames > 0 {
            if applyStereoAmbience(frameCount: frameCount, leftPtr: leftPtr, rightPtr: rightPtr, dryActive: sfxActive) {
                sfxActive = true
            }
        }

        // 2. Background `.bed` bus (18..<36): isolated scratch buffer with smooth gain ramp & mid carve.
        for i in 0..<frameCount {
            bedScratchL[i] = 0
            bedScratchR[i] = 0
        }
        let bedActive: Bool = bedScratchL.withUnsafeMutableBufferPointer { bL in
            bedScratchR.withUnsafeMutableBufferPointer { bR in
                renderSynthVoices(
                    voiceRange: Self.sfxSynthVoiceCount..<Self.maxSynthVoices,
                    frameCount: frameCount,
                    leftPtr: bL.baseAddress!,
                    rightPtr: bR.baseAddress!
                )
            }
        }

        if bedActive {
            let a1 = bedCarveA1
            let a2 = bedCarveA2
            let a3 = bedCarveA3
            for i in 0..<frameCount {
                if bedGain != targetBedGain {
                    bedGain += (targetBedGain - bedGain) * bedGainGlideCoeff
                    if abs(bedGain - targetBedGain) < 0.0002 { bedGain = targetBedGain }
                }
                let rawL = bedScratchL[i]
                let rawR = bedScratchR[i]

                // Subtle -2 dB presence dip at ~2.2 kHz so gameplay clicks & chimes sit clearly on top.
                let v3L = rawL - bedCarveLowL
                let v1L = a1 * bedCarveBandL + a2 * v3L
                let v2L = bedCarveLowL + a2 * bedCarveBandL + a3 * v3L
                bedCarveBandL = 2.0 * v1L - bedCarveBandL
                bedCarveLowL = 2.0 * v2L - bedCarveLowL

                let v3R = rawR - bedCarveLowR
                let v1R = a1 * bedCarveBandR + a2 * v3R
                let v2R = bedCarveLowR + a2 * bedCarveBandR + a3 * v3R
                bedCarveBandR = 2.0 * v1R - bedCarveBandR
                bedCarveLowR = 2.0 * v2R - bedCarveLowR

                bedScratchL[i] = (rawL - v1L * 0.22) * bedGain
                bedScratchR[i] = (rawR - v1R * 0.22) * bedGain
            }
        } else if bedGain != targetBedGain {
            // Keep smooth gain ramp progressing even during silent rests.
            for _ in 0..<frameCount {
                bedGain += (targetBedGain - bedGain) * bedGainGlideCoeff
            }
            if abs(bedGain - targetBedGain) < 0.0002 { bedGain = targetBedGain }
        }

        // 3. Stereo concert-hall reverb fed independently by `sfx * hallReverb` and `bed * bedReverb`.
        let sfxVerbSend = sfxActive && hallReverbLevel > 0.001
        let bedVerbSend = bedActive && bedReverbLevel > 0.001 && bedGain > 0.001
        let anyVerbSend = sfxVerbSend || bedVerbSend
        let runHallVerb = anyVerbSend || hallReverb.isTailActive

        if runHallVerb {
            let sfxSend = sfxVerbSend ? hallReverbLevel : 0
            let bedSend = bedVerbSend ? bedReverbLevel : 0
            for i in 0..<frameCount {
                reverbSendL[i] = leftPtr[i] * sfxSend + bedScratchL[i] * bedSend
                reverbSendR[i] = rightPtr[i] * sfxSend + bedScratchR[i] * bedSend
            }
        }

        // Mix dry `.bed` into master stereo output.
        if bedActive {
            for i in 0..<frameCount {
                leftPtr[i] += bedScratchL[i]
                rightPtr[i] += bedScratchR[i]
            }
        }

        var anyActive = sfxActive || bedActive
        if runHallVerb {
            let verbProduced: Bool = reverbSendL.withUnsafeBufferPointer { sL in
                reverbSendR.withUnsafeBufferPointer { sR in
                    hallReverb.processAndMix(
                        frameCount: frameCount,
                        sendL: sL.baseAddress!,
                        sendR: sR.baseAddress!,
                        outL: leftPtr,
                        outR: rightPtr,
                        sendActive: anyVerbSend
                    )
                }
            }
            if verbProduced { anyActive = true }
        }

        // 4. Gentle master glue compressor + soft-clip & non-finite safety guard.
        if anyActive {
            let threshold: Float = 0.58
            let slope: Float = 1.0 - (1.0 / 2.4)
            let atk = compAttackAlpha
            let rel = compReleaseAlpha
            var env = compEnv
            for i in 0..<frameCount {
                var l = leftPtr[i]
                var r = rightPtr[i]
                if !l.isFinite { l = 0 }
                if !r.isFinite { r = 0 }
                let level = max(abs(l), abs(r))
                env += (level - env) * (level > env ? atk : rel)
                if env > threshold {
                    let over = env - threshold
                    let gain = (threshold + over * (1.0 - slope)) / max(env, 1e-6)
                    l *= gain
                    r *= gain
                }
                if l > 0.92 || l < -0.92 { l = tanh(l) }
                if r > 0.92 || r < -0.92 { r = tanh(r) }
                leftPtr[i] = l
                rightPtr[i] = r
            }
            compEnv = env
        }
    }

    // MARK: - PCM clip rendering

    private func renderClipVoices(
        frameCount: Int,
        leftPtr: UnsafeMutablePointer<Float>,
        rightPtr: UnsafeMutablePointer<Float>
    ) -> Bool {
        var anyActive = false
        for v in 0..<Self.maxVoices {
            let clipIndex = voices[v].clipIndex
            guard clipIndex >= 0, clipIndex < Self.maxClips else { continue }

            var outStart = 0
            if voices[v].delayFrames > 0 {
                if voices[v].delayFrames >= frameCount {
                    voices[v].delayFrames -= frameCount
                    continue
                }
                outStart = voices[v].delayFrames
                voices[v].delayFrames = 0
            }

            let desc = audioClips[clipIndex]
            let clipLen = desc.count
            guard clipLen >= 2, let srcL = desc.samplesL, let srcR = desc.samplesR else {
                voices[v].clipIndex = -1
                continue
            }

            let gainL = voices[v].gainL
            let gainR = voices[v].gainR
            let rate = voices[v].rate

            if rate == 1.0 {
                var posIdx = Int(voices[v].position)
                if posIdx >= clipLen {
                    voices[v].clipIndex = -1
                    continue
                }
                anyActive = true
                let remainingFrames = frameCount - outStart
                let remainingSamples = clipLen - posIdx
                let steps = min(remainingFrames, remainingSamples)
                var i = outStart
                let end = outStart + steps
                if desc.isMono {
                    while i < end {
                        let s = srcL[posIdx]
                        leftPtr[i] += s * gainL
                        rightPtr[i] += s * gainR
                        posIdx += 1
                        i += 1
                    }
                } else {
                    while i < end {
                        leftPtr[i] += srcL[posIdx] * gainL
                        rightPtr[i] += srcR[posIdx] * gainR
                        posIdx += 1
                        i += 1
                    }
                }
                if posIdx >= clipLen {
                    voices[v].clipIndex = -1
                } else {
                    voices[v].position = Float(posIdx)
                }
            } else {
                let maxPos = Float(clipLen - 1)
                var pos = voices[v].position
                if pos >= maxPos {
                    voices[v].clipIndex = -1
                    continue
                }
                anyActive = true
                var i = outStart
                if desc.isMono {
                    while i < frameCount && pos < maxPos {
                        let idx = Int(pos)
                        let frac = pos - Float(idx)
                        let s = srcL[idx] + (srcL[idx + 1] - srcL[idx]) * frac
                        leftPtr[i] += s * gainL
                        rightPtr[i] += s * gainR
                        pos += rate
                        i += 1
                    }
                } else {
                    while i < frameCount && pos < maxPos {
                        let idx = Int(pos)
                        let frac = pos - Float(idx)
                        let sL = srcL[idx] + (srcL[idx + 1] - srcL[idx]) * frac
                        let sR = srcR[idx] + (srcR[idx + 1] - srcR[idx]) * frac
                        leftPtr[i] += sL * gainL
                        rightPtr[i] += sR * gainR
                        pos += rate
                        i += 1
                    }
                }
                if pos >= maxPos {
                    voices[v].clipIndex = -1
                } else {
                    voices[v].position = pos
                }
            }
        }
        return anyActive
    }

    // MARK: - Real-time polyphonic ADSR synth rendering

    private func renderSynthVoices(
        voiceRange: Range<Int>,
        frameCount: Int,
        leftPtr: UnsafeMutablePointer<Float>,
        rightPtr: UnsafeMutablePointer<Float>
    ) -> Bool {
        var anyActive = false
        let twoPi = 2.0 * .pi
        let twoPiOverSR = self.twoPiOverSR
        let panAlpha = self.panSmoothing

        for v in voiceRange {
            guard synthVoices[v].voiceID != 0 else { continue }

            var outStart = 0
            if synthVoices[v].delayFrames > 0 {
                if synthVoices[v].delayFrames >= frameCount {
                    synthVoices[v].delayFrames -= frameCount
                    continue
                }
                outStart = synthVoices[v].delayFrames
                synthVoices[v].delayFrames = 0
            }

            anyActive = true
            var voice = synthVoices[v]
            let hasSub = voice.subWeight > 1e-4
            let hasSaw = voice.sawMix > 1e-4
            let hasH2 = voice.h2Weight > 1e-4
            let hasH3 = voice.h3Weight > 1e-4
            let hasH4 = voice.h4Weight > 1e-4
            let hasTremolo = voice.tremoloRate > 0 && voice.tremoloDepth > 1e-4
            let hasVibrato = voice.vibratoRate > 0 && voice.vibratoDepth > 1e-5
            let hasBreath = voice.breathNoise > 1e-4
            let hasHammer = voice.hammerNoise > 1e-4
            let hasFormants = voice.formantMix > 1e-4
            let tremoloStep = voice.tremoloRate * twoPiOverSR
            let vibratoStep = voice.vibratoRate * twoPiOverSR
            let invSR = 1.0 / sampleRate
            let maxFilterCutoff = sampleRate * 0.34
            // Damping `k` for TPT ZDF-SVF: 2.0 (critically damped) down to 0.75 (warm resonance).
            let svfK = max(0.75, 2.0 - 1.60 * voice.filterResonance)

            var alive = true
            var i = outStart
            while i < frameCount {
                // One-shot auto-release countdown.
                if voice.autoReleaseFrames > 0 {
                    voice.autoReleaseFrames -= 1
                    if voice.autoReleaseFrames == 0 {
                        voice.stage = .release
                    }
                }

                // Advance ADSR envelope.
                switch voice.stage {
                case .attack:
                    voice.envLevel += voice.attackStep
                    if voice.envLevel >= 1.0 {
                        voice.envLevel = 1.0
                        voice.stage = .decay
                    }
                case .decay:
                    voice.envLevel = voice.sustainLevel + (voice.envLevel - voice.sustainLevel) * voice.decayMul
                    if voice.sustainLevel <= 0.0005 {
                        if voice.envLevel < 0.0004 {
                            alive = false
                            break
                        }
                    } else if abs(voice.envLevel - voice.sustainLevel) < 0.0004 {
                        voice.envLevel = voice.sustainLevel
                        voice.stage = .sustain
                    }
                case .sustain:
                    break
                case .release:
                    voice.envLevel *= voice.releaseMul
                    if voice.envLevel < 0.0004 {
                        alive = false
                        break
                    }
                }
                if !alive { break }

                // Smooth pitch glide, attack settle, and organic pitch vibrato.
                if voice.frequency != voice.targetFrequency {
                    voice.frequency += (voice.targetFrequency - voice.frequency) * voice.glideCoeff
                    if abs(voice.frequency - voice.targetFrequency) < 0.01 {
                        voice.frequency = voice.targetFrequency
                    }
                }
                var f = voice.frequency
                if voice.bendAmount > 0 && voice.bendEnv > 1e-4 {
                    f *= (1.0 + voice.bendAmount * voice.bendEnv)
                    voice.bendEnv *= voice.bendDecayMul
                }
                if hasVibrato {
                    voice.vibratoPhase += vibratoStep
                    if voice.vibratoPhase >= twoPi { voice.vibratoPhase -= twoPi }
                    if voice.vibratoRamp < 1.0 {
                        voice.vibratoRamp = min(1.0, voice.vibratoRamp + voice.vibratoRampStep)
                    }
                    f *= (1.0 + sin(voice.vibratoPhase) * voice.vibratoDepth * voice.vibratoRamp)
                }

                let step = f * twoPiOverSR
                voice.phaseL += step * (1.0 + voice.detune)
                voice.phaseR += step * (1.0 - voice.detune)
                if voice.phaseL >= twoPi { voice.phaseL -= twoPi }
                if voice.phaseR >= twoPi { voice.phaseR -= twoPi }

                let sinL = sin(voice.phaseL)
                let sinR = sin(voice.phaseR)

                var baseL = sinL
                var baseR = sinR
                if hasSaw {
                    // Alias-free warm 4-harmonic saw blend using exact trig multiples.
                    let cosL = cos(voice.phaseL)
                    let cosR = cos(voice.phaseR)
                    let sin2L = 2.0 * sinL * cosL
                    let sin2R = 2.0 * sinR * cosR
                    let cos2L = cosL * cosL - sinL * sinL
                    let cos2R = cosR * cosR - sinR * sinR
                    let sin3L = sin2L * cosL + cos2L * sinL
                    let sin3R = sin2R * cosR + cos2R * sinR
                    let sin4L = 2.0 * sin2L * cos2L
                    let sin4R = 2.0 * sin2R * cos2R
                    let sawL = (sinL + 0.50 * sin2L + 0.33 * sin3L + 0.22 * sin4L) * 0.62
                    let sawR = (sinR + 0.50 * sin2R + 0.33 * sin3R + 0.22 * sin4R) * 0.62
                    let m = voice.sawMix
                    baseL = sinL * (1.0 - m) + sawL * m
                    baseR = sinR * (1.0 - m) + sawR * m
                }

                var overtones = 0.0
                if hasSub {
                    voice.phaseSub += step * 0.5
                    if voice.phaseSub >= twoPi { voice.phaseSub -= twoPi }
                    overtones += sin(voice.phaseSub) * voice.subWeight
                }
                if hasH2 && voice.h2Env > 1e-4 {
                    voice.phase2 += step * voice.h2Ratio
                    if voice.phase2 >= twoPi { voice.phase2 -= twoPi }
                    overtones += sin(voice.phase2) * voice.h2Weight * voice.h2Env
                    voice.h2Env *= voice.h2DecayMul
                }
                if hasH3 && voice.h3Env > 1e-4 {
                    voice.phase3 += step * voice.h3Ratio
                    if voice.phase3 >= twoPi { voice.phase3 -= twoPi }
                    overtones += sin(voice.phase3) * voice.h3Weight * voice.h3Env
                    voice.h3Env *= voice.h3DecayMul
                }
                if hasH4 && voice.h4Env > 1e-4 {
                    voice.phase4 += step * voice.h4Ratio
                    if voice.phase4 >= twoPi { voice.phase4 -= twoPi }
                    overtones += sin(voice.phase4) * voice.h4Weight * voice.h4Env
                    voice.h4Env *= voice.h4DecayMul
                }
                if hasBreath {
                    voice.noiseState = voice.noiseState &* 6364136223846793005 &+ 1
                    let white = Double(Int64(bitPattern: voice.noiseState) >> 33) / Double(Int32.max)
                    voice.breathLp += (white - voice.breathLp) * 0.28
                    let airBoost = 1.0 + 1.4 * voice.filterEnv
                    overtones += voice.breathLp * voice.breathNoise * airBoost
                }
                if hasHammer && voice.hammerEnv > 1e-4 {
                    voice.noiseState = voice.noiseState &* 6364136223846793005 &+ 1
                    let white = Double(Int64(bitPattern: voice.noiseState) >> 33) / Double(Int32.max)
                    // Soft band-passed felt hammer thump decaying cleanly within ~25 ms.
                    voice.hammerLp += (white - voice.hammerLp) * 0.22
                    voice.hammerHp += (voice.hammerLp - voice.hammerHp) * 0.05
                    let feltStrike = voice.hammerLp - voice.hammerHp
                    overtones += feltStrike * voice.hammerNoise * voice.hammerEnv
                    voice.hammerEnv *= voice.hammerDecayMul
                }

                var sigL = baseL * 0.68 + overtones
                var sigR = baseR * 0.68 + overtones

                // Unconditionally stable 2-pole trapezoidal (TPT / ZDF) resonant SVF low-pass filter.
                if voice.brightness != voice.targetBrightness {
                    voice.brightness += (voice.targetBrightness - voice.brightness) * voice.brightnessGlideCoeff
                    if abs(voice.brightness - voice.targetBrightness) < 0.0005 {
                        voice.brightness = voice.targetBrightness
                    }
                }
                if voice.filterEnv > 1e-4 {
                    voice.filterEnv *= voice.filterEnvDecayMul
                }
                let effectiveBrightness = min(1.0, voice.brightness + voice.filterEnvAmount * voice.filterEnv)
                if effectiveBrightness < 0.985 || voice.filterResonance > 0.01 {
                    let cutoffHz = min(maxFilterCutoff, 180.0 * pow(56.0, effectiveBrightness))
                    let g = tan(.pi * cutoffHz * invSR)
                    let a1 = 1.0 / (1.0 + g * (g + svfK))
                    let a2 = g * a1
                    let a3 = g * a2

                    let v3L = sigL - voice.svfLowL
                    let v1L = a1 * voice.svfBandL + a2 * v3L
                    let v2L = voice.svfLowL + a2 * voice.svfBandL + a3 * v3L
                    voice.svfBandL = 2.0 * v1L - voice.svfBandL
                    voice.svfLowL = 2.0 * v2L - voice.svfLowL

                    let v3R = sigR - voice.svfLowR
                    let v1R = a1 * voice.svfBandR + a2 * v3R
                    let v2R = voice.svfLowR + a2 * voice.svfBandR + a3 * v3R
                    voice.svfBandR = 2.0 * v1R - voice.svfBandR
                    voice.svfLowR = 2.0 * v2R - voice.svfLowR

                    sigL = v2L
                    sigR = v2R
                }

                // Optional dual-formant vocal tract resonator morphing smoothly "Ooh" <-> "Aah".
                if hasFormants {
                    let vowel = min(max((effectiveBrightness - 0.12) / 0.82, 0), 1)
                    let f1Hz = min(maxFilterCutoff, 330.0 + 380.0 * vowel)
                    let f2Hz = min(maxFilterCutoff, 780.0 + 440.0 * vowel)

                    let g1 = tan(.pi * f1Hz * invSR)
                    let k1 = 0.38
                    let a11 = 1.0 / (1.0 + g1 * (g1 + k1))
                    let a12 = g1 * a11
                    let a13 = g1 * a12

                    let g2 = tan(.pi * f2Hz * invSR)
                    let k2 = 0.46
                    let a21 = 1.0 / (1.0 + g2 * (g2 + k2))
                    let a22 = g2 * a21
                    let a23 = g2 * a22

                    let srcL = baseL * 0.72 + overtones
                    let srcR = baseR * 0.72 + overtones

                    let f1v3L = srcL - voice.f1LowL
                    let f1v1L = a11 * voice.f1BandL + a12 * f1v3L
                    let f1v2L = voice.f1LowL + a12 * voice.f1BandL + a13 * f1v3L
                    voice.f1BandL = 2.0 * f1v1L - voice.f1BandL
                    voice.f1LowL = 2.0 * f1v2L - voice.f1LowL

                    let f1v3R = srcR - voice.f1LowR
                    let f1v1R = a11 * voice.f1BandR + a12 * f1v3R
                    let f1v2R = voice.f1LowR + a12 * voice.f1BandR + a13 * f1v3R
                    voice.f1BandR = 2.0 * f1v1R - voice.f1BandR
                    voice.f1LowR = 2.0 * f1v2R - voice.f1LowR

                    let f2v3L = srcL - voice.f2LowL
                    let f2v1L = a21 * voice.f2BandL + a22 * f2v3L
                    let f2v2L = voice.f2LowL + a22 * voice.f2BandL + a23 * f2v3L
                    voice.f2BandL = 2.0 * f2v1L - voice.f2BandL
                    voice.f2LowL = 2.0 * f2v2L - voice.f2LowL

                    let f2v3R = srcR - voice.f2LowR
                    let f2v1R = a21 * voice.f2BandR + a22 * f2v3R
                    let f2v2R = voice.f2LowR + a22 * voice.f2BandR + a23 * f2v3R
                    voice.f2BandR = 2.0 * f2v1R - voice.f2BandR
                    voice.f2LowR = 2.0 * f2v2R - voice.f2LowR

                    let vocalL = sinL * 0.20 + f1v1L * 0.72 + f2v1L * 0.44
                    let vocalR = sinR * 0.20 + f1v1R * 0.72 + f2v1R * 0.44
                    let fm = voice.formantMix
                    sigL = sigL * (1.0 - fm) + vocalL * fm
                    sigR = sigR * (1.0 - fm) + vocalR * fm
                }

                var amp = voice.envLevel
                if hasTremolo {
                    voice.tremoloPhase += tremoloStep
                    if voice.tremoloPhase >= twoPi { voice.tremoloPhase -= twoPi }
                    amp *= 1.0 - voice.tremoloDepth * (0.5 - 0.5 * sin(voice.tremoloPhase))
                }

                // Smooth independent volume & stereo pan transitions to avoid zipper noise.
                if voice.volume != voice.targetVolume {
                    voice.volume += (voice.targetVolume - voice.volume) * voice.volumeGlideCoeff
                    if abs(voice.volume - voice.targetVolume) < 0.0002 {
                        voice.volume = voice.targetVolume
                    }
                }
                voice.panCos += (voice.targetPanCos - voice.panCos) * panAlpha
                voice.panSin += (voice.targetPanSin - voice.panSin) * panAlpha

                let gainL = voice.panCos * voice.volume
                let gainR = voice.panSin * voice.volume

                leftPtr[i] += Float(sigL * amp) * gainL
                rightPtr[i] += Float(sigR * amp) * gainR
                i += 1
            }

            if !alive {
                voice.voiceID = 0
            }
            synthVoices[v] = voice
        }

        return anyActive
    }

    // MARK: - Command application (audio thread)

    private func applySynthCommand(_ command: FreeAudioSynthCommand) {
        switch command.kind {
        case .none:
            return
        case .noteOn:
            if command.timbre.physicalString {
                activateStringVoice(command)
            } else {
                activateSynthVoice(command)
            }
        case .noteOff:
            for i in 0..<Self.maxSynthVoices where synthVoices[i].voiceID == command.voiceID {
                synthVoices[i].autoReleaseFrames = -1
                synthVoices[i].stage = .release
            }
        case .setPitch:
            let coeff = command.glideSeconds > 0.001
                ? (1.0 - exp(-1.0 / ((command.glideSeconds / 3.0) * sampleRate)))
                : 1.0
            for i in 0..<Self.maxSynthVoices where synthVoices[i].voiceID == command.voiceID {
                synthVoices[i].targetFrequency = command.frequency
                synthVoices[i].glideCoeff = coeff
            }
        case .setPan:
            let angle = (command.pan + 1.0) * (Float.pi * 0.25)
            let cosA = cos(angle)
            let sinA = sin(angle)
            for i in 0..<Self.maxSynthVoices where synthVoices[i].voiceID == command.voiceID {
                synthVoices[i].targetPanCos = cosA
                synthVoices[i].targetPanSin = sinA
            }
        case .setVolume:
            let coeff = command.glideSeconds > 0.001
                ? Float(1.0 - exp(-1.0 / ((command.glideSeconds / 3.0) * sampleRate)))
                : 1.0
            let clamped = max(0, command.volume)
            for i in 0..<Self.maxSynthVoices where synthVoices[i].voiceID == command.voiceID {
                synthVoices[i].targetVolume = clamped
                synthVoices[i].volumeGlideCoeff = coeff
            }
        case .setBrightness:
            let coeff = command.glideSeconds > 0.001
                ? (1.0 - exp(-1.0 / ((command.glideSeconds / 3.0) * sampleRate)))
                : 1.0
            let clamped = min(max(command.brightness, 0.05), 1.0)
            for i in 0..<Self.maxSynthVoices where synthVoices[i].voiceID == command.voiceID {
                synthVoices[i].targetBrightness = clamped
                synthVoices[i].brightnessGlideCoeff = coeff
            }
        case .setAmbience:
            ambienceLevel = min(max(command.volume, 0), 1)
            if ambienceLevel <= 0.001 {
                clearDelayBus()
            }
        case .setHallReverb:
            hallReverbLevel = min(max(command.volume, 0), 1)
        case .setBedReverb:
            bedReverbLevel = min(max(command.volume, 0), 1)
        case .setBedVolume:
            targetBedGain = min(max(command.volume, 0), 1)
            if command.glideSeconds > 0.001 {
                bedGainGlideCoeff = Float(1.0 - exp(-1.0 / ((command.glideSeconds / 3.0) * sampleRate)))
            } else {
                bedGain = targetBedGain
                bedGainGlideCoeff = 1.0
            }
        case .releaseAll:
            for i in 0..<Self.maxSynthVoices where synthVoices[i].voiceID != 0 {
                synthVoices[i].autoReleaseFrames = -1
                synthVoices[i].stage = .release
            }
        case .releaseBedVoices:
            for i in Self.sfxSynthVoiceCount..<Self.maxSynthVoices where synthVoices[i].voiceID != 0 {
                synthVoices[i].autoReleaseFrames = -1
                synthVoices[i].stage = .release
            }
        }
    }

    private func activateSynthVoice(_ command: FreeAudioSynthCommand) {
        voiceAgeCounter &+= 1

        // Isolated voice pools: `.sfx` owns 0..<18, `.bed` owns 18..<36 so long background tails
        // can never steal foreground gameplay voices (and vice versa).
        let poolRange: Range<Int> = command.bus == .bed
            ? Self.sfxSynthVoiceCount..<Self.maxSynthVoices
            : 0..<Self.sfxSynthVoiceCount

        // Prefer a free slot; next steal the quietest voice already in release; else steal oldest.
        var target = -1
        var quietestReleaseIndex = -1
        var quietestReleaseLevel = Double.greatestFiniteMagnitude
        var oldestIndex = poolRange.lowerBound
        var oldestAge = UInt64.max

        for i in poolRange {
            if synthVoices[i].voiceID == 0 {
                target = i
                break
            }
            if synthVoices[i].stage == .release, synthVoices[i].envLevel < quietestReleaseLevel {
                quietestReleaseLevel = synthVoices[i].envLevel
                quietestReleaseIndex = i
            }
            if synthVoices[i].age < oldestAge {
                oldestAge = synthVoices[i].age
                oldestIndex = i
            }
        }

        if target < 0 {
            target = quietestReleaseIndex >= 0 ? quietestReleaseIndex : oldestIndex
        }

        let sr = sampleRate
        let env = command.envelope
        let timbre = command.timbre
        let angle = (command.pan + 1.0) * (Float.pi * 0.25)
        let panCos = cos(angle)
        let panSin = sin(angle)

        let attackStep = 1.0 / max(1.0, env.attack * sr)
        // Reach ~95% of decay in `env.decay` seconds; reach -40 dB in `env.release` seconds.
        let decayTau = max(env.decay, 0.005) / 3.0
        let releaseTau = max(env.release, 0.01) / 4.6

        let h2Tau = max(timbre.harmonicDecay, 0.02)
        let h3Tau = max(timbre.harmonicDecay * 0.55, 0.015)
        let h4Tau = max(timbre.harmonicDecay * 0.28, 0.010)

        var voice = FreeAudioActiveSynthVoice()
        voice.voiceID = command.voiceID
        voice.age = voiceAgeCounter
        voice.delayFrames = command.delayFrames
        voice.autoReleaseFrames = command.autoReleaseFrames
        voice.frequency = command.frequency
        voice.targetFrequency = command.frequency
        voice.glideCoeff = 1.0
        voice.volume = command.volume
        voice.targetVolume = command.volume
        voice.volumeGlideCoeff = 1.0
        voice.panCos = panCos
        voice.panSin = panSin
        voice.targetPanCos = panCos
        voice.targetPanSin = panSin
        voice.subWeight = timbre.subOctave
        voice.sawMix = timbre.sawMix
        voice.brightness = timbre.brightness
        voice.targetBrightness = timbre.brightness
        voice.brightnessGlideCoeff = 1.0
        voice.filterResonance = timbre.filterResonance
        voice.filterEnvAmount = timbre.filterEnvAmount
        voice.filterEnv = 1.0
        voice.filterEnvDecayMul = exp(-1.0 / (max(timbre.filterEnvDecay, 0.02) * sr))
        voice.vibratoRate = timbre.vibratoRate
        voice.vibratoDepth = timbre.vibratoDepth
        voice.vibratoRamp = 0
        voice.vibratoRampStep = 1.0 / max(1.0, 0.32 * sr)
        voice.breathNoise = timbre.breathNoise
        voice.hammerNoise = timbre.hammerNoise
        voice.hammerEnv = 1.0
        voice.hammerDecayMul = exp(-1.0 / (0.014 * sr))
        let b = timbre.stringStiffness
        if b > 1e-7 {
            voice.h2Ratio = 2.0 * sqrt(1.0 + b * 4.0)
            voice.h3Ratio = 3.0 * sqrt(1.0 + b * 9.0)
            let r4 = timbre.inharmonicRatio
            voice.h4Ratio = r4 * sqrt(1.0 + b * r4 * r4)
        } else {
            voice.h2Ratio = 2.0
            voice.h3Ratio = 3.0
            voice.h4Ratio = timbre.inharmonicRatio
        }
        voice.formantMix = timbre.formantMix
        voice.noiseState = 0x9E37_79B9_7F4A_7C15 ^ (command.voiceID &* 0xBF58_476D_1CE4_E5B9)
        voice.h2Weight = timbre.harmonic2
        voice.h3Weight = timbre.harmonic3
        voice.h4Weight = timbre.harmonic4
        voice.h2DecayMul = exp(-1.0 / (h2Tau * sr))
        voice.h3DecayMul = exp(-1.0 / (h3Tau * sr))
        voice.h4DecayMul = exp(-1.0 / (h4Tau * sr))
        voice.inharmonicRatio = timbre.inharmonicRatio
        voice.detune = timbre.detune
        voice.bendAmount = timbre.attackPitchBend
        voice.bendDecayMul = exp(-1.0 / (0.012 * sr))
        voice.tremoloRate = timbre.tremoloRate
        voice.tremoloDepth = timbre.tremoloDepth
        voice.stage = .attack
        voice.envLevel = 0
        voice.attackStep = attackStep
        voice.decayMul = exp(-1.0 / (decayTau * sr))
        voice.sustainLevel = env.sustainLevel
        voice.releaseMul = exp(-1.0 / (releaseTau * sr))

        synthVoices[target] = voice
    }

    // MARK: - PCM helpers

    private func allocateDescriptor(for buffer: FreeAudioClipBuffer) -> FreeAudioClipDescriptor {
        let count = buffer.left.count
        guard count > 0 else { return FreeAudioClipDescriptor() }

        let rawL = UnsafeMutableBufferPointer<Float>.allocate(capacity: count)
        _ = rawL.initialize(from: buffer.left)
        ownedBuffers.append(rawL)

        if let right = buffer.right, right.count == count {
            let rawR = UnsafeMutableBufferPointer<Float>.allocate(capacity: count)
            _ = rawR.initialize(from: right)
            ownedBuffers.append(rawR)
            return FreeAudioClipDescriptor(
                samplesL: UnsafePointer(rawL.baseAddress!),
                samplesR: UnsafePointer(rawR.baseAddress!),
                count: count,
                isMono: false
            )
        }

        let ptr = UnsafePointer(rawL.baseAddress!)
        return FreeAudioClipDescriptor(samplesL: ptr, samplesR: ptr, count: count, isMono: true)
    }

    private func activateClip(_ command: FreeAudioVoiceCommand) {
        guard command.clipIndex >= 0, command.clipIndex < Self.maxClips else { return }
        voiceAgeCounter &+= 1

        var target = 0
        var oldestAge = UInt64.max
        for i in 0..<Self.maxVoices {
            if voices[i].clipIndex < 0 {
                target = i
                break
            }
            if voices[i].age < oldestAge {
                oldestAge = voices[i].age
                target = i
            }
        }

        voices[target] = FreeAudioActiveVoice(
            clipIndex: command.clipIndex,
            position: 0,
            rate: command.rate,
            delayFrames: command.delayFrames,
            gainL: command.gainL,
            gainR: command.gainR,
            age: voiceAgeCounter
        )
    }

    // MARK: - Warm stereo cross-delay ambience

    private func clearDelayBus() {
        for i in delayBufferL.indices {
            delayBufferL[i] = 0
            delayBufferR[i] = 0
        }
        delayWriteIndex = 0
        delayHpStateL = 0
        delayHpStateR = 0
        delayLpStateL = 0
        delayLpStateR = 0
        delayActiveFrames = 0
    }

    private func applyStereoAmbience(
        frameCount: Int,
        leftPtr: UnsafeMutablePointer<Float>,
        rightPtr: UnsafeMutablePointer<Float>,
        dryActive: Bool
    ) -> Bool {
        let bufLen = delayBufferL.count
        guard bufLen > 0 else { return false }

        let level = ambienceLevel
        let wetGain = level * 0.36
        let feedback = 0.24 + level * 0.28
        let hpAlpha = delayHpAlpha
        let lpAlpha = delayLpAlpha

        if dryActive && level > 0.001 {
            // Keep ambience awake long enough for the tail to ring down naturally.
            delayActiveFrames = max(delayActiveFrames, Int(sampleRate * 2.5))
        }

        var writeIdx = delayWriteIndex
        var hpL = delayHpStateL
        var hpR = delayHpStateR
        var lpL = delayLpStateL
        var lpR = delayLpStateR
        var producedWet = false

        for i in 0..<frameCount {
            var readL = writeIdx - delayTapL
            if readL < 0 { readL += bufLen }
            var readR = writeIdx - delayTapR
            if readR < 0 { readR += bufLen }

            var earlyLIdx = writeIdx - delayEarlyL
            if earlyLIdx < 0 { earlyLIdx += bufLen }
            var earlyRIdx = writeIdx - delayEarlyR
            if earlyRIdx < 0 { earlyRIdx += bufLen }

            let delayedL = delayBufferL[readL]
            let delayedR = delayBufferR[readR]
            let earlyL = delayBufferL[earlyLIdx]
            let earlyR = delayBufferR[earlyRIdx]

            let inL = leftPtr[i]
            let inR = rightPtr[i]

            // High-pass the send above ~190 Hz so kicks and sub-bass remain tight and focused.
            hpL += (inL - hpL) * hpAlpha
            hpR += (inR - hpR) * hpAlpha
            let sendL = (inL - hpL) * (level > 0.001 ? 1.0 : 0.0)
            let sendR = (inR - hpR) * (level > 0.001 ? 1.0 : 0.0)

            // Warm low-passed cross-feedback with subtle early-reflection diffusion & saturation guard.
            var fbL = sendL + delayedR * feedback + earlyR * 0.14
            var fbR = sendR + delayedL * feedback + earlyL * 0.14
            if abs(fbL) > 1.2 { fbL = tanh(fbL) }
            if abs(fbR) > 1.2 { fbR = tanh(fbR) }
            lpL += (fbL - lpL) * lpAlpha
            lpR += (fbR - lpR) * lpAlpha
            if !lpL.isFinite { lpL = 0 }
            if !lpR.isFinite { lpR = 0 }

            delayBufferL[writeIdx] = lpL
            delayBufferR[writeIdx] = lpR

            let wetL = delayedL * 0.78 + earlyR * 0.32
            let wetR = delayedR * 0.78 + earlyL * 0.32

            if abs(wetL) > 1e-6 || abs(wetR) > 1e-6 {
                leftPtr[i] = inL + wetL * wetGain
                rightPtr[i] = inR + wetR * wetGain
                producedWet = true
            }

            writeIdx += 1
            if writeIdx >= bufLen { writeIdx = 0 }
        }

        delayWriteIndex = writeIdx
        delayHpStateL = hpL
        delayHpStateR = hpR
        delayLpStateL = lpL
        delayLpStateR = lpR

        if !dryActive {
            delayActiveFrames = max(0, delayActiveFrames - frameCount)
        }
        return producedWet
    }

    // MARK: - Karplus–Strong physical plucked string synthesis

    private func activateStringVoice(_ command: FreeAudioSynthCommand) {
        voiceAgeCounter &+= 1

        var target = -1
        var oldestIndex = 0
        var oldestAge = UInt64.max
        for i in 0..<Self.maxStringVoices {
            if !stringVoices[i].active {
                target = i
                break
            }
            if stringVoices[i].age < oldestAge {
                oldestAge = stringVoices[i].age
                oldestIndex = i
            }
        }
        if target < 0 { target = oldestIndex }

        let sr = sampleRate
        let brightness = min(max(command.timbre.brightness, 0.08), 1.0)
        // Warm acoustic nylon/wood loop damping: higher damping keeps upper harshness mellow.
        let damping = Float(0.50 - 0.24 * brightness)
        let rawPeriod = sr / max(command.frequency, 48.0)
        // Compensate for the ~`damping`-sample phase delay of the 1-pole loop filter for exact tuning.
        let delayLength = min(max(rawPeriod - Double(damping), 8.0), Double(Self.stringBufferSize - 4))

        let sustainSeconds = min(max(command.envelope.release + 0.7, 1.0), 4.2)
        let cyclesToDecay = max(12.0, (sustainSeconds * sr) / delayLength)
        let feedbackGain = Float(min(max(pow(0.002, 1.0 / cyclesToDecay), 0.968), 0.9978))

        let angle = (command.pan + 1.0) * (Float.pi * 0.25)
        let gainL = cos(angle) * command.volume * 0.92
        let gainR = sin(angle) * command.volume * 0.92

        let offset = target * Self.stringBufferSize
        let mask = Self.stringBufferSize - 1
        let fillCount = min(Self.stringBufferSize, Int(ceil(delayLength)) + 3)

        for i in 0..<Self.stringBufferSize {
            stringBuffers[offset + i] = 0
        }

        // Three-stage warm low-pass noise excitation eliminates harsh metallic pick scratch
        // and models a soft thumb/finger pluck across mellow nylon strings.
        let lpAlpha = Float(0.09 + 0.28 * brightness)
        var lp1: Float = 0
        var lp2: Float = 0
        var lp3: Float = 0
        var sum: Float = 0
        for i in 0..<fillCount {
            stringRngState = stringRngState &* 6364136223846793005 &+ 1
            let white = Float(Int64(bitPattern: stringRngState) >> 33) / Float(Int32.max)
            lp1 += (white - lp1) * lpAlpha
            lp2 += (lp1 - lp2) * lpAlpha
            lp3 += (lp2 - lp3) * lpAlpha
            // Soft attack taper across the first quarter of the period avoids click transients.
            let p = Float(i) / Float(max(fillCount - 1, 1))
            let win: Float = p < 0.25 ? (0.5 - 0.5 * cos(p * 4.0 * .pi)) : 1.0
            let sample = lp3 * win
            stringBuffers[offset + i] = sample
            sum += sample
        }

        // Remove DC bias, apply a warm 22% pluck-position comb notch, and normalize peak gently.
        let mean = sum / Float(max(fillCount, 1))
        let pickDelay = max(2, Int((delayLength * 0.22).rounded()))
        var peak: Float = 0.0001
        for i in stride(from: fillCount - 1, through: 0, by: -1) {
            let centered = stringBuffers[offset + i] - mean
            let prev = i >= pickDelay ? (stringBuffers[offset + i - pickDelay] - mean) : 0
            let v = centered - prev * 0.48
            stringBuffers[offset + i] = v
            peak = max(peak, abs(v))
        }
        let normScale = min(1.8, 0.78 / peak)
        for i in 0..<fillCount {
            stringBuffers[offset + i] *= normScale
        }

        let totalFrames = Int((sustainSeconds + 0.35) * sr)
        stringVoices[target] = FreeAudioStringVoice(
            active: true,
            age: voiceAgeCounter,
            delayFrames: command.delayFrames,
            remainingFrames: totalFrames,
            writeIndex: fillCount & mask,
            delayLength: delayLength,
            damping: damping,
            feedbackGain: feedbackGain,
            prevSample: stringBuffers[offset + ((fillCount - 1) & mask)],
            bodyLp: 0,
            gainL: gainL,
            gainR: gainR
        )
    }

    private func renderStringVoices(
        frameCount: Int,
        leftPtr: UnsafeMutablePointer<Float>,
        rightPtr: UnsafeMutablePointer<Float>
    ) -> Bool {
        var anyActive = false
        let mask = Self.stringBufferSize - 1

        for v in 0..<Self.maxStringVoices {
            guard stringVoices[v].active else { continue }

            var outStart = 0
            if stringVoices[v].delayFrames > 0 {
                if stringVoices[v].delayFrames >= frameCount {
                    stringVoices[v].delayFrames -= frameCount
                    continue
                }
                outStart = stringVoices[v].delayFrames
                stringVoices[v].delayFrames = 0
            }

            anyActive = true
            var voice = stringVoices[v]
            let offset = v * Self.stringBufferSize
            let delayInt = Int(voice.delayLength)
            let delayFrac = Float(voice.delayLength - Double(delayInt))
            let damp = voice.damping
            let oneMinusDamp: Float = 1.0 - damp
            let fb = voice.feedbackGain
            let gainL = voice.gainL
            let gainR = voice.gainR

            var i = outStart
            while i < frameCount {
                if voice.remainingFrames <= 0 {
                    voice.active = false
                    break
                }

                let readA = (voice.writeIndex - delayInt) & mask
                let readB = (readA - 1) & mask
                let sA = stringBuffers[offset + readA]
                let sB = stringBuffers[offset + readB]
                let sample = sA + (sB - sA) * delayFrac

                // 1-pole loop damping filter + decay feedback.
                let filtered = (sample * oneMinusDamp + voice.prevSample * damp) * fb
                voice.prevSample = sample
                stringBuffers[offset + voice.writeIndex] = filtered.isFinite ? filtered : 0
                voice.writeIndex = (voice.writeIndex + 1) & mask

                // Warm ribbon-mic acoustic body smoothing (rolls off brittle upper transients).
                voice.bodyLp += (sample - voice.bodyLp) * 0.24
                var out = voice.bodyLp * 0.82 + sample * 0.22
                if voice.remainingFrames < 400 {
                    out *= Float(voice.remainingFrames) / 400.0
                }
                voice.remainingFrames -= 1

                leftPtr[i] += out * gainL
                rightPtr[i] += out * gainR
                i += 1
            }

            stringVoices[v] = voice
        }

        return anyActive
    }
}
