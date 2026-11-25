import AVFoundation
import Foundation
import os

struct AmbientLightAudioState: Sendable {
    var breathPhase: Float = 0
    var pulsePhase: Float = 0
    var pulseStrength: Float = 0.25
    var siliconOrder: Float = 0.4
    var carbonFluidity: Float = 0.9
    var tremor: Float = 0
    var droop: Float = 0
    var sleepDepth: Float = 0      // 0 at bedtime start -> 1 deep overnight (Theta -> Delta glide)
    var flowWeight: Float = 0
    var idleWeight: Float = 0
    var dragSpeed: Float = 0
    var panX: Float = 0            // -1 (left) ... +1 (right)
    var volume: Float = 0.40
    var pianoEnabled: Bool = true
    var pianoRate: Float = 0.30    // User personal baseline: 0 = very sparse, 1 = lively
    var organEnabled: Bool = true
    var organTone: Float = 0.42    // User personal baseline: 0 = deep warm bass, 1 = bright ethereal
    var airEnabled: Bool = true
    var airBrightness: Float = 0.45 // User personal baseline: 0 = warm night breeze, 1 = crisp cosmic air
    var warmthGene: Float = 0.45    // Learned local memory: 0 = crisp morning clarity, 1 = deep warm amber
    var cadenceGene: Float = 0.50   // Learned local memory: 0 = brisker cadence, 1 = slower meditative cadence
    var poiseGene: Float = 0.08     // Learned local memory: 0 = fresh companion, 1 = deep spacious resonance
    var enabled: Bool = false
}

/// Computes effective state-adapted acoustic parameters layered ON TOP of the user's personal instrument baselines
/// AND their learned local memory (`warmthGene`, `cadenceGene`, `poiseGene`).
struct AmbientLightAudioStateProfile: Equatable, Sendable {
    var pianoIntervalSeconds: Double
    var pianoBrightness: Float
    var pianoOctaveShift: Double
    var organToneEffective: Float
    var organGainScale: Float
    var airBrightnessEffective: Float
    var airGainScale: Float
    var entrainmentHz: Double
    var heartbeatGain: Float
    var emberChance: Float
    var reverbFeedback: Float

    static func resolve(
        userPianoRate: Float,
        userOrganTone: Float,
        userAirBrightness: Float,
        flowWeight: Float,
        tremor: Float,
        droop: Float,
        idleWeight: Float,
        sleepDepth: Float,
        calmDownProgress: Float,
        warmthGene: Float = 0.45,
        cadenceGene: Float = 0.50,
        poiseGene: Float = 0.08
    ) -> AmbientLightAudioStateProfile {
        let baseRate = Double(min(max(userPianoRate, 0), 1))
        let baseOrgan = min(max(userOrganTone, 0), 1)
        let baseAir = min(max(userAirBrightness, 0), 1)

        // Personal baseline interval gently colored by long-term learned cadenceGene (0.90x brisk -> 1.14x meditative)
        let cadenceScale = 0.90 + Double(min(max(cadenceGene, 0), 1)) * 0.24
        let baseInterval = 2.30 * pow(0.36 / 2.30, baseRate) * cadenceScale

        let anxiety = min(1.0, tremor * 1.35)
        let drowsy = min(1.0, droop * 1.25)
        let flow = min(1.0, flowWeight)
        let idle = min(1.0, idleWeight)
        // Warmth gene shifts timbre subtly: morning persona (+0.08 crisp), late-night persona (-0.10 warm velvet)
        let warmthTimbreShift = (0.45 - min(max(warmthGene, 0), 1)) * 0.18

        // 1. Piano tempo & register adapted relative to user's personal baseline
        var intervalScale: Double = 1.0
        intervalScale *= (1.0 - Double(flow) * 0.18)                                       // 心流: 1.22x crisper steady pulse
        intervalScale *= (1.0 + Double(anxiety) * (0.05 + Double(calmDownProgress) * 0.78)) // 急脉: progressively decelerates to soothe
        intervalScale *= (1.0 + Double(drowsy) * (0.85 + Double(sleepDepth) * 0.85))       // 余烬: slow lullaby spacing
        let pianoInterval = max(0.28, baseInterval * intervalScale)

        let pianoOctave: Double = drowsy > 0.45 ? 0.5 : 1.0
        let pianoBright = min(1.0, max(0.08, (0.54 + 0.24 * flow - 0.28 * anxiety - 0.42 * drowsy + warmthTimbreShift)))

        // 2. Organ tone & swell adapted relative to user's personal baseline + learned warmth
        let organTone = min(1.0, max(0.04, baseOrgan + 0.18 * flow - 0.26 * anxiety - 0.44 * drowsy + warmthTimbreShift))
        let organGain = (1.0 + 0.22 * flow + 0.16 * anxiety - 0.12 * drowsy) * (1.0 - idle * 0.82)

        // 3. Cosmic air frequency & presence adapted relative to user's personal baseline + learned warmth
        let airBright = min(1.0, max(0.04, baseAir + 0.16 * flow - 0.22 * anxiety - 0.46 * drowsy + warmthTimbreShift * 0.8))
        let airGain = (1.0 + 0.38 * anxiety + 0.14 * drowsy) * (1.0 - idle * 0.80)

        // 4. Embedded brainwave entrainment frequency (Hz)
        let beatHz: Double
        if drowsy > 0.35 {
            beatHz = 6.2 - Double(max(sleepDepth, drowsy * 0.45)) * 3.4 // θ (6.2 Hz) -> δ (2.8 Hz)
        } else if anxiety > 0.30 {
            beatHz = 11.5 - Double(calmDownProgress) * 3.5              // Iso-principle 11.5 -> 8.0 Hz Alpha
        } else if flow > 0.40 {
            beatHz = 11.2                                               // High-Alpha clarity
        } else if idle > 0.50 {
            beatHz = 7.6                                                // Quiet Alpha/Theta border
        } else {
            beatHz = 10.0                                               // Calm Alpha immersion
        }

        // 5. Subtle state-specific accents + learned poise spaciousness
        let heartbeatGain = (flow * 0.085 + anxiety * 0.03 * (1.0 - calmDownProgress)) * (1.0 - idle * 0.85)
        let emberChance = drowsy > 0.35 ? drowsy : 0
        let reverbFeedback: Float = 0.42 + min(max(poiseGene, 0), 1) * 0.10

        return AmbientLightAudioStateProfile(
            pianoIntervalSeconds: pianoInterval,
            pianoBrightness: pianoBright,
            pianoOctaveShift: pianoOctave,
            organToneEffective: organTone,
            organGainScale: organGain,
            airBrightnessEffective: airBright,
            airGainScale: airGain,
            entrainmentHz: beatHz,
            heartbeatGain: heartbeatGain,
            emberChance: emberChance,
            reverbFeedback: reverbFeedback
        )
    }
}

/// Real-time Interstellar ("Cornfield Chase"-inspired) felt-piano + breathing pipe-organ + cosmic-air synthesizer,
/// with brainwave entrainment (Alpha / Theta / Delta) woven directly into the musical swell & stereo undulation
/// rather than a separate buzzing sine tone. Zero audio asset files, zero dynamic allocation on the render thread.
final class AmbientLightAudio: @unchecked Sendable {
    static let shared = AmbientLightAudio()

    private let lock = OSAllocatedUnfairLock(initialState: AmbientLightAudioState())
    private var engine: AVAudioEngine?
    private var sourceNode: AVAudioSourceNode?
    private var isRunning = false

    private struct PianoVoice {
        var active: Bool = false
        var freq: Double = 440
        var phase1: Double = 0
        var phase2: Double = 0
        var phase3: Double = 0
        var env: Float = 0
        var attack: Float = 0
        var decayRate: Float = 0.99992
        var pan: Float = 0
        var brightness: Float = 0.5
    }

    private final class DSPState: @unchecked Sendable {
        var sampleRate: Double = 44_100
        var smoothGain: Float = 0
        var smoothDrag: Float = 0
        var smoothDroop: Float = 0
        var smoothSleepDepth: Float = 0
        var smoothTremor: Float = 0
        var smoothFlow: Float = 0
        var smoothSilicon: Float = 0.4
        var smoothIdle: Float = 0
        var smoothPan: Float = 0
        var smoothPianoMix: Float = 1
        var smoothOrganMix: Float = 1
        var smoothAirMix: Float = 1
        var smoothOrganTone: Float = 0.42
        var smoothAirBright: Float = 0.45

        // Iso-principle anxiety calming ramp (0 -> 1 over ~45 seconds)
        var calmDownProgress: Float = 0
        var calmBreathPhase: Double = 0 // 10-second 4s-in / 6s-out calming breath cycle

        // Embedded brainwave entrainment LFO (modulates organ swell & cosmic air undulation, zero raw buzz)
        var entrainmentPhase: Double = 0

        // Felt-piano / celesta arpeggio polyphony (6 voices, zero allocation)
        var voices: [PianoVoice] = Array(repeating: PianoVoice(), count: 6)
        var nextVoiceIdx: Int = 0
        var stepTimer: Double = 0
        var arpStep: Int = 0
        var barIndex: Int = 0

        // Warm Cathedral Pipe-Organ / Analog String Swell (root + fifth + octave + soft 12th)
        var orgPhaseRootL: Double = 0, orgPhaseRootR: Double = 0
        var orgPhaseFifth: Double = 0
        var orgPhaseOct: Double = 0
        var orgPhaseThird: Double = 0
        var orgPhaseSub: Double = 0
        var orgLpL: Float = 0, orgLpR: Float = 0

        // Soft velvet cosmic air & drag breeze
        var rngL: UInt64 = 0x9E3779B97F4A7C15
        var rngR: UInt64 = 0xBF58476D1CE4E5B9
        var airLp1L: Float = 0, airLp2L: Float = 0
        var airLp1R: Float = 0, airLp2R: Float = 0
        var dragBpL: Float = 0, dragBpR: Float = 0
        var dragShimmerEnv: Float = 0
        var subPulsePhase: Double = 0
        var emberEnv: Float = 0

        // Fixed-size lush stereo feedback delay (space reverb tail for Cornfield Chase spaciousness)
        private static let delayMask = 32767 // 32768 samples (~0.74s at 44.1kHz)
        var delayBufL: [Float] = Array(repeating: 0, count: 32768)
        var delayBufR: [Float] = Array(repeating: 0, count: 32768)
        var delayWriteIdx: Int = 0
        var revLpL: Float = 0, revLpR: Float = 0

        // Cornfield Chase-inspired meditative progression in A minor / Fmaj7 / G6 / Em7 (Hz):
        // Bar 0 (Am9):  A4(440), E5(659.25), B4(493.88), E5, C5(523.25), E5
        // Bar 1 (Fmaj7): A4(440), E5(659.25), C5(523.25), E5, F4(349.23), C5
        // Bar 2 (G6):   G4(392), D5(587.33), B4(493.88), D5, E5(659.25), D5
        // Bar 3 (Em7):  G4(392), D5(587.33), B4(493.88), E5, A4(440),    E5
        private static let arpBars: [[Double]] = [
            [440.00, 659.25, 493.88, 659.25, 523.25, 659.25],
            [440.00, 659.25, 523.25, 659.25, 349.23, 523.25],
            [392.00, 587.33, 493.88, 587.33, 659.25, 587.33],
            [392.00, 587.33, 493.88, 659.25, 440.00, 659.25]
        ]
        // Matching cathedral pipe-organ bass roots per bar: A2, F2, G2, E2
        private static let organRoots: [Double] = [110.00, 87.31, 98.00, 82.41]

        @inline(__always)
        func nextWhite(_ state: inout UInt64) -> Float {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            let bits = UInt32(truncatingIfNeeded: state >> 33)
            return (Float(bits) / Float(UInt32.max)) * 2.0 - 1.0
        }

        @inline(__always)
        func targetEntrainmentHz() -> Double {
            if smoothDroop > 0.35 {
                let depth = Double(max(smoothSleepDepth, smoothDroop * 0.45))
                return 6.2 - depth * 3.4 // Theta (6.2 Hz) -> Delta (2.8 Hz)
            }
            if smoothTremor > 0.30 {
                return 11.5 - Double(calmDownProgress) * 3.5 // Calming ramp -> 8.0 Hz Alpha
            }
            if smoothFlow > 0.40 { return 11.2 }
            if smoothIdle > 0.50 { return 7.6 }
            return 10.0 // Serene Alpha
        }

        @inline(__always)
        func triggerArpNote(profile: AmbientLightAudioStateProfile) {
            let bar = Self.arpBars[barIndex % Self.arpBars.count]
            let freq = bar[arpStep % bar.count] * profile.pianoOctaveShift
            let panSpread: Float = (arpStep % 2 == 0) ? -0.28 : 0.28
            let decay: Float = smoothDroop > 0.45 ? 0.999945 : (smoothFlow > 0.40 ? 0.999905 : 0.999928)

            var v = PianoVoice()
            v.active = true
            v.freq = freq
            v.env = 1.0
            v.attack = 0.0
            v.decayRate = decay
            v.pan = panSpread
            v.brightness = profile.pianoBrightness
            voices[nextVoiceIdx] = v
            nextVoiceIdx = (nextVoiceIdx + 1) % voices.count

            arpStep += 1
            if arpStep >= bar.count * 2 {
                arpStep = 0
                barIndex = (barIndex + 1) % Self.arpBars.count
            }
        }

        func renderFrame(state: AmbientLightAudioState) -> (Float, Float) {
            let sr = sampleRate
            let targetGain: Float = state.enabled ? min(max(state.volume, 0), 1) : 0
            smoothGain += (targetGain - smoothGain) * 0.00022
            if smoothGain < 0.00001 && targetGain == 0 {
                return (0, 0)
            }

            smoothDrag += (min(1, state.dragSpeed) - smoothDrag) * 0.0012
            smoothDroop += (state.droop - smoothDroop) * 0.00025
            smoothSleepDepth += (state.sleepDepth - smoothSleepDepth) * 0.00020
            smoothTremor += (state.tremor - smoothTremor) * 0.00045
            smoothFlow += (state.flowWeight - smoothFlow) * 0.00030
            smoothSilicon += (state.siliconOrder - smoothSilicon) * 0.00030
            smoothIdle += (state.idleWeight - smoothIdle) * 0.00030
            smoothPan += (min(max(state.panX, -0.75), 0.75) - smoothPan) * 0.0008
            smoothPianoMix += ((state.pianoEnabled ? 1.0 : 0.0) - smoothPianoMix) * 0.00045
            smoothOrganMix += ((state.organEnabled ? 1.0 : 0.0) - smoothOrganMix) * 0.00045
            smoothAirMix += ((state.airEnabled ? 1.0 : 0.0) - smoothAirMix) * 0.00045
            smoothOrganTone += (min(max(state.organTone, 0), 1) - smoothOrganTone) * 0.00045
            smoothAirBright += (min(max(state.airBrightness, 0), 1) - smoothAirBright) * 0.00045

            if smoothTremor > 0.30 {
                calmDownProgress = min(1.0, calmDownProgress + Float(1.0 / (45.0 * sr)))
            } else {
                calmDownProgress = max(0.0, calmDownProgress - Float(1.0 / (12.0 * sr)))
            }

            // 1. Breath envelope (visual breath normally; 4s-inhale / 6s-exhale calming breath during anxiety)
            let visualBreath = 0.5 + 0.5 * sin(state.breathPhase - 0.34 * sin(state.breathPhase))
            calmBreathPhase += (1.0 / (10.0 * sr))
            if calmBreathPhase >= 1.0 { calmBreathPhase -= 1.0 }
            let guideBreath: Float
            if calmBreathPhase < 0.40 {
                guideBreath = 0.5 - 0.5 * cos(Float(calmBreathPhase / 0.40) * .pi)
            } else {
                guideBreath = 0.5 + 0.5 * cos(Float((calmBreathPhase - 0.40) / 0.60) * .pi)
            }
            let anxietyBlend = min(1.0, smoothTremor * 1.35)
            let breath = visualBreath * (1.0 - anxietyBlend) + guideBreath * anxietyBlend

            // Compute state-adapted acoustic profile layered on top of user's custom instrument baselines + learned memory
            let profile = AmbientLightAudioStateProfile.resolve(
                userPianoRate: state.pianoRate,
                userOrganTone: smoothOrganTone,
                userAirBrightness: smoothAirBright,
                flowWeight: smoothFlow,
                tremor: smoothTremor,
                droop: smoothDroop,
                idleWeight: smoothIdle,
                sleepDepth: smoothSleepDepth,
                calmDownProgress: calmDownProgress,
                warmthGene: state.warmthGene,
                cadenceGene: state.cadenceGene,
                poiseGene: state.poiseGene
            )

            // 2. Embedded Brainwave Entrainment LFO (modulates organ swell & air undulation cleanly — zero raw buzz!)
            let beatHz = profile.entrainmentHz
            entrainmentPhase += (2.0 * Double.pi * beatHz) / sr
            if entrainmentPhase > 2.0 * Double.pi { entrainmentPhase -= 2.0 * Double.pi }
            let modL = Float(0.86 + 0.14 * sin(entrainmentPhase))
            let modR = Float(0.86 + 0.14 * sin(entrainmentPhase + 0.52))

            // 3. Cornfield Chase Felt-Piano Arpeggio Scheduler (user baseline + 5-state adaptation)
            stepTimer -= 1.0 / sr
            if stepTimer <= 0 {
                stepTimer = profile.pianoIntervalSeconds
                if smoothIdle < 0.55 && state.pianoEnabled {
                    triggerArpNote(profile: profile)
                }
            }

            // Synthesize active felt-piano voices (soft felt hammer attack + warm mellow decay so it immerses without grabbing focus)
            var pianoL: Float = 0
            var pianoR: Float = 0
            for i in 0..<voices.count where voices[i].active {
                let f = voices[i].freq
                voices[i].phase1 += (2.0 * Double.pi * f) / sr
                voices[i].phase2 += (2.0 * Double.pi * f * 2.0) / sr
                voices[i].phase3 += (2.0 * Double.pi * f * 3.0) / sr
                if voices[i].phase1 > 2.0 * Double.pi { voices[i].phase1 -= 2.0 * Double.pi }
                if voices[i].phase2 > 2.0 * Double.pi { voices[i].phase2 -= 2.0 * Double.pi }
                if voices[i].phase3 > 2.0 * Double.pi { voices[i].phase3 -= 2.0 * Double.pi }

                voices[i].attack = min(1.0, voices[i].attack + Float(1.0 / (0.022 * sr)))
                voices[i].env *= voices[i].decayRate
                let e = voices[i].attack * voices[i].env
                if e < 0.0005 {
                    voices[i].active = false
                    continue
                }
                let bright = voices[i].brightness * voices[i].env * 0.72
                let s1 = Float(sin(voices[i].phase1)) * 0.78
                let s2 = Float(sin(voices[i].phase2)) * (0.18 * bright)
                let s3 = Float(sin(voices[i].phase3)) * (0.05 * bright * bright)
                let sample = (s1 + s2 + s3) * e * 0.115 * smoothPianoMix
                let p = voices[i].pan
                pianoL += sample * (1.0 - p)
                pianoR += sample * (1.0 + p)
            }

            // 4. Interstellar Warm Cathedral Pipe-Organ Swell (adapted to state + embedded brainwave undulation)
            let organRoot = Self.organRoots[barIndex % Self.organRoots.count] * (smoothDroop > 0.5 ? 0.89 : 1.0)
            let detune = min(1.5, beatHz * 0.12)
            orgPhaseRootL += (2.0 * Double.pi * (organRoot - detune * 0.5)) / sr
            orgPhaseRootR += (2.0 * Double.pi * (organRoot + detune * 0.5)) / sr
            orgPhaseFifth += (2.0 * Double.pi * (organRoot * 1.498)) / sr
            orgPhaseOct   += (2.0 * Double.pi * (organRoot * 2.0)) / sr
            orgPhaseThird += (2.0 * Double.pi * (organRoot * 2.378)) / sr
            orgPhaseSub   += (2.0 * Double.pi * (organRoot * 0.5)) / sr
            if orgPhaseRootL > 2.0 * Double.pi { orgPhaseRootL -= 2.0 * Double.pi }
            if orgPhaseRootR > 2.0 * Double.pi { orgPhaseRootR -= 2.0 * Double.pi }
            if orgPhaseFifth > 2.0 * Double.pi { orgPhaseFifth -= 2.0 * Double.pi }
            if orgPhaseOct   > 2.0 * Double.pi { orgPhaseOct   -= 2.0 * Double.pi }
            if orgPhaseThird > 2.0 * Double.pi { orgPhaseThird -= 2.0 * Double.pi }
            if orgPhaseSub   > 2.0 * Double.pi { orgPhaseSub   -= 2.0 * Double.pi }

            let effOrganTone = profile.organToneEffective
            let hiOrgan = 0.30 + effOrganTone * 1.20
            let orgRawL = Float(sin(orgPhaseRootL)) * 0.42
                        + Float(sin(orgPhaseFifth)) * (0.22 * hiOrgan)
                        + Float(sin(orgPhaseOct)) * (0.16 * hiOrgan)
                        + Float(sin(orgPhaseThird)) * (0.08 * hiOrgan)
                        + Float(sin(orgPhaseSub)) * (0.24 * (1.2 - effOrganTone * 0.4))
            let orgRawR = Float(sin(orgPhaseRootR)) * 0.42
                        + Float(sin(orgPhaseFifth + 0.3)) * (0.22 * hiOrgan)
                        + Float(sin(orgPhaseOct - 0.25)) * (0.16 * hiOrgan)
                        + Float(sin(orgPhaseThird + 0.4)) * (0.08 * hiOrgan)
                        + Float(sin(orgPhaseSub)) * (0.24 * (1.2 - effOrganTone * 0.4))

            let orgCutoff: Float = (0.020 + 0.088 * effOrganTone) * (0.70 + 0.45 * breath)
            orgLpL += (orgRawL - orgLpL) * min(0.35, orgCutoff)
            orgLpR += (orgRawR - orgLpR) * min(0.35, orgCutoff)

            let idleAtten = 1.0 - smoothIdle * 0.78
            let orgSwell: Float = (0.055 + 0.065 * breath) * profile.organGainScale * smoothOrganMix
            let organL = orgLpL * orgSwell * modL
            let organR = orgLpR * orgSwell * modR

            // 5. Soft Cosmic Velvet Air & Breath Mist (adapted to state + embedded brainwave undulation)
            let wL = nextWhite(&rngL)
            let wR = nextWhite(&rngR)
            let airCut: Float = (0.010 + 0.072 * profile.airBrightnessEffective) * (0.72 + 0.48 * breath)
            airLp1L += (wL - airLp1L) * min(0.32, airCut)
            airLp2L += (airLp1L - airLp2L) * min(0.28, airCut * 0.82)
            airLp1R += (wR - airLp1R) * min(0.32, airCut)
            airLp2R += (airLp1R - airLp2R) * min(0.28, airCut * 0.82)
            let airGain: Float = (0.075 + 0.095 * breath) * profile.airGainScale * smoothAirMix
            let airL = airLp2L * airGain * modL
            let airR = airLp2R * airGain * modR

            // 6. State accents: soft grounded 60 BPM sub-pulse in Flow + distant hearth embers in Drowsy + drag breeze
            let pFract = state.pulsePhase - floor(state.pulsePhase)
            let lub = exp(-pow((pFract - 0.14) / 0.048, 2.0))
            let dub = 0.50 * exp(-pow((pFract - 0.29) / 0.065, 2.0))
            subPulsePhase += (2.0 * Double.pi * Double(46.0 + 14.0 * lub)) / sr
            if subPulsePhase > 2.0 * Double.pi { subPulsePhase -= 2.0 * Double.pi }
            let heartbeat = Float(sin(subPulsePhase)) * (lub + dub) * profile.heartbeatGain

            if profile.emberChance > 0.35 && abs(wL) > 0.9993 {
                emberEnv = min(0.50, emberEnv + 0.25 * profile.emberChance)
            }
            emberEnv *= 0.9966
            let emberPop = (wL - airLp1L) * emberEnv * 0.14 * smoothAirMix

            dragShimmerEnv += (smoothDrag * 0.85 - dragShimmerEnv) * 0.0025
            dragBpL += ((wL - airLp1L) - dragBpL) * 0.08
            dragBpR += ((wR - airLp1R) - dragBpR) * 0.08
            let dragL = dragBpL * 0.06 * dragShimmerEnv * smoothAirMix
            let dragR = dragBpR * 0.06 * dragShimmerEnv * smoothAirMix

            // 7. Spacious Stereo Feedback Delay / Cosmic Reverb Tail
            let readIdxL = (delayWriteIdx &- 15432) & Self.delayMask
            let readIdxR = (delayWriteIdx &- 21168) & Self.delayMask
            let tapL = delayBufL[readIdxL]
            let tapR = delayBufR[readIdxR]
            revLpL += (tapR - revLpL) * 0.22
            revLpR += (tapL - revLpR) * 0.22
            delayBufL[delayWriteIdx] = pianoL * 0.65 + organL * 0.25 + revLpL * profile.reverbFeedback
            delayBufR[delayWriteIdx] = pianoR * 0.65 + organR * 0.25 + revLpR * profile.reverbFeedback
            delayWriteIdx = (delayWriteIdx &+ 1) & Self.delayMask

            let mixL = (pianoL * 0.72 + tapL * 0.42) * idleAtten + organL + airL + heartbeat + emberPop + dragL
            let mixR = (pianoR * 0.72 + tapR * 0.42) * idleAtten + organR + airR + heartbeat + emberPop * 0.85 + dragR

            let panL = min(1.0, 1.0 - smoothPan * 0.32)
            let panR = min(1.0, 1.0 + smoothPan * 0.32)
            // Balanced perceptual curve (exponent 1.45): clearly audible below 50%, full & spacious at 100%.
            let master = pow(max(0, smoothGain), 1.45) * 0.56
            return (tanh(mixL * panL * master), tanh(mixR * panR * master))
        }
    }

    private let dsp = DSPState()

    func update(_ state: AmbientLightAudioState) {
        lock.withLock { $0 = state }
        if state.enabled && state.volume > 0.005 {
            startEngineIfNeeded()
        } else {
            pauseEngine()
        }
    }

    func pauseEngine() {
        lock.withLock { $0.enabled = false }
        guard isRunning, let engine else { return }
        engine.pause()
        isRunning = false
    }

    func stopAndTearDown() {
        lock.withLock { $0.enabled = false }
        if let engine {
            engine.stop()
            if let sourceNode { engine.detach(sourceNode) }
        }
        sourceNode = nil
        engine = nil
        isRunning = false
    }

    private func startEngineIfNeeded() {
        if isRunning, engine?.isRunning == true { return }
        if engine == nil {
            let eng = AVAudioEngine()
            let sampleRate = eng.outputNode.outputFormat(forBus: 0).sampleRate
            let resolvedRate = sampleRate > 8000 ? sampleRate : 44_100
            guard let format = AVAudioFormat(standardFormatWithSampleRate: resolvedRate, channels: 2) else { return }
            dsp.sampleRate = resolvedRate

            let stateLock = self.lock
            let dspRef = self.dsp
            let node = AVAudioSourceNode(format: format) { _, _, frameCount, audioBufferList -> OSStatus in
                let current = stateLock.withLock { $0 }
                let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
                guard abl.count >= 2,
                      let left = abl[0].mData?.assumingMemoryBound(to: Float.self),
                      let right = abl[1].mData?.assumingMemoryBound(to: Float.self) else {
                    return noErr
                }
                for frame in 0..<Int(frameCount) {
                    let (l, r) = dspRef.renderFrame(state: current)
                    left[frame] = l
                    right[frame] = r
                }
                return noErr
            }
            eng.attach(node)
            eng.connect(node, to: eng.mainMixerNode, format: format)
            self.engine = eng
            self.sourceNode = node
        }
        guard let engine else { return }
        do {
            try engine.start()
            isRunning = true
        } catch {
            isRunning = false
        }
    }

    /// Deterministic offline synthesis probe for unit testing without touching hardware audio devices.
    static func synthesizeTestFrames(state: AmbientLightAudioState, count: Int = 512) -> [(Float, Float)] {
        let testDSP = DSPState()
        testDSP.sampleRate = 44_100
        testDSP.smoothGain = state.enabled ? state.volume : 0
        var s = state
        var frames: [(Float, Float)] = []
        frames.reserveCapacity(count)
        for i in 0..<count {
            s.pulsePhase = state.pulsePhase + Float(i) / 44_100.0
            s.breathPhase = state.breathPhase + Float(i) * 0.0001
            frames.append(testDSP.renderFrame(state: s))
        }
        return frames
    }
}
