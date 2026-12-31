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

/// Trigger/modulation command for a real-time polyphonic synth voice.
struct FreeAudioSynthCommand {
    enum Kind: UInt8 {
        case none
        case noteOn
        case noteOff
        case setPitch
        case setPan
        case releaseAll
    }

    var kind: Kind = .none
    var voiceID: UInt64 = 0
    var frequency: Double = 440
    var volume: Float = 0
    var pan: Float = 0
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
    var gainL: Float = 0
    var gainR: Float = 0
    var targetGainL: Float = 0
    var targetGainR: Float = 0

    var phaseL: Double = 0
    var phaseR: Double = 0
    var phase2: Double = 0
    var phase3: Double = 0
    var phase4: Double = 0
    var tremoloPhase: Double = 0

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
    static let maxSynthVoices = 20
    static let maxClips = 512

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
    private var stagedCommands = [FreeAudioVoiceCommand](
        repeating: FreeAudioVoiceCommand(),
        count: FreeAudioPendingState.commandCapacity
    )
    private var stagedSynthCommands = [FreeAudioSynthCommand](
        repeating: FreeAudioSynthCommand(),
        count: FreeAudioPendingState.synthCommandCapacity
    )
    private var voiceAgeCounter: UInt64 = 0

    init(initialClips: [FreeAudioClipBuffer] = [], sampleRate: Double = 48_000) {
        self.sampleRate = sampleRate > 0 ? sampleRate : 48_000
        self.twoPiOverSR = (2.0 * .pi) / self.sampleRate
        self.panSmoothing = Float(1.0 - exp(-1.0 / (0.008 * self.sampleRate)))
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

        var anyActive = renderClipVoices(frameCount: frameCount, leftPtr: leftPtr, rightPtr: rightPtr)
        if renderSynthVoices(frameCount: frameCount, leftPtr: leftPtr, rightPtr: rightPtr) {
            anyActive = true
        }

        // Gentle soft-clip guard when many voices overlap simultaneously.
        if anyActive {
            for i in 0..<frameCount {
                let l = leftPtr[i]
                let r = rightPtr[i]
                if l > 0.85 || l < -0.85 { leftPtr[i] = tanh(l) }
                if r > 0.85 || r < -0.85 { rightPtr[i] = tanh(r) }
            }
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
        frameCount: Int,
        leftPtr: UnsafeMutablePointer<Float>,
        rightPtr: UnsafeMutablePointer<Float>
    ) -> Bool {
        var anyActive = false
        let twoPi = 2.0 * .pi
        let twoPiOverSR = self.twoPiOverSR
        let panAlpha = self.panSmoothing

        for v in 0..<Self.maxSynthVoices {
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
            let hasH2 = voice.h2Weight > 1e-4
            let hasH3 = voice.h3Weight > 1e-4
            let hasH4 = voice.h4Weight > 1e-4
            let hasTremolo = voice.tremoloRate > 0 && voice.tremoloDepth > 1e-4
            let tremoloStep = voice.tremoloRate * twoPiOverSR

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

                // Smooth pitch glide & attack hammer settle.
                if voice.frequency != voice.targetFrequency {
                    voice.frequency += (voice.targetFrequency - voice.frequency) * voice.glideCoeff
                    if abs(voice.frequency - voice.targetFrequency) < 0.01 {
                        voice.frequency = voice.targetFrequency
                    }
                }
                let f: Double
                if voice.bendAmount > 0 && voice.bendEnv > 1e-4 {
                    f = voice.frequency * (1.0 + voice.bendAmount * voice.bendEnv)
                    voice.bendEnv *= voice.bendDecayMul
                } else {
                    f = voice.frequency
                }

                let step = f * twoPiOverSR
                voice.phaseL += step * (1.0 + voice.detune)
                voice.phaseR += step * (1.0 - voice.detune)
                if voice.phaseL >= twoPi { voice.phaseL -= twoPi }
                if voice.phaseR >= twoPi { voice.phaseR -= twoPi }

                var overtones = 0.0
                if hasH2 && voice.h2Env > 1e-4 {
                    voice.phase2 += step * 2.0
                    if voice.phase2 >= twoPi { voice.phase2 -= twoPi }
                    overtones += sin(voice.phase2) * voice.h2Weight * voice.h2Env
                    voice.h2Env *= voice.h2DecayMul
                }
                if hasH3 && voice.h3Env > 1e-4 {
                    voice.phase3 += step * 3.0
                    if voice.phase3 >= twoPi { voice.phase3 -= twoPi }
                    overtones += sin(voice.phase3) * voice.h3Weight * voice.h3Env
                    voice.h3Env *= voice.h3DecayMul
                }
                if hasH4 && voice.h4Env > 1e-4 {
                    voice.phase4 += step * voice.inharmonicRatio
                    if voice.phase4 >= twoPi { voice.phase4 -= twoPi }
                    overtones += sin(voice.phase4) * voice.h4Weight * voice.h4Env
                    voice.h4Env *= voice.h4DecayMul
                }

                var amp = voice.envLevel
                if hasTremolo {
                    voice.tremoloPhase += tremoloStep
                    if voice.tremoloPhase >= twoPi { voice.tremoloPhase -= twoPi }
                    amp *= 1.0 - voice.tremoloDepth * (0.5 - 0.5 * sin(voice.tremoloPhase))
                }

                let rawL = (sin(voice.phaseL) * 0.68 + overtones) * amp
                let rawR = (sin(voice.phaseR) * 0.68 + overtones) * amp

                // Smooth stereo pan transitions to avoid zipper noise.
                voice.gainL += (voice.targetGainL - voice.gainL) * panAlpha
                voice.gainR += (voice.targetGainR - voice.gainR) * panAlpha

                leftPtr[i] += Float(rawL) * voice.gainL
                rightPtr[i] += Float(rawR) * voice.gainR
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
            activateSynthVoice(command)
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
                synthVoices[i].targetGainL = cosA * synthVoices[i].volume
                synthVoices[i].targetGainR = sinA * synthVoices[i].volume
            }
        case .releaseAll:
            for i in 0..<Self.maxSynthVoices where synthVoices[i].voiceID != 0 {
                synthVoices[i].autoReleaseFrames = -1
                synthVoices[i].stage = .release
            }
        }
    }

    private func activateSynthVoice(_ command: FreeAudioSynthCommand) {
        voiceAgeCounter &+= 1

        // Prefer a free slot; next steal the quietest voice already in release; else steal oldest.
        var target = -1
        var quietestReleaseIndex = -1
        var quietestReleaseLevel = Double.greatestFiniteMagnitude
        var oldestIndex = 0
        var oldestAge = UInt64.max

        for i in 0..<Self.maxSynthVoices {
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
        let gainL = cos(angle) * command.volume
        let gainR = sin(angle) * command.volume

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
        voice.gainL = gainL
        voice.gainR = gainR
        voice.targetGainL = gainL
        voice.targetGainR = gainR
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
}
