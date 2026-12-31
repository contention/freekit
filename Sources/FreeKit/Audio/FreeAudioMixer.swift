//  FreeAudioMixer.swift
//  Lock-free real-time 32-voice PCM mixer backing `FreeAudio`.
//
//  Renders pre-synthesized mono and stereo clips directly inside a single
//  `AVAudioSourceNode` render callback with zero audio-thread heap allocations,
//  zero ARC retains/releases, and non-blocking command draining via
//  `OSAllocatedUnfairLock.withLockIfAvailable`.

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

/// Trigger command enqueued by the main thread and drained on the audio render thread.
struct FreeAudioVoiceCommand {
    var clipIndex: Int = -1
    var gainL: Float = 0
    var gainR: Float = 0
    var rate: Float = 1
    var delayFrames: Int = 0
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
    static let clipPublicationCapacity = 160

    var commands = [FreeAudioVoiceCommand](repeating: FreeAudioVoiceCommand(), count: commandCapacity)
    var commandCount = 0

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

    mutating func publishClip(index: Int, descriptor: FreeAudioClipDescriptor) -> Bool {
        guard newClipCount < Self.clipPublicationCapacity else { return false }
        newClips[newClipCount] = FreeAudioPendingClip(index: index, descriptor: descriptor)
        newClipCount += 1
        return true
    }

    mutating func clearAll() {
        commandCount = 0
        shouldClear = true
    }
}

/// Real-time audio mixer state owned by a single `AVAudioSourceNode`.
///
/// - Main thread allocates immutable unmanaged PCM buffers, publishes their descriptors
///   under an unfair lock (~20 ns), and pushes tiny `FreeAudioVoiceCommand` structs.
/// - Audio thread uses `withLockIfAvailable` so it **never** blocks on the main thread,
///   drains newly published clip descriptors before staged voice commands, and mixes up
///   to 32 simultaneous voices with zero heap allocations.
/// - Owned PCM buffers remain alive for the entire lifetime of `FreeAudioMixerState` and
///   are freed in `deinit` only after `AVAudioEngine` has stopped and detached the node.
final class FreeAudioMixerState: @unchecked Sendable {
    static let maxVoices = 32
    static let maxClips = 512

    private let pending = OSAllocatedUnfairLock(initialState: FreeAudioPendingState())

    // Main-thread-owned memory backing published clip descriptors (freed in `deinit`).
    private var ownedBuffers: [UnsafeMutableBufferPointer<Float>] = []
    private var nextClipIndex = 0

    // Audio-thread-only state (never touched outside `render` after `init`).
    private var audioClips = [FreeAudioClipDescriptor](repeating: FreeAudioClipDescriptor(), count: maxClips)
    private var voices = [FreeAudioActiveVoice](repeating: FreeAudioActiveVoice(), count: maxVoices)
    private var stagedCommands = [FreeAudioVoiceCommand](
        repeating: FreeAudioVoiceCommand(),
        count: FreeAudioPendingState.commandCapacity
    )
    private var voiceAgeCounter: UInt64 = 0

    init(initialClips: [FreeAudioClipBuffer] = []) {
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

    /// Allocates and publishes a new clip while the mixer is live. Returns its clip index,
    /// or `nil` if the fixed clip table or publication queue is full.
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

    /// Allocates and publishes a batch of clips in a single lock acquisition (used for
    /// lazy initialization of the physics impact bank).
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

    func clearAll() {
        pending.withLock { $0.clearAll() }
    }

    // MARK: - Real-time render callback (audio thread)

    func render(frameCount: Int, into audioBufferList: UnsafeMutablePointer<AudioBufferList>) {
        // Non-blocking drain: clip descriptors are always installed before voice commands
        // that may reference them.
        let drained: (shouldClear: Bool, commandCount: Int) = pending.withLockIfAvailable { state in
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

            let count = state.commandCount
            for i in 0..<count {
                stagedCommands[i] = state.commands[i]
            }
            state.commandCount = 0
            return (clear, count)
        } ?? (false, 0)

        if drained.shouldClear {
            for i in 0..<Self.maxVoices {
                voices[i].clipIndex = -1
            }
        }

        for i in 0..<drained.commandCount {
            activate(stagedCommands[i])
        }

        let buffers = UnsafeMutableAudioBufferListPointer(audioBufferList)
        guard buffers.count >= 2,
              let leftPtr = buffers[0].mData?.assumingMemoryBound(to: Float.self),
              let rightPtr = buffers[1].mData?.assumingMemoryBound(to: Float.self)
        else { return }

        leftPtr.initialize(repeating: 0, count: frameCount)
        rightPtr.initialize(repeating: 0, count: frameCount)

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

    // MARK: - Helpers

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

    private func activate(_ command: FreeAudioVoiceCommand) {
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
