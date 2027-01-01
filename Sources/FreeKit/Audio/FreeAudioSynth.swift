//  FreeAudioSynth.swift
//  Declarative scales, ADSR envelopes, timbres, and voice handles for real-time
//  generative audio in FreeKit apps.

import CoreGraphics
import Foundation

/// Opaque handle to a live, sustaining real-time synthesizer voice started via
/// `FreeAudio.shared.noteOn(...)`.
///
/// Pass back to `FreeAudio.shared.noteOff(_:)`, `setVoicePitch(_:midi:glideSeconds:)`,
/// `setVoiceVolume(_:volume:glideSeconds:)`, `setVoiceBrightness(_:brightness:glideSeconds:)`,
/// or `setVoicePan(_:pan:)` to shape the note interactively while it plays.
public struct FreeAudioVoice: Hashable, Sendable {
    let id: UInt64
}

/// Output bus routing for real-time synth voices in `FreeAudio`.
///
/// - `.sfx`: foreground gameplay notes, chords, and interactive voices (default).
/// - `.bed`: continuous generative background music with independent fade-in/out gain
///   (`setBedVolume(_:fadeSeconds:)`), dedicated concert-hall reverb send (`bedReverb`),
///   subtle presence carving so gameplay cues stay clear, and an isolated voice pool so
///   long background tails never steal foreground gameplay voices.
public enum FreeAudioBus: UInt8, Sendable, Equatable {
    case sfx = 0
    case bed = 1
}

/// Procedural drum & percussion voices synthesized lazily by `FreeAudio.shared.playDrum(...)`.
///
/// Zero bundled audio files: every drum voice is generated procedurally at the active hardware
/// sample rate with velocity-responsive timbre tiers.
public enum FreeDrumVoice: String, CaseIterable, Sendable {
    /// Punchy warm bass drum (808/acoustic hybrid).
    case kick
    /// Crisp snare body with snappy high-passed wire burst.
    case snare
    /// Tight metallic closed hi-hat.
    case closedHat
    /// Shimmering open hi-hat wash.
    case openHat
    /// Layered multi-tap handclap.
    case clap
    /// Resonant pitched tom (vary `pitch` in `playDrum` for low/mid/high toms).
    case tom
    /// Crisp woody/metallic rimshot / clave.
    case rim
    /// Soft rhythmic shaker grain pulse.
    case shaker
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

    /// Punchy, grounded bass envelope that holds weight without muddying successive notes.
    public static let bass = FreeEnvelope(attack: 0.004, decay: 0.28, sustainLevel: 0.34, release: 0.36)

    /// Expressive sustaining lead envelope for continuous pitch-gliding voices.
    public static let lead = FreeEnvelope(attack: 0.022, decay: 0.32, sustainLevel: 0.78, release: 0.55)

    /// Lush bowed strings envelope with a silky swell and lingering hall tail.
    public static let strings = FreeEnvelope(attack: 0.28, decay: 0.60, sustainLevel: 0.80, release: 1.85)

    /// Warm polyphonic chord envelope that blooms immediately and rings smoothly.
    public static let chord = FreeEnvelope(attack: 0.014, decay: 0.55, sustainLevel: 0.36, release: 1.65)

    /// Two-stage acoustic piano decay (crisp hammer prompt settling into a warm singing tail).
    public static let piano = FreeEnvelope(attack: 0.006, decay: 0.55, sustainLevel: 0.28, release: 2.80)

    /// Pitch-weighted acoustic piano envelope where bass strings naturally ring longer than treble
    /// and `felt` (`0` = open concert grand, `1` = muted bedroom felt upright) softens the attack.
    public static func piano(
        pitchMIDI: Double,
        sustain: Double = 0.72,
        felt: Double = 0.55
    ) -> FreeEnvelope {
        let hz = FreeScale.frequency(forMIDI: pitchMIDI)
        let pitchFactor = min(max(260.0 / max(55.0, hz), 0.42), 1.85)
        let clampedSustain = min(max(sustain, 0), 1)
        let clampedFelt = min(max(felt, 0), 1)
        let attack = 0.004 + clampedFelt * 0.010
        let decay = min(0.85, max(0.22, 0.48 * pitchFactor))
        let sustainLevel = 0.22 + 0.24 * clampedSustain
        let release = min(6.5, max(0.95, 2.4 * pitchFactor * (0.55 + 0.85 * clampedSustain)))
        return FreeEnvelope(attack: attack, decay: decay, sustainLevel: sustainLevel, release: release)
    }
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
    /// Amplitude of a `0.5×` sub-octave sine layer (`0...0.8`) for deep bass and rich pads.
    public var subOctave: Double
    /// Blend (`0...1`) of warm saw-like harmonic richness mixed into the fundamental before
    /// the per-voice low-pass filter (`brightness`).
    public var sawMix: Double
    /// Initial low-pass filter openness (`0.05...1.0`, where `1.0` is wide open).
    /// Modulate live on sustaining voices via `FreeAudio.shared.setVoiceBrightness(...)`.
    public var brightness: Double
    /// Gentle resonant emphasis at the low-pass cutoff (`0...0.75`).
    public var filterResonance: Double
    /// Additional temporary filter opening on note attack (`0...0.85`), decaying back toward
    /// `brightness` over `filterEnvDecay` seconds (classic analog brass, Moog bass, plucked harp).
    public var filterEnvAmount: Double
    /// Decay time in seconds for `filterEnvAmount` (`>= 0.02`).
    public var filterEnvDecay: Double
    /// Smooth pitch vibrato rate in Hz (`0` disables vibrato).
    public var vibratoRate: Double
    /// Pitch vibrato depth as a fraction of frequency (`0...0.02`, e.g. `0.0045` for strings).
    public var vibratoDepth: Double
    /// Subtle filtered air / bow-rosin texture mixed into the voice (`0...0.35`).
    public var breathNoise: Double
    /// Blend (`0...1`) of a dual-formant vocal tract resonator morphing smoothly from a warm
    /// "Ooh" (low `brightness`) to an open "Aah" (high `brightness`).
    public var formantMix: Double
    /// When `true`, routes one-shot `playNote` / `playChord` calls through FreeKit's real-time
    /// Karplus–Strong plucked-string physical model (`brightness` shapes pick/wood damping).
    public var physicalString: Bool
    /// Short (~22 ms) band-passed felt hammer strike transient (`0...0.6`) that decays immediately
    /// after note contact, unlike continuous `breathNoise`. Gives piano presets realistic acoustic touch.
    public var hammerNoise: Double
    /// Acoustic piano string stiffness dispersion coefficient (`0...0.004`), stretching upper
    /// partials subtly upward (`f * n * sqrt(1 + B * n²)`) for warm acoustic piano shimmer.
    public var stringStiffness: Double

    public init(
        harmonic2: Double = 0.28,
        harmonic3: Double = 0.12,
        harmonic4: Double = 0.09,
        inharmonicRatio: Double = 4.0,
        harmonicDecay: Double = 0.35,
        detune: Double = 0.0020,
        attackPitchBend: Double = 0.008,
        tremoloRate: Double = 0,
        tremoloDepth: Double = 0,
        subOctave: Double = 0,
        sawMix: Double = 0,
        brightness: Double = 1.0,
        filterResonance: Double = 0,
        filterEnvAmount: Double = 0,
        filterEnvDecay: Double = 0.25,
        vibratoRate: Double = 0,
        vibratoDepth: Double = 0,
        breathNoise: Double = 0,
        formantMix: Double = 0,
        physicalString: Bool = false,
        hammerNoise: Double = 0,
        stringStiffness: Double = 0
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
        self.subOctave = min(max(subOctave, 0), 0.8)
        self.sawMix = min(max(sawMix, 0), 1.0)
        self.brightness = min(max(brightness, 0.05), 1.0)
        self.filterResonance = min(max(filterResonance, 0), 0.75)
        self.filterEnvAmount = min(max(filterEnvAmount, 0), 0.85)
        self.filterEnvDecay = max(0.02, filterEnvDecay)
        self.vibratoRate = max(0, vibratoRate)
        self.vibratoDepth = min(max(vibratoDepth, 0), 0.02)
        self.breathNoise = min(max(breathNoise, 0), 0.35)
        self.formantMix = min(max(formantMix, 0), 1.0)
        self.physicalString = physicalString
        self.hammerNoise = min(max(hammerNoise, 0), 0.6)
        self.stringStiffness = min(max(stringStiffness, 0), 0.004)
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

    /// Round, grounded sub-bass with gentle upper warmth and punchy attack settle.
    public static let deepBass = FreeSynthTimbre(
        harmonic2: 0.20,
        harmonic3: 0.06,
        harmonic4: 0,
        inharmonicRatio: 2.0,
        harmonicDecay: 0.24,
        detune: 0.0006,
        attackPitchBend: 0.014,
        subOctave: 0.52,
        sawMix: 0.22,
        brightness: 0.42
    )

    /// Expressive analog synth bass with warm filtered harmonics.
    public static let warmBass = FreeSynthTimbre(
        harmonic2: 0.26,
        harmonic3: 0.12,
        harmonic4: 0.04,
        inharmonicRatio: 4.0,
        harmonicDecay: 0.30,
        detune: 0.0014,
        attackPitchBend: 0.010,
        subOctave: 0.34,
        sawMix: 0.48,
        brightness: 0.52
    )

    /// Fluid, singing analog lead with gentle stereo chorus, vibrato, and resonant filter warmth.
    public static let analogLead = FreeSynthTimbre(
        harmonic2: 0.22,
        harmonic3: 0.10,
        harmonic4: 0.05,
        inharmonicRatio: 4.0,
        harmonicDecay: 1.40,
        detune: 0.0028,
        attackPitchBend: 0,
        tremoloRate: 4.2,
        tremoloDepth: 0.04,
        sawMix: 0.62,
        brightness: 0.54,
        filterResonance: 0.26,
        filterEnvAmount: 0.18,
        filterEnvDecay: 0.22,
        vibratoRate: 5.1,
        vibratoDepth: 0.0038
    )

    /// Airy harp / muted synth pluck for rhythmic arpeggios and shimmering melodies.
    public static let softPluck = FreeSynthTimbre(
        harmonic2: 0.30,
        harmonic3: 0.15,
        harmonic4: 0.10,
        inharmonicRatio: 4.0,
        harmonicDecay: 0.20,
        detune: 0.0016,
        attackPitchBend: 0.009,
        sawMix: 0.28,
        brightness: 0.52,
        filterResonance: 0.18,
        filterEnvAmount: 0.40,
        filterEnvDecay: 0.14
    )

    /// Lush bowed string ensemble with warm stereo chorus, woody filter, gentle vibrato, and bow air.
    public static let warmStrings = FreeSynthTimbre(
        harmonic2: 0.28,
        harmonic3: 0.16,
        harmonic4: 0.06,
        inharmonicRatio: 2.0,
        harmonicDecay: 2.40,
        detune: 0.0044,
        attackPitchBend: 0,
        subOctave: 0.18,
        sawMix: 0.82,
        brightness: 0.48,
        filterResonance: 0.18,
        filterEnvAmount: 0.16,
        filterEnvDecay: 0.55,
        vibratoRate: 4.9,
        vibratoDepth: 0.0046,
        breathNoise: 0.055
    )

    /// Warm Juno/Prophet-style polyphonic chord synth with lush stereo width and velvety filter bloom.
    public static let polySynth = FreeSynthTimbre(
        harmonic2: 0.24,
        harmonic3: 0.11,
        harmonic4: 0.05,
        inharmonicRatio: 2.0,
        harmonicDecay: 0.90,
        detune: 0.0036,
        attackPitchBend: 0.003,
        tremoloRate: 2.2,
        tremoloDepth: 0.04,
        subOctave: 0.16,
        sawMix: 0.72,
        brightness: 0.44,
        filterResonance: 0.24,
        filterEnvAmount: 0.34,
        filterEnvDecay: 0.34
    )

    /// Fat Moog-inspired analog bass with sub weight and punchy resonant filter envelope.
    public static let moogBass = FreeSynthTimbre(
        harmonic2: 0.22,
        harmonic3: 0.08,
        harmonic4: 0,
        inharmonicRatio: 2.0,
        harmonicDecay: 0.32,
        detune: 0.0012,
        attackPitchBend: 0.012,
        subOctave: 0.58,
        sawMix: 0.68,
        brightness: 0.32,
        filterResonance: 0.32,
        filterEnvAmount: 0.42,
        filterEnvDecay: 0.16
    )

    /// Crisp acoustic harp / nylon-string pluck with bright initial sparkle melting into warm body.
    public static let acousticHarp = FreeSynthTimbre(
        harmonic2: 0.32,
        harmonic3: 0.18,
        harmonic4: 0.12,
        inharmonicRatio: 4.0,
        harmonicDecay: 0.24,
        detune: 0.0014,
        attackPitchBend: 0.010,
        sawMix: 0.42,
        brightness: 0.46,
        filterResonance: 0.20,
        filterEnvAmount: 0.46,
        filterEnvDecay: 0.12
    )

    /// Breathy, expressive wooden flute with soft air texture and singing vibrato.
    public static let airFlute = FreeSynthTimbre(
        harmonic2: 0.16,
        harmonic3: 0.04,
        harmonic4: 0,
        inharmonicRatio: 2.0,
        harmonicDecay: 1.20,
        detune: 0.0012,
        attackPitchBend: 0.006,
        sawMix: 0.12,
        brightness: 0.62,
        filterResonance: 0.12,
        filterEnvAmount: 0.18,
        filterEnvDecay: 0.18,
        vibratoRate: 5.4,
        vibratoDepth: 0.0052,
        breathNoise: 0.11
    )

    /// Warm, mellow Karplus–Strong nylon-string acoustic guitar pluck.
    public static let nylonGuitar = FreeSynthTimbre(
        harmonic2: 0.18,
        harmonic3: 0.06,
        harmonic4: 0,
        harmonicDecay: 0.30,
        detune: 0.0010,
        attackPitchBend: 0,
        brightness: 0.38,
        physicalString: true
    )

    /// Crisp, warm Karplus–Strong steel-string acoustic guitar pluck.
    public static let steelGuitar = FreeSynthTimbre(
        harmonic2: 0.24,
        harmonic3: 0.12,
        harmonic4: 0,
        harmonicDecay: 0.40,
        detune: 0.0012,
        attackPitchBend: 0,
        brightness: 0.62,
        physicalString: true
    )

    /// Soft, ethereal vocal choir pad morphing organically from "Ooh" to "Aah" with `brightness`.
    public static let vocalChoir = FreeSynthTimbre(
        harmonic2: 0.30,
        harmonic3: 0.16,
        harmonic4: 0.08,
        inharmonicRatio: 2.0,
        harmonicDecay: 3.00,
        detune: 0.0046,
        attackPitchBend: 0,
        subOctave: 0.14,
        sawMix: 0.90,
        brightness: 0.42,
        filterResonance: 0.10,
        vibratoRate: 4.7,
        vibratoDepth: 0.0044,
        breathNoise: 0.075,
        formantMix: 0.88
    )

    /// Intimate muted bedroom felt upright piano with soft hammer contact, warm detuned trichord
    /// unison, stretched acoustic string dispersion, and velvety low-pass body bloom.
    public static let feltPiano = FreeSynthTimbre(
        harmonic2: 0.46,
        harmonic3: 0.22,
        harmonic4: 0.10,
        inharmonicRatio: 4.0,
        harmonicDecay: 0.85,
        detune: 0.0020,
        attackPitchBend: 0.002,
        sawMix: 0.32,
        brightness: 0.34,
        filterResonance: 0.06,
        filterEnvAmount: 0.28,
        filterEnvDecay: 0.34,
        hammerNoise: 0.22,
        stringStiffness: 0.00038
    )

    /// Warm character upright piano sitting halfway between muted felt and open concert grand.
    public static let uprightPiano = FreeSynthTimbre(
        harmonic2: 0.50,
        harmonic3: 0.26,
        harmonic4: 0.14,
        inharmonicRatio: 4.0,
        harmonicDecay: 1.05,
        detune: 0.0028,
        attackPitchBend: 0.002,
        sawMix: 0.38,
        brightness: 0.44,
        filterResonance: 0.08,
        filterEnvAmount: 0.34,
        filterEnvDecay: 0.38,
        hammerNoise: 0.19,
        stringStiffness: 0.00044
    )

    /// Open, resonant concert grand piano with crisp hammer articulation and singing upper overtones.
    public static let concertPiano = FreeSynthTimbre(
        harmonic2: 0.52,
        harmonic3: 0.28,
        harmonic4: 0.16,
        inharmonicRatio: 4.0,
        harmonicDecay: 1.25,
        detune: 0.0015,
        attackPitchBend: 0.0015,
        sawMix: 0.44,
        brightness: 0.56,
        filterResonance: 0.08,
        filterEnvAmount: 0.38,
        filterEnvDecay: 0.46,
        hammerNoise: 0.15,
        stringStiffness: 0.00024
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

    public static func minor(rootMIDI: Double = 60) -> FreeScale {
        FreeScale(rootMIDI: rootMIDI, intervals: [0, 2, 3, 5, 7, 8, 10])
    }

    public static func mixolydian(rootMIDI: Double = 60) -> FreeScale {
        FreeScale(rootMIDI: rootMIDI, intervals: [0, 2, 4, 5, 7, 9, 10])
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
