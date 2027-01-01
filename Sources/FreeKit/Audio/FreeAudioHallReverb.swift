//  FreeAudioHallReverb.swift
//  Lock-free, zero-allocation stereo concert-hall diffuser for `FreeAudioMixerState`.
//
//  Combines a 16 ms stereo pre-delay, 160 Hz high-pass send filter, 4 parallel damped
//  Schroeder/Freeverb comb resonators per channel (with stereo-decorrelated prime lengths),
//  and 2 series allpass diffusers per channel so sustained felt-piano and ambient pads
//  bloom into a smooth, velvety hall tail without discrete ping-pong echoes.

import Foundation

struct FreeAudioHallReverb {
    private struct CombFilter {
        var buffer: [Float]
        var index: Int = 0
        var filterStore: Float = 0

        init(length: Int) {
            self.buffer = [Float](repeating: 0, count: max(16, length))
        }

        mutating func clear() {
            for i in buffer.indices { buffer[i] = 0 }
            index = 0
            filterStore = 0
        }

        @inline(__always)
        mutating func process(_ input: Float, feedback: Float, damp1: Float, damp2: Float) -> Float {
            let output = buffer[index]
            filterStore = output * damp2 + filterStore * damp1
            var next = input + filterStore * feedback
            if !next.isFinite { next = 0; filterStore = 0 }
            buffer[index] = next
            index += 1
            if index >= buffer.count { index = 0 }
            return output
        }
    }

    private struct AllpassFilter {
        var buffer: [Float]
        var index: Int = 0

        init(length: Int) {
            self.buffer = [Float](repeating: 0, count: max(8, length))
        }

        mutating func clear() {
            for i in buffer.indices { buffer[i] = 0 }
            index = 0
        }

        @inline(__always)
        mutating func process(_ input: Float) -> Float {
            let bufOut = buffer[index]
            var next = input + bufOut * 0.5
            if !next.isFinite { next = 0 }
            buffer[index] = next
            index += 1
            if index >= buffer.count { index = 0 }
            return bufOut - input
        }
    }

    private var preDelayL: [Float]
    private var preDelayR: [Float]
    private var preDelayIndex = 0
    private var hpStateL: Float = 0
    private var hpStateR: Float = 0
    private let hpAlpha: Float

    private var combL0: CombFilter
    private var combL1: CombFilter
    private var combL2: CombFilter
    private var combL3: CombFilter
    private var combR0: CombFilter
    private var combR1: CombFilter
    private var combR2: CombFilter
    private var combR3: CombFilter

    private var apL0: AllpassFilter
    private var apL1: AllpassFilter
    private var apR0: AllpassFilter
    private var apR1: AllpassFilter

    private var tailFramesRemaining = 0
    private let tailHoldFrames: Int

    init(sampleRate: Double) {
        let sr = sampleRate > 0 ? sampleRate : 48_000
        let scale = sr / 44_100.0
        let spread = max(12, Int((23.0 * scale).rounded()))

        let preLen = max(32, Int((0.016 * sr).rounded()))
        self.preDelayL = [Float](repeating: 0, count: preLen)
        self.preDelayR = [Float](repeating: 0, count: preLen)
        self.hpAlpha = Float(1.0 - exp(-2.0 * .pi * 160.0 / sr))
        self.tailHoldFrames = Int((4.6 * sr).rounded())

        // Classic Freeverb-derived prime comb lengths scaled to hardware sample rate.
        let c0 = Int((1116.0 * scale).rounded())
        let c1 = Int((1277.0 * scale).rounded())
        let c2 = Int((1422.0 * scale).rounded())
        let c3 = Int((1617.0 * scale).rounded())
        self.combL0 = CombFilter(length: c0)
        self.combL1 = CombFilter(length: c1)
        self.combL2 = CombFilter(length: c2)
        self.combL3 = CombFilter(length: c3)
        self.combR0 = CombFilter(length: c0 + spread)
        self.combR1 = CombFilter(length: c1 + spread)
        self.combR2 = CombFilter(length: c2 + spread)
        self.combR3 = CombFilter(length: c3 + spread)

        let a0 = Int((556.0 * scale).rounded())
        let a1 = Int((341.0 * scale).rounded())
        self.apL0 = AllpassFilter(length: a0)
        self.apL1 = AllpassFilter(length: a1)
        self.apR0 = AllpassFilter(length: a0 + spread)
        self.apR1 = AllpassFilter(length: a1 + spread)
    }

    var isTailActive: Bool { tailFramesRemaining > 0 }

    mutating func clear() {
        for i in preDelayL.indices {
            preDelayL[i] = 0
            preDelayR[i] = 0
        }
        preDelayIndex = 0
        hpStateL = 0
        hpStateR = 0
        combL0.clear(); combL1.clear(); combL2.clear(); combL3.clear()
        combR0.clear(); combR1.clear(); combR2.clear(); combR3.clear()
        apL0.clear(); apL1.clear()
        apR0.clear(); apR1.clear()
        tailFramesRemaining = 0
    }

    /// Processes stereo reverb send buffers (`sendL`, `sendR`) and adds the velvety hall
    /// return directly into `outL`, `outR` for `frameCount` frames.
    mutating func processAndMix(
        frameCount: Int,
        sendL: UnsafePointer<Float>,
        sendR: UnsafePointer<Float>,
        outL: UnsafeMutablePointer<Float>,
        outR: UnsafeMutablePointer<Float>,
        sendActive: Bool
    ) -> Bool {
        if sendActive {
            tailFramesRemaining = tailHoldFrames
        } else if tailFramesRemaining <= 0 {
            return false
        }

        // Warm ~3.8s concert hall room size with smooth high-frequency damping.
        let feedback: Float = 0.855
        let damp1: Float = 0.36
        let damp2: Float = 1.0 - damp1
        let wetScale: Float = 0.24
        let preLen = preDelayL.count
        let hpAlpha = self.hpAlpha
        var produced = false

        for i in 0..<frameCount {
            let rawL = sendL[i]
            let rawR = sendR[i]

            // High-pass send above ~160 Hz so bass fundamentals remain tight and never muddy.
            hpStateL += (rawL - hpStateL) * hpAlpha
            hpStateR += (rawR - hpStateR) * hpAlpha
            let inL = rawL - hpStateL
            let inR = rawR - hpStateR

            // 16 ms pre-delay preserves crisp dry hammer/attack transients before the hall blooms.
            let preL = preDelayL[preDelayIndex]
            let preR = preDelayR[preDelayIndex]
            preDelayL[preDelayIndex] = inL
            preDelayR[preDelayIndex] = inR
            preDelayIndex += 1
            if preDelayIndex >= preLen { preDelayIndex = 0 }

            // Slight stereo cross-feed creates natural acoustic width even for panned sources.
            let feedL = (preL * 0.78 + preR * 0.22) * 0.28
            let feedR = (preR * 0.78 + preL * 0.22) * 0.28

            var accL = combL0.process(feedL, feedback: feedback, damp1: damp1, damp2: damp2)
            accL += combL1.process(feedL, feedback: feedback, damp1: damp1, damp2: damp2)
            accL += combL2.process(feedL, feedback: feedback, damp1: damp1, damp2: damp2)
            accL += combL3.process(feedL, feedback: feedback, damp1: damp1, damp2: damp2)

            var accR = combR0.process(feedR, feedback: feedback, damp1: damp1, damp2: damp2)
            accR += combR1.process(feedR, feedback: feedback, damp1: damp1, damp2: damp2)
            accR += combR2.process(feedR, feedback: feedback, damp1: damp1, damp2: damp2)
            accR += combR3.process(feedR, feedback: feedback, damp1: damp1, damp2: damp2)

            let diffL = apL1.process(apL0.process(accL)) * wetScale
            let diffR = apR1.process(apR0.process(accR)) * wetScale

            if abs(diffL) > 1e-6 || abs(diffR) > 1e-6 {
                outL[i] += diffL
                outR[i] += diffR
                produced = true
            }
        }

        if !sendActive {
            tailFramesRemaining = max(0, tailFramesRemaining - frameCount)
        }
        return produced
    }
}
