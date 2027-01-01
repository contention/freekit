//  FreeAudioSynthesis.swift
//  Pure procedural PCM waveform generators for `FreeAudio`.
//  Zero bundled audio assets; every sound is synthesized cleanly at the active hardware sample rate.

import Foundation

enum FreeAudioSynthesis {
    // MARK: - Arcade & puzzle voices

    static func makeTick(sampleRate: Double, frequency: Double, endFrequency: Double, duration: Double) -> FreeAudioClipBuffer {
        let frameCount = Int(sampleRate * duration)
        var samples = [Float](repeating: 0, count: frameCount)
        let twoPiOverSR = 2.0 * .pi / sampleRate

        var phase = 0.0
        for i in 0..<frameCount {
            let t = Double(i) / sampleRate
            let p = t / duration
            let freq = frequency + (endFrequency - frequency) * p
            phase += freq * twoPiOverSR

            let attack = min(1.0, t / 0.0012)
            let decay = exp(-t / (duration * 0.30))
            samples[i] = Float(sin(phase) * attack * decay * 0.88)
        }
        return FreeAudioClipBuffer(mono: samples)
    }

    static func makeHoverClearPreview(sampleRate: Double) -> FreeAudioClipBuffer {
        let duration = 0.075
        let frameCount = Int(sampleRate * duration)
        var samples = [Float](repeating: 0, count: frameCount)
        let twoPi = 2.0 * .pi

        for i in 0..<frameCount {
            let t = Double(i) / sampleRate
            let attack = min(1.0, t / 0.002)
            let tail = min(1.0, max(0.0, (duration - t) / 0.012))
            let toneA = sin(twoPi * 1046.5 * t) * exp(-t / 0.028) * 0.55
            let toneB = sin(twoPi * 1567.98 * t) * exp(-t / 0.022) * 0.38
            samples[i] = Float((toneA + toneB) * attack * tail * 0.90)
        }
        return FreeAudioClipBuffer(mono: samples)
    }

    static func makeWoodTileClack(sampleRate: Double, pitchScale: Double) -> FreeAudioClipBuffer {
        let duration = 0.085
        let frameCount = Int(sampleRate * duration)
        var samples = [Float](repeating: 0, count: frameCount)
        let twoPiOverSR = 2.0 * .pi / sampleRate

        var phaseLow = 0.0
        var phaseMid = 0.0
        var phaseClick = 0.0
        var noiseState: UInt64 = 0x9E37_79B9_7F4A_7C15
        var lpNoise = 0.0

        for i in 0..<frameCount {
            let t = Double(i) / sampleRate
            let lowFreq = (210.0 + 190.0 * exp(-t / 0.014)) * pitchScale
            let midFreq = (520.0 + 140.0 * exp(-t / 0.009)) * pitchScale
            let clickFreq = 1120.0 * pitchScale
            phaseLow += lowFreq * twoPiOverSR
            phaseMid += midFreq * twoPiOverSR
            phaseClick += clickFreq * twoPiOverSR

            noiseState = noiseState &* 6364136223846793005 &+ 1
            let white = Double(Int64(bitPattern: noiseState) >> 33) / Double(Int32.max)
            lpNoise = lpNoise * 0.72 + white * 0.28

            let attack = min(1.0, t / 0.0014)
            let body = sin(phaseLow) * exp(-t / 0.024) * 0.62
            let wood = sin(phaseMid) * exp(-t / 0.012) * 0.34
            let knock = sin(phaseClick) * exp(-t / 0.005) * 0.22
            let tap = lpNoise * exp(-t / 0.004) * 0.32

            samples[i] = Float(tanh((body + wood + knock + tap) * attack * 1.15) * 0.92)
        }
        return FreeAudioClipBuffer(mono: samples)
    }

    static func makeClearPop(sampleRate: Double, intensity: Double) -> FreeAudioClipBuffer {
        let duration = 0.14 + 0.04 * (intensity - 1.0)
        let frameCount = Int(sampleRate * duration)
        var left = [Float](repeating: 0, count: frameCount)
        var right = [Float](repeating: 0, count: frameCount)
        let twoPiOverSR = 2.0 * .pi / sampleRate

        var phasePop = 0.0
        var phaseSweep = 0.0
        var noiseState: UInt64 = 0x517C_C1B7_2722_0A95
        var bpNoise = 0.0

        for i in 0..<frameCount {
            let t = Double(i) / sampleRate
            let p = t / duration
            let popFreq = 280.0 + 640.0 * (1.0 - exp(-t / 0.032))
            let sweepFreq = 900.0 + 1600.0 * p
            phasePop += popFreq * twoPiOverSR
            phaseSweep += sweepFreq * twoPiOverSR

            noiseState = noiseState &* 6364136223846793005 &+ 1
            let white = Double(Int64(bitPattern: noiseState) >> 33) / Double(Int32.max)
            bpNoise = bpNoise * 0.62 + white * 0.38

            let attack = min(1.0, t / 0.002)
            let pop = sin(phasePop) * exp(-t / 0.036) * 0.62
            let sweep = sin(phaseSweep) * sin(min(1.0, p) * .pi) * exp(-t / 0.075) * 0.24 * intensity
            let air = bpNoise * exp(-t / (0.045 * intensity)) * 0.22

            left[i] = Float(tanh((pop + sweep + air) * attack * 1.1) * 0.88)
            right[i] = Float(tanh((pop + sweep * 0.92 - air * 0.85) * attack * 1.1) * 0.88)
        }
        return FreeAudioClipBuffer(left: left, right: right)
    }

    static func makeRichVoice(sampleRate: Double, frequency: Double, duration: Double, brightness: Double) -> FreeAudioClipBuffer {
        let frameCount = Int(sampleRate * duration)
        var left = [Float](repeating: 0, count: frameCount)
        var right = [Float](repeating: 0, count: frameCount)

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

        for i in 0..<frameCount {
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
            let white = Double(Int64(bitPattern: noiseState) >> 33) / Double(Int32.max)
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
        return FreeAudioClipBuffer(left: left, right: right)
    }

    static func makeLevelBoom(sampleRate: Double) -> FreeAudioClipBuffer {
        let duration = 0.42
        let frameCount = Int(sampleRate * duration)
        var left = [Float](repeating: 0, count: frameCount)
        var right = [Float](repeating: 0, count: frameCount)
        let twoPiOverSR = 2.0 * .pi / sampleRate

        var phaseSub = 0.0
        var phaseWhoosh = 0.0
        var noiseState: UInt64 = 0xCAFE_BABE_1234_5678
        var lp = 0.0

        for i in 0..<frameCount {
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

            left[i] = Float(tanh((sub + whoosh + sparkleAir) * attack * tail * 1.15) * 0.90)
            right[i] = Float(tanh((sub + whoosh * 0.94 - sparkleAir * 0.85) * attack * tail * 1.15) * 0.90)
        }
        return FreeAudioClipBuffer(left: left, right: right)
    }

    static func makeFanfareBell(sampleRate: Double, frequency: Double, duration: Double) -> FreeAudioClipBuffer {
        let frameCount = Int(sampleRate * duration)
        var left = [Float](repeating: 0, count: frameCount)
        var right = [Float](repeating: 0, count: frameCount)
        let twoPiOverSR = 2.0 * .pi / sampleRate

        var phaseL = 0.0
        var phaseR = 0.0
        var phaseOct = 0.0
        var phaseFifth = 0.0
        var phaseBell = 0.0

        for i in 0..<frameCount {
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
        return FreeAudioClipBuffer(left: left, right: right)
    }

    static func makeConfettiPop(sampleRate: Double, pitchScale: Double) -> FreeAudioClipBuffer {
        let duration = 0.065
        let frameCount = Int(sampleRate * duration)
        var samples = [Float](repeating: 0, count: frameCount)
        let twoPiOverSR = 2.0 * .pi / sampleRate

        var phase = 0.0
        var noiseState: UInt64 = 0x1357_9BDF_2468_ACE0 &* UInt64((pitchScale * 100).rounded())

        for i in 0..<frameCount {
            let t = Double(i) / sampleRate
            let freq = (520.0 + 980.0 * (1.0 - exp(-t / 0.018))) * pitchScale
            phase += freq * twoPiOverSR

            noiseState = noiseState &* 6364136223846793005 &+ 1
            let white = Double(Int64(bitPattern: noiseState) >> 33) / Double(Int32.max)

            let attack = min(1.0, t / 0.001)
            let pop = sin(phase) * exp(-t / 0.018) * 0.65
            let snap = white * exp(-t / 0.008) * 0.35
            samples[i] = Float(tanh((pop + snap) * attack * 1.1) * 0.85)
        }
        return FreeAudioClipBuffer(mono: samples)
    }

    static func makeClockEscapement(sampleRate: Double, primaryFreq: Double, bodyFreq: Double, metallic: Double) -> FreeAudioClipBuffer {
        let duration = 0.036
        let frameCount = Int(sampleRate * duration)
        var samples = [Float](repeating: 0, count: frameCount)
        let twoPiOverSR = 2.0 * .pi / sampleRate

        var phaseA = 0.0
        var phaseB = 0.0
        var phaseMetal = 0.0
        var noiseState: UInt64 = 0x7777_5555_3333_1111 ^ UInt64(primaryFreq)

        for i in 0..<frameCount {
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

            samples[i] = Float(tanh((click + body + metal + snap) * attack * 1.15) * 0.90)
        }
        return FreeAudioClipBuffer(mono: samples)
    }

    // MARK: - Physics, tactile & musical voices

    /// Heavy phenolic billiard-ball clack fusing an instantaneous low-end slam with a
    /// brief phenolic snap cluster so impacts carry weight without wooden ringing.
    static func makePoolBallClack(sampleRate: Double, sharpness: Double, pitchScale: Double) -> FreeAudioClipBuffer {
        let duration = 0.034
        let frameCount = Int(sampleRate * duration)
        var samples = [Float](repeating: 0, count: frameCount)
        let twoPiOverSR = 2.0 * .pi / sampleRate

        let slamStart = (300.0 + 140.0 * sharpness) * pitchScale
        let slamEnd = (78.0 + 18.0 * sharpness) * pitchScale
        let subStart = (112.0 + 24.0 * sharpness) * pitchScale
        let subEnd = 52.0 * pitchScale

        let f1 = (1780.0 + 480.0 * sharpness) * pitchScale
        let f2 = (3350.0 + 750.0 * sharpness) * pitchScale
        let f3 = (5350.0 + 1150.0 * sharpness) * pitchScale

        let crackAttack = 0.00024 - 0.00020 * sharpness
        let massAttack = 0.00035 - 0.00022 * sharpness
        let crackDecay = 0.0010 + 0.0006 * sharpness

        let hpCutAlpha = 0.20 + 0.14 * sharpness
        let lpTopAlpha = 0.36 + 0.56 * sharpness

        var phaseSlam = 0.0
        var phaseSub = 0.0
        var phase1 = 0.0
        var phase2 = 0.0
        var phase3 = 0.0
        var noiseState: UInt64 = 0x9E37_79B9_7F4A_7C15 ^ UInt64(pitchScale * 100_000) ^ UInt64(sharpness * 997)
        var lpLow = 0.0
        var lpTop = 0.0

        for i in 0..<frameCount {
            let t = Double(i) / sampleRate

            let slamFreq = slamEnd + (slamStart - slamEnd) * exp(-t / 0.0034)
            let subFreq = subEnd + (subStart - subEnd) * exp(-t / 0.0075)
            phaseSlam += slamFreq * twoPiOverSR
            phaseSub += subFreq * twoPiOverSR

            let stress = 1.0 + (0.04 + 0.08 * sharpness) * exp(-t / 0.0006)
            phase1 += f1 * stress * twoPiOverSR
            phase2 += f2 * stress * twoPiOverSR
            phase3 += f3 * stress * twoPiOverSR

            noiseState = noiseState &* 6364136223846793005 &+ 1
            let white = Double(Int64(bitPattern: noiseState) >> 33) / Double(Int32.max)
            lpLow += (white - lpLow) * hpCutAlpha
            let highPassed = white - lpLow
            lpTop += (highPassed - lpTop) * lpTopAlpha

            let tail = min(1.0, max(0.0, (duration - t) / 0.004))
            let envCrackAttack = min(1.0, t / crackAttack)
            let envMassAttack = min(1.0, t / massAttack)

            let massSlam = sin(phaseSlam) * exp(-t / 0.0085) * (0.58 + 0.16 * sharpness) * envMassAttack
            let subWeight = sin(phaseSub) * exp(-t / 0.0125) * (0.28 + 0.22 * sharpness) * envMassAttack

            let hertzImpulse = sin(2.0 * .pi * (1950.0 + 450.0 * sharpness) * t)
                * exp(-t / 0.00045) * (0.26 + 0.56 * sharpness)
            let crackNoise = lpTop * exp(-t / crackDecay) * (0.24 + 0.80 * sharpness)

            let mode1 = sin(phase1) * exp(-t / 0.0024) * (0.30 + 0.42 * sharpness)
            let mode2 = sin(phase2) * exp(-t / 0.0017) * (0.14 + 0.40 * sharpness)
            let mode3 = sin(phase3) * exp(-t / 0.0011) * (0.04 + 0.30 * pow(sharpness, 1.15))

            let highSnap = (hertzImpulse + crackNoise + mode1 + mode2 + mode3) * envCrackAttack
            let raw = (massSlam + subWeight + highSnap) * tail
            samples[i] = Float(tanh(raw * 0.85) * 0.98)
        }
        return FreeAudioClipBuffer(mono: samples)
    }

    /// Dampened screen-edge thud with a warm pitch-dropping low body.
    static func makeWallThud(sampleRate: Double, sharpness: Double, pitchScale: Double) -> FreeAudioClipBuffer {
        let duration = 0.085
        let frameCount = Int(sampleRate * duration)
        var samples = [Float](repeating: 0, count: frameCount)
        let twoPiOverSR = 2.0 * .pi / sampleRate

        let startLow = (118.0 + 115.0 * sharpness) * pitchScale
        let endLow = (56.0 + 24.0 * sharpness) * pitchScale
        let midFreq = (210.0 + 185.0 * sharpness) * pitchScale
        let knockFreq = (480.0 + 260.0 * sharpness) * pitchScale

        let attackTime = 0.0036 - 0.0025 * sharpness
        let lpAlpha = 0.07 + 0.28 * sharpness

        var phaseLow = 0.0
        var phaseMid = 0.0
        var phaseKnock = 0.0
        var noiseState: UInt64 = 0x517C_C1B7_2722_0A95 ^ UInt64(pitchScale * 100_000)
        var lp1 = 0.0
        var lp2 = 0.0

        for i in 0..<frameCount {
            let t = Double(i) / sampleRate
            let lowFreq = endLow + (startLow - endLow) * exp(-t / 0.015)

            phaseLow += lowFreq * twoPiOverSR
            phaseMid += midFreq * twoPiOverSR
            phaseKnock += knockFreq * twoPiOverSR

            noiseState = noiseState &* 6364136223846793005 &+ 1
            let white = Double(Int64(bitPattern: noiseState) >> 33) / Double(Int32.max)
            lp1 += (white - lp1) * lpAlpha
            lp2 += (lp1 - lp2) * lpAlpha

            let attack = min(1.0, t / attackTime)
            let tail = min(1.0, max(0.0, (duration - t) / 0.010))

            let sub = sin(phaseLow) * exp(-t / (0.036 - 0.008 * sharpness)) * 0.68
            let frame = sin(phaseMid) * exp(-t / 0.018) * (0.14 + 0.28 * sharpness)
            let edge = sin(phaseKnock) * exp(-t / 0.0065) * (0.03 + 0.20 * pow(sharpness, 1.25))
            let thock = lp2 * exp(-t / (0.0060 - 0.0022 * sharpness)) * (0.16 + 0.42 * sharpness)

            let mixed = (sub + frame + edge + thock) * attack * tail
            samples[i] = Float(tanh(mixed * 1.12) * 0.92)
        }
        return FreeAudioClipBuffer(mono: samples)
    }

    /// Tighter hollow tap for interior obstacles (Dynamic Island, notch, bumpers).
    static func makeObstacleTap(sampleRate: Double, sharpness: Double, pitchScale: Double) -> FreeAudioClipBuffer {
        let duration = 0.064
        let frameCount = Int(sampleRate * duration)
        var samples = [Float](repeating: 0, count: frameCount)
        let twoPiOverSR = 2.0 * .pi / sampleRate

        let startBody = (195.0 + 135.0 * sharpness) * pitchScale
        let endBody = (108.0 + 30.0 * sharpness) * pitchScale
        let midFreq = (540.0 + 280.0 * sharpness) * pitchScale

        let attackTime = 0.0022 - 0.0015 * sharpness
        let lpAlpha = 0.14 + 0.34 * sharpness

        var phaseBody = 0.0
        var phaseMid = 0.0
        var noiseState: UInt64 = 0xD1B5_4A32_D192_ED03 ^ UInt64(pitchScale * 100_000)
        var lp = 0.0

        for i in 0..<frameCount {
            let t = Double(i) / sampleRate
            let bodyFreq = endBody + (startBody - endBody) * exp(-t / 0.011)

            phaseBody += bodyFreq * twoPiOverSR
            phaseMid += midFreq * twoPiOverSR

            noiseState = noiseState &* 6364136223846793005 &+ 1
            let white = Double(Int64(bitPattern: noiseState) >> 33) / Double(Int32.max)
            lp += (white - lp) * lpAlpha

            let attack = min(1.0, t / attackTime)
            let tail = min(1.0, max(0.0, (duration - t) / 0.008))

            let body = sin(phaseBody) * exp(-t / 0.022) * 0.62
            let knock = sin(phaseMid) * exp(-t / 0.0095) * (0.18 + 0.34 * sharpness)
            let tap = lp * exp(-t / 0.0040) * (0.14 + 0.34 * sharpness)

            let mixed = (body + knock + tap) * attack * tail
            samples[i] = Float(tanh(mixed * 1.14) * 0.90)
        }
        return FreeAudioClipBuffer(mono: samples)
    }

    /// Feather-soft fingertip pick-up detent.
    static func makeGrabTick(sampleRate: Double, pitchScale: Double) -> FreeAudioClipBuffer {
        let duration = 0.020
        let frameCount = Int(sampleRate * duration)
        var samples = [Float](repeating: 0, count: frameCount)
        let twoPiOverSR = 2.0 * .pi / sampleRate

        var phase = 0.0
        for i in 0..<frameCount {
            let t = Double(i) / sampleRate
            let p = t / duration
            let freq = (660.0 - 180.0 * p) * pitchScale
            phase += freq * twoPiOverSR

            let attack = min(1.0, t / 0.0014)
            let decay = exp(-t / 0.0055)
            samples[i] = Float(sin(phase) * attack * decay * 0.85)
        }
        return FreeAudioClipBuffer(mono: samples)
    }

    /// Warm resonant paddle/bumper bounce (wooden-marimba attack + pure tonal body).
    static func makeBouncePing(sampleRate: Double, baseFreq: Double, bright: Bool) -> FreeAudioClipBuffer {
        let duration = 0.14
        let frameCount = Int(sampleRate * duration)
        var samples = [Float](repeating: 0, count: frameCount)
        let twoPiOverSR = 2.0 * .pi / sampleRate

        var p1 = 0.0
        var p2 = 0.0
        var p3 = 0.0
        for i in 0..<frameCount {
            let t = Double(i) / sampleRate
            let settle = 1.0 + 0.025 * exp(-t / 0.008)
            p1 += baseFreq * settle * twoPiOverSR
            p2 += baseFreq * 2.0 * settle * twoPiOverSR
            p3 += baseFreq * 3.98 * twoPiOverSR

            let attack = min(1.0, t / 0.0018)
            let tail = min(1.0, max(0.0, (duration - t) / 0.015))
            let body = sin(p1) * exp(-t / 0.048) * 0.68
            let harm = sin(p2) * exp(-t / 0.022) * (bright ? 0.28 : 0.16)
            let bar = sin(p3) * exp(-t / 0.008) * (bright ? 0.16 : 0.08)
            samples[i] = Float(tanh((body + harm + bar) * attack * tail * 1.15) * 0.88)
        }
        return FreeAudioClipBuffer(mono: samples)
    }

    /// Crisp bubbly cork-pop + warm chime spark for celebratory eruptions and bubbles.
    static func makeBubblyPop(sampleRate: Double) -> FreeAudioClipBuffer {
        let duration = 0.14
        let frameCount = Int(sampleRate * duration)
        var samples = [Float](repeating: 0, count: frameCount)
        let twoPiOverSR = 2.0 * .pi / sampleRate

        var pPop = 0.0
        var pChime = 0.0
        for i in 0..<frameCount {
            let t = Double(i) / sampleRate
            let popFreq = 260.0 + 520.0 * (1.0 - exp(-t / 0.016))
            pPop += popFreq * twoPiOverSR
            pChime += 523.25 * twoPiOverSR

            let attack = min(1.0, t / 0.0016)
            let tail = min(1.0, max(0.0, (duration - t) / 0.016))
            let pop = sin(pPop) * exp(-t / 0.022) * 0.68
            let chime = sin(pChime) * exp(-t / 0.055) * 0.32
            samples[i] = Float(tanh((pop + chime) * attack * tail * 1.15) * 0.88)
        }
        return FreeAudioClipBuffer(mono: samples)
    }

    /// Warm felt-Rhodes / electric-kalimba voice anchored at C4 (261.63 Hz), designed
    /// to resample cleanly across a two-octave pentatonic keyboard.
    static func makeScaleNote(sampleRate: Double) -> FreeAudioClipBuffer {
        let duration = 0.64
        let frameCount = Int(sampleRate * duration)
        var samples = [Float](repeating: 0, count: frameCount)
        let twoPiOverSR = 2.0 * .pi / sampleRate
        let baseFreq = 261.63 // C4

        var p1 = 0.0
        var p2 = 0.0
        var p3 = 0.0
        var pTine = 0.0
        for i in 0..<frameCount {
            let t = Double(i) / sampleRate
            let settle = 1.0 + 0.008 * exp(-t / 0.012)
            p1 += baseFreq * settle * twoPiOverSR
            p2 += baseFreq * 2.0 * settle * twoPiOverSR
            p3 += baseFreq * 3.0 * twoPiOverSR
            pTine += baseFreq * 4.0 * twoPiOverSR

            let attack = min(1.0, t / 0.0035)
            let tail = min(1.0, max(0.0, (duration - t) / 0.055))
            let body = sin(p1) * exp(-t / 0.25) * 0.66
            let warm2 = sin(p2) * exp(-t / 0.14) * 0.28
            let bell3 = sin(p3) * exp(-t / 0.065) * 0.12
            let tine = sin(pTine) * exp(-t / 0.018) * 0.09
            samples[i] = Float(tanh((body + warm2 + bell3 + tine) * attack * tail * 1.15) * 0.88)
        }
        return FreeAudioClipBuffer(mono: samples)
    }

    /// Harmonized add9 chord bloom anchored at C4 (261.63 Hz).
    static func makeChordBloom(sampleRate: Double) -> FreeAudioClipBuffer {
        let duration = 0.58
        let frameCount = Int(sampleRate * duration)
        var samples = [Float](repeating: 0, count: frameCount)
        let twoPiOverSR = 2.0 * .pi / sampleRate
        let root = 261.63 // C4
        let ratios = [0.5, 1.0, 1.4983, 2.0, 2.2449]
        let weights = [0.34, 0.34, 0.24, 0.18, 0.14]
        let decays = [0.18, 0.24, 0.22, 0.18, 0.16]
        var phases = [Double](repeating: 0, count: ratios.count)

        for i in 0..<frameCount {
            let t = Double(i) / sampleRate
            var sum = 0.0
            for k in ratios.indices {
                phases[k] += root * ratios[k] * twoPiOverSR
                sum += sin(phases[k]) * exp(-t / decays[k]) * weights[k]
            }
            let attack = min(1.0, t / 0.008)
            let tail = min(1.0, max(0.0, (duration - t) / 0.06))
            samples[i] = Float(tanh(sum * attack * tail * 1.1) * 0.88)
        }
        return FreeAudioClipBuffer(mono: samples)
    }

    /// Warm marimba/Rhodes hybrid chime voice anchored at C5 (523.25 Hz) for generative
    /// collision melodies.
    static func makeMelodyChime(sampleRate: Double) -> FreeAudioClipBuffer {
        let duration = 0.46
        let frameCount = Int(sampleRate * duration)
        var samples = [Float](repeating: 0, count: frameCount)
        let twoPiOverSR = 2.0 * .pi / sampleRate
        let baseFreq = 523.25 // C5

        var p1 = 0.0
        var p2 = 0.0
        var pBar = 0.0
        for i in 0..<frameCount {
            let t = Double(i) / sampleRate
            let settle = 1.0 + 0.012 * exp(-t / 0.010)
            p1 += baseFreq * settle * twoPiOverSR
            p2 += baseFreq * 2.0 * settle * twoPiOverSR
            pBar += baseFreq * 3.98 * twoPiOverSR

            let attack = min(1.0, t / 0.0035)
            let tail = min(1.0, max(0.0, (duration - t) / 0.04))
            let main = sin(p1) * exp(-t / 0.16) * 0.68
            let h2 = sin(p2) * exp(-t / 0.075) * 0.24
            let bar = sin(pBar) * exp(-t / 0.028) * 0.12
            samples[i] = Float(tanh((main + h2 + bar) * attack * tail * 1.12) * 0.88)
        }
        return FreeAudioClipBuffer(mono: samples)
    }

    // MARK: - Procedural drum kit

    /// Punchy 808/acoustic hybrid kick drum with fast pitch sweep, warm sub tail, and subtle beater click.
    static func makeDrumKick(sampleRate: Double, sharpness: Double) -> FreeAudioClipBuffer {
        let duration = 0.28
        let frameCount = Int(sampleRate * duration)
        var samples = [Float](repeating: 0, count: frameCount)
        let twoPiOverSR = 2.0 * .pi / sampleRate

        let startFreq = 148.0 + 48.0 * sharpness
        let bodyFreq = 50.0 + 6.0 * sharpness
        let pitchTau = 0.024 - 0.006 * sharpness
        let bodyTau = 0.095 + 0.025 * (1.0 - sharpness)

        var phase = 0.0
        var phaseHarm = 0.0
        var noiseState: UInt64 = 0x8A5C_D789_635D_2DFF ^ UInt64(sharpness * 991)
        var lp = 0.0

        for i in 0..<frameCount {
            let t = Double(i) / sampleRate
            let freq = bodyFreq + (startFreq - bodyFreq) * exp(-t / pitchTau)
            phase += freq * twoPiOverSR
            phaseHarm += (freq * 2.0) * twoPiOverSR

            noiseState = noiseState &* 6364136223846793005 &+ 1
            let white = Double(Int64(bitPattern: noiseState) >> 33) / Double(Int32.max)
            lp += (white - lp) * (0.18 + 0.24 * sharpness)

            let attack = min(1.0, t / (0.0016 - 0.0008 * sharpness))
            let tail = min(1.0, max(0.0, (duration - t) / 0.022))

            let body = sin(phase) * exp(-t / bodyTau) * 0.92
            let punch = sin(phaseHarm) * exp(-t / 0.018) * (0.16 + 0.18 * sharpness)
            let click = lp * exp(-t / 0.0032) * (0.12 + 0.30 * sharpness)

            let drive = 1.18 + 0.32 * sharpness
            samples[i] = Float(tanh((body + punch + click) * attack * tail * drive) * 0.95)
        }
        return FreeAudioClipBuffer(mono: samples)
    }

    /// Crisp snare drum blending dual tuned shell resonances with a high-passed wire burst.
    static func makeDrumSnare(sampleRate: Double, sharpness: Double) -> FreeAudioClipBuffer {
        let duration = 0.19
        let frameCount = Int(sampleRate * duration)
        var samples = [Float](repeating: 0, count: frameCount)
        let twoPiOverSR = 2.0 * .pi / sampleRate

        var phaseA = 0.0
        var phaseB = 0.0
        var noiseState: UInt64 = 0x2545_F491_4F6C_DD1D ^ UInt64(sharpness * 1009)
        var hpLow = 0.0
        var lpTop = 0.0
        let hpAlpha = 0.18 + 0.08 * sharpness
        let lpAlpha = 0.42 + 0.44 * sharpness

        for i in 0..<frameCount {
            let t = Double(i) / sampleRate
            let fA = 182.0 + 95.0 * exp(-t / 0.011)
            let fB = 336.0 + 60.0 * exp(-t / 0.009)
            phaseA += fA * twoPiOverSR
            phaseB += fB * twoPiOverSR

            noiseState = noiseState &* 6364136223846793005 &+ 1
            let white = Double(Int64(bitPattern: noiseState) >> 33) / Double(Int32.max)
            hpLow += (white - hpLow) * hpAlpha
            let hp = white - hpLow
            lpTop += (hp - lpTop) * lpAlpha

            let attack = min(1.0, t / 0.0009)
            let tail = min(1.0, max(0.0, (duration - t) / 0.018))

            let shell = sin(phaseA) * exp(-t / 0.036) * (0.58 - 0.10 * sharpness)
                + sin(phaseB) * exp(-t / 0.024) * 0.24
            let wires = lpTop * exp(-t / (0.048 + 0.024 * sharpness)) * (0.48 + 0.42 * sharpness)
            let crack = hp * exp(-t / 0.0045) * (0.14 + 0.28 * sharpness)

            samples[i] = Float(tanh((shell + wires + crack) * attack * tail * 1.18) * 0.92)
        }
        return FreeAudioClipBuffer(mono: samples)
    }

    /// Metallic 808-inspired hi-hat built from six inharmonic partials plus high-passed sizzle.
    static func makeDrumHiHat(sampleRate: Double, sharpness: Double, open: Bool) -> FreeAudioClipBuffer {
        let duration = open ? (0.28 + 0.08 * sharpness) : (0.046 + 0.018 * sharpness)
        let frameCount = Int(sampleRate * duration)
        var samples = [Float](repeating: 0, count: frameCount)
        let twoPiOverSR = 2.0 * .pi / sampleRate

        let partials: [Double] = [311.0, 417.0, 543.0, 681.0, 863.0, 1107.0]
        var phases = [Double](repeating: 0, count: partials.count)
        var noiseState: UInt64 = (open ? 0x94D0_49BB_1331_11EB : 0xBF58_476D_1CE4_E5B9) ^ UInt64(sharpness * 733)
        var hp1 = 0.0
        var hp2 = 0.0

        let metalDecay = open ? (0.095 + 0.035 * sharpness) : (0.013 + 0.006 * sharpness)
        let airDecay = open ? (0.085 + 0.030 * sharpness) : (0.011 + 0.005 * sharpness)

        for i in 0..<frameCount {
            let t = Double(i) / sampleRate
            var metallic = 0.0
            for k in partials.indices {
                phases[k] += partials[k] * (5.2 + 0.5 * sharpness) * twoPiOverSR
                let s = sin(phases[k])
                metallic += (s >= 0 ? 1.0 : -1.0) * 0.14 + s * 0.10
            }

            noiseState = noiseState &* 6364136223846793005 &+ 1
            let white = Double(Int64(bitPattern: noiseState) >> 33) / Double(Int32.max)
            let raw = metallic * 0.55 + white * 0.65

            // Two-stage high-pass to keep the hat crisp and airy without low-mid mud.
            hp1 += (raw - hp1) * 0.42
            let stage1 = raw - hp1
            hp2 += (stage1 - hp2) * 0.34
            let filtered = stage1 - hp2

            let attack = min(1.0, t / 0.0007)
            let tail = min(1.0, max(0.0, (duration - t) / (open ? 0.030 : 0.006)))
            let env = exp(-t / metalDecay) * 0.65 + exp(-t / airDecay) * 0.35

            samples[i] = Float(tanh(filtered * env * attack * tail * (1.25 + 0.35 * sharpness)) * 0.86)
        }
        return FreeAudioClipBuffer(mono: samples)
    }

    /// Organic layered handclap with four staggered micro-slaps and a warm room tail.
    static func makeDrumClap(sampleRate: Double, sharpness: Double) -> FreeAudioClipBuffer {
        let duration = 0.175
        let frameCount = Int(sampleRate * duration)
        var samples = [Float](repeating: 0, count: frameCount)
        var noiseState: UInt64 = 0xD6E8_FEB8_6659_FD93 ^ UInt64(sharpness * 521)

        var hp = 0.0
        var lp = 0.0
        let tapTimes: [Double] = [0.0, 0.0095, 0.0195, 0.029]

        for i in 0..<frameCount {
            let t = Double(i) / sampleRate
            noiseState = noiseState &* 6364136223846793005 &+ 1
            let white = Double(Int64(bitPattern: noiseState) >> 33) / Double(Int32.max)

            // Band-pass around ~1.2–2.6 kHz for warm organic clap texture.
            hp += (white - hp) * 0.16
            let highPassed = white - hp
            lp += (highPassed - lp) * (0.36 + 0.24 * sharpness)

            var burstEnv = 0.0
            for tap in tapTimes where t >= tap {
                let dt = t - tap
                burstEnv += exp(-dt / 0.0055) * 0.55
            }
            let tailEnv = t >= 0.024 ? exp(-(t - 0.024) / (0.044 + 0.014 * sharpness)) * 0.52 : 0.0
            let tailFade = min(1.0, max(0.0, (duration - t) / 0.016))

            samples[i] = Float(tanh(lp * (burstEnv + tailEnv) * tailFade * 1.35) * 0.90)
        }
        return FreeAudioClipBuffer(mono: samples)
    }

    /// Resonant pitched tom anchored at mid-low pitch; resample via `pitch` for high/low toms.
    static func makeDrumTom(sampleRate: Double, sharpness: Double) -> FreeAudioClipBuffer {
        let duration = 0.26
        let frameCount = Int(sampleRate * duration)
        var samples = [Float](repeating: 0, count: frameCount)
        let twoPiOverSR = 2.0 * .pi / sampleRate

        let startFreq = 198.0 + 36.0 * sharpness
        let endFreq = 104.0 + 8.0 * sharpness
        var phase = 0.0
        var phase2 = 0.0
        var noiseState: UInt64 = 0x369D_EA0F_31A5_3F85 ^ UInt64(sharpness * 389)
        var lp = 0.0

        for i in 0..<frameCount {
            let t = Double(i) / sampleRate
            let freq = endFreq + (startFreq - endFreq) * exp(-t / 0.026)
            phase += freq * twoPiOverSR
            phase2 += (freq * 1.58) * twoPiOverSR

            noiseState = noiseState &* 6364136223846793005 &+ 1
            let white = Double(Int64(bitPattern: noiseState) >> 33) / Double(Int32.max)
            lp += (white - lp) * 0.22

            let attack = min(1.0, t / 0.0018)
            let tail = min(1.0, max(0.0, (duration - t) / 0.022))

            let head = sin(phase) * exp(-t / 0.095) * 0.84
            let rimMode = sin(phase2) * exp(-t / 0.032) * (0.14 + 0.16 * sharpness)
            let stick = lp * exp(-t / 0.004) * (0.10 + 0.22 * sharpness)

            samples[i] = Float(tanh((head + rimMode + stick) * attack * tail * 1.15) * 0.92)
        }
        return FreeAudioClipBuffer(mono: samples)
    }

    /// Crisp woody/metallic rimshot & clave accent.
    static func makeDrumRim(sampleRate: Double, sharpness: Double) -> FreeAudioClipBuffer {
        let duration = 0.065
        let frameCount = Int(sampleRate * duration)
        var samples = [Float](repeating: 0, count: frameCount)
        let twoPiOverSR = 2.0 * .pi / sampleRate

        var p1 = 0.0
        var p2 = 0.0
        var p3 = 0.0
        var noiseState: UInt64 = 0xA0B1_C2D3_E4F5_6789 ^ UInt64(sharpness * 271)

        for i in 0..<frameCount {
            let t = Double(i) / sampleRate
            p1 += (465.0 + 35.0 * sharpness) * twoPiOverSR
            p2 += (1660.0 + 180.0 * sharpness) * twoPiOverSR
            p3 += 2840.0 * twoPiOverSR

            noiseState = noiseState &* 6364136223846793005 &+ 1
            let white = Double(Int64(bitPattern: noiseState) >> 33) / Double(Int32.max)

            let attack = min(1.0, t / 0.0006)
            let tail = min(1.0, max(0.0, (duration - t) / 0.008))

            let wood = sin(p1) * exp(-t / 0.014) * 0.56
            let ping = sin(p2) * exp(-t / 0.0085) * (0.34 + 0.22 * sharpness)
            let click = (sin(p3) * 0.18 + white * 0.26) * exp(-t / 0.0024)

            samples[i] = Float(tanh((wood + ping + click) * attack * tail * 1.18) * 0.90)
        }
        return FreeAudioClipBuffer(mono: samples)
    }

    /// Soft rhythmic shaker grain pulse with a gentle swell-and-fade envelope.
    static func makeDrumShaker(sampleRate: Double, sharpness: Double) -> FreeAudioClipBuffer {
        let duration = 0.075
        let frameCount = Int(sampleRate * duration)
        var samples = [Float](repeating: 0, count: frameCount)
        var noiseState: UInt64 = 0x6C62_272E_07BB_0142 ^ UInt64(sharpness * 613)

        var hp1 = 0.0
        var hp2 = 0.0
        let peakTime = 0.018 - 0.006 * sharpness

        for i in 0..<frameCount {
            let t = Double(i) / sampleRate
            noiseState = noiseState &* 6364136223846793005 &+ 1
            let white = Double(Int64(bitPattern: noiseState) >> 33) / Double(Int32.max)

            hp1 += (white - hp1) * 0.45
            let s1 = white - hp1
            hp2 += (s1 - hp2) * 0.35
            let grain = s1 - hp2

            let env: Double
            if t < peakTime {
                let p = t / max(peakTime, 0.002)
                env = p * p
            } else {
                env = exp(-(t - peakTime) / (0.018 + 0.006 * (1.0 - sharpness)))
            }
            let tail = min(1.0, max(0.0, (duration - t) / 0.008))
            samples[i] = Float(tanh(grain * env * tail * 1.65) * 0.80)
        }
        return FreeAudioClipBuffer(mono: samples)
    }
}
