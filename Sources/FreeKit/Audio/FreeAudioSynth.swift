//  FreeAudioSynth.swift
//  Declarative scales, ADSR envelopes, timbres, and voice handles for real-time
//  generative audio in FreeKit apps.

import CoreGraphics
import Foundation

/// Opaque handle to a live, sustaining real-time synthesizer voice started via
/// `FreeAudio.shared.noteOn(...)`.
///
/// Pass back to `FreeAudio.shared.noteOff(_:)`, `setVoicePitch(_:midi:glideSeconds:)`,
/// or `setVoicePan(_:pan:)` to shape the note interactively while it plays.
public struct FreeAudioVoice: Hashable, Sendable {
    let id: UInt64
}

/// Real-time ADSR (Attack, Decay, Sustain, Release) amplitude envelope in seconds.
///
/// Apps supply their own `FreeEnvelope` to control how crisp or swelling each note feels
/// and how long it rings out after release — independent of note pitch.
public struct FreeEnvelope: Sendable, Equatable {
    /// Time in seconds to ramp from silence to peak amplitude (`>= 0.002`).
    public var attack: Double
    /// Time in seconds to settle exponentially from peak down to `sustainLevel`.
    public var decay: Double
    /// Held level (`0...1`) while a `noteOn` gate remains open (`0` for percussive voices).
    public var sustainLevel: Double
    /// Time in seconds for the note to fade exponentially after `noteOff` (or after `hold`
    /// in one-shot `playNote` / `playChord`).
    public var release: Double

    public init(attack: Double, decay: Double, sustainLevel: Double, release: Double) {
        self.attack = max(0.002, attack)
        self.decay = max(0.005, decay)
        self.sustainLevel = min(max(sustainLevel, 0), 1)
        self.release = max(0.01, release)
    }

    // MARK: - Starter presets

    /// Crisp short pluck (kalimba / pizzicato).
    public static let pluck = FreeEnvelope(attack: 0.003, decay: 0.30, sustainLevel: 0.0, release: 0.35)

    /// Balanced electric-piano / Rhodes key strike with a medium tail.
    public static let keys = FreeEnvelope(attack: 0.004, decay: 0.50, sustainLevel: 0.25, release: 1.10)

    /// Sustain-pedal keys: holds warmly under a finger and rings out generously on release.
    public static let sustainedKeys = FreeEnvelope(attack: 0.005, decay: 0.60, sustainLevel: 0.42, release: 3.00)

    /// Slow ambient pad swell for mindful and breathing experiences.
    public static let pad = FreeEnvelope(attack: 0.45, decay: 0.80, sustainLevel: 0.72, release: 3.20)

    /// Resonant singing-bowl / chime bell that blooms softly and lingers.
    public static let bell = FreeEnvelope(attack: 0.008, decay: 1.40, sustainLevel: 0.12, release: 3.80)
}

/// Declarative harmonic timbre for `FreeAudio`'s real-time polyphonic synthesizer.
///
/// Every property is public and mutable so apps can start from a preset (such as `.feltRhodes`)
/// and customize brightness, stereo detune, overtone decay, or shimmer per mode.
public struct FreeSynthTimbre: Sendable, Equatable {
    /// Amplitude of the 2nd harmonic (`2×` fundamental).
    public var harmonic2: Double
    /// Amplitude of the 3rd harmonic (`3×` fundamental).
    public var harmonic3: Double
    /// Amplitude of the 4th / inharmonic shimmer partial.
    public var harmonic4: Double
    /// Frequency ratio of the 4th partial (`4.0` = pure 2-octave tine, `3.98` = marimba/Rhodes bar,
    /// `2.76` = singing bowl / bell).
    public var inharmonicRatio: Double
    /// Time constant (seconds) controlling how quickly upper overtones mellow into a warm
    /// fundamental as a note sustains.
    public var harmonicDecay: Double
    /// Subtle L/R fundamental frequency spread (`0.0015...0.004`) for organic stereo chorus width.
    public var detune: Double
    /// Slight downward pitch settle on attack (`0.006...0.015`) mimicking mallet/hammer contact.
    public var attackPitchBend: Double
    /// Optional gentle amplitude tremolo rate in Hz (`0` disables tremolo).
    public var tremoloRate: Double
    /// Tremolo depth (`0...0.45`).
    public var tremoloDepth: Double

    public init(
        harmonic2: Double = 0.28,
        harmonic3: Double = 0.12,
        harmonic4: Double = 0.09,
        inharmonicRatio: Double = 4.0,
        harmonicDecay: Double = 0.35,
        detune: Double = 0.0020,
        attackPitchBend: Double = 0.008,
        tremoloRate: Double = 0,
        tremoloDepth: Double = 0
    ) {
        self.harmonic2 = harmonic2
        self.harmonic3 = harmonic3
        self.harmonic4 = harmonic4
        self.inharmonicRatio = inharmonicRatio
        self.harmonicDecay = max(0.02, harmonicDecay)
        self.detune = max(0, detune)
        self.attackPitchBend = max(0, attackPitchBend)
        self.tremoloRate = max(0, tremoloRate)
        self.tremoloDepth = min(max(tremoloDepth, 0), 0.45)
    }

    // MARK: - Starter presets

    /// Warm felt-Rhodes / electric kalimba with subtle stereo chorus and gentle tine shimmer.
    public static let feltRhodes = FreeSynthTimbre(
        harmonic2: 0.28,
        harmonic3: 0.12,
        harmonic4: 0.09,
        inharmonicRatio: 4.0,
        harmonicDecay: 0.42,
        detune: 0.0018,
        attackPitchBend: 0.008,
        tremoloRate: 3.4,
        tremoloDepth: 0.06
    )

    /// Rounded wooden marimba bar.
    public static let marimba = FreeSynthTimbre(
        harmonic2: 0.22,
        harmonic3: 0.06,
        harmonic4: 0.14,
        inharmonicRatio: 3.98,
        harmonicDecay: 0.18,
        detune: 0.0010,
        attackPitchBend: 0.012
    )

    /// Lush detuned ambient pad for slow mindful swells.
    public static let warmPad = FreeSynthTimbre(
        harmonic2: 0.30,
        harmonic3: 0.14,
        harmonic4: 0.05,
        inharmonicRatio: 2.0,
        harmonicDecay: 1.60,
        detune: 0.0032,
        attackPitchBend: 0,
        tremoloRate: 0.55,
        tremoloDepth: 0.10
    )

    /// Singing bowl / resonant meditation bell with soft inharmonic shimmer.
    public static let singingBowl = FreeSynthTimbre(
        harmonic2: 0.20,
        harmonic3: 0.10,
        harmonic4: 0.18,
        inharmonicRatio: 2.756,
        harmonicDecay: 1.25,
        detune: 0.0024,
        attackPitchBend: 0,
        tremoloRate: 1.8,
        tremoloDepth: 0.08
    )

    /// Pure, glassy sine tone with minimal stereo spread.
    public static let pureSine = FreeSynthTimbre(
        harmonic2: 0,
        harmonic3: 0,
        harmonic4: 0,
        inharmonicRatio: 2.0,
        harmonicDecay: 0.50,
        detune: 0.0008,
        attackPitchBend: 0
    )
}

/// Musical scale helper for mapping screen positions, steps, or puzzle combos onto
/// harmonious MIDI notes and frequencies.
public struct FreeScale: Sendable, Equatable {
    /// Root MIDI note (`60` = C4, `48` = C3, `69` = A4 = 440 Hz).
    public var rootMIDI: Double
    /// Ascending semitone offsets within one octave (for example `[0, 2, 4, 7, 9]`).
    public var intervals: [Double]

    public init(rootMIDI: Double = 60, intervals: [Double]) {
        self.rootMIDI = rootMIDI
        self.intervals = intervals.isEmpty ? [0] : intervals
    }

    // MARK: - Built-in scales

    public static func majorPentatonic(rootMIDI: Double = 60) -> FreeScale {
        FreeScale(rootMIDI: rootMIDI, intervals: [0, 2, 4, 7, 9])
    }

    public static func minorPentatonic(rootMIDI: Double = 60) -> FreeScale {
        FreeScale(rootMIDI: rootMIDI, intervals: [0, 3, 5, 7, 10])
    }

    public static func major(rootMIDI: Double = 60) -> FreeScale {
        FreeScale(rootMIDI: rootMIDI, intervals: [0, 2, 4, 5, 7, 9, 11])
    }

    public static func lydian(rootMIDI: Double = 60) -> FreeScale {
        FreeScale(rootMIDI: rootMIDI, intervals: [0, 2, 4, 6, 7, 9, 11])
    }

    public static func dorian(rootMIDI: Double = 60) -> FreeScale {
        FreeScale(rootMIDI: rootMIDI, intervals: [0, 2, 3, 5, 7, 9, 10])
    }

    public static func hirajoshi(rootMIDI: Double = 60) -> FreeScale {
        FreeScale(rootMIDI: rootMIDI, intervals: [0, 2, 3, 7, 8])
    }

    // MARK: - Pitch mapping

    /// MIDI note number for `step` (wraps cleanly across arbitrary positive or negative octaves).
    public func midiNote(at step: Int) -> Double {
        let count = intervals.count
        let octave = Int(floor(Double(step) / Double(count)))
        let index = ((step % count) + count) % count
        return rootMIDI + Double(octave) * 12.0 + intervals[index]
    }

    /// Frequency in Hz for `step`.
    public func frequency(at step: Int) -> Double {
        Self.frequency(forMIDI: midiNote(at: step))
    }

    /// Builds a diatonic chord of MIDI notes by adding each offset in `degrees` to `step`.
    /// For example, on `.majorPentatonic`, `degrees: [0, 2, 4, 5]` gives a warm open add9 voicing.
    public func chordMIDI(from step: Int, degrees: [Int] = [0, 2, 4]) -> [Double] {
        degrees.map { midiNote(at: step + $0) }
    }

    /// Maps a normalised `0...1` coordinate onto a discrete step index in `0..<noteCount`.
    public func stepIndex(forFraction fraction: CGFloat, noteCount: Int) -> Int {
        guard noteCount > 1 else { return 0 }
        let clamped = min(max(fraction, 0), 1)
        return min(noteCount - 1, Int(clamped * CGFloat(noteCount)))
    }

    /// Converts a MIDI note number (`69` = A4) into Hz.
    public static func frequency(forMIDI midi: Double) -> Double {
        440.0 * pow(2.0, (midi - 69.0) / 12.0)
    }
}
