import Foundation
import simd

enum AmbientLightState: String, CaseIterable, Codable, Identifiable, Sendable {
    case calm = "深息"
    case flow = "心流"
    case restless = "急脉"
    case drowsy = "余烬"
    case idle = "暂眠"

    var id: String { rawValue }

    var localizedTitle: String {
        switch self {
        case .calm: return L("深息")
        case .flow: return L("心流")
        case .restless: return L("急脉")
        case .drowsy: return L("余烬")
        case .idle: return L("暂眠")
        }
    }

    var summary: String {
        switch self {
        case .calm: return L("空灵深呼吸，α 波（~10 Hz）轻盈沉浸")
        case .flow: return L("沉稳双峰脉搏，碳硅共振与清晰专注（~11.2 Hz）")
        case .restless: return L("焦躁感知，声音渐进降频至 8 Hz α 波带你静下来")
        case .drowsy: return L("晚间 21:00 起渐入余烬，θ→δ 波柔和助眠")
        case .idle: return L("短暂离席时收拢为极静的光子微核")
        }
    }
}

enum AmbientLightPresence: String, CaseIterable, Codable, Identifiable, Sendable {
    case subtle = "隐约"
    case balanced = "适中"
    case warm = "温暖"

    var id: String { rawValue }

    var localizedTitle: String {
        switch self {
        case .subtle: return L("隐约")
        case .balanced: return L("适中")
        case .warm: return L("温暖")
        }
    }

    var intensityMultiplier: Float {
        switch self {
        case .subtle: return 0.78
        case .balanced: return 1.0
        case .warm: return 1.20
        }
    }

    var scaleMultiplier: Float {
        switch self {
        case .subtle: return 0.84
        case .balanced: return 1.00
        case .warm: return 1.18
        }
    }
}

enum AmbientLightDragMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case directCore = "direct-core"
    case optionOnly = "option-only"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .directCore: return L("直接拖拽光核")
        case .optionOnly: return L("全穿透（按住 ⌥ 拖动）")
        }
    }

    var detail: String {
        switch self {
        case .directCore: return L("外围光晕始终点击穿透，按住中心光核可来回拖拽安放")
        case .optionOnly: return L("日常 100% 点击穿透并轻柔避让光标，按住 ⌥ 键时可拖动换位")
        }
    }
}

struct AmbientLightDailySummary: Codable, Equatable, Sendable {
    var dayKey: String
    var activeSeconds: Double
    var calmSeconds: Double
    var restlessSeconds: Double
    var lateNightSeconds: Double
}

struct AmbientLightProfile: Codable, Equatable, Sendable {
    static let currentVersion = 1
    static let maxRetainedDays = 90

    var version: Int = currentVersion
    var createdAt: Date = Date()
    var totalActiveSeconds: Double = 0
    /// 0 = morning ivory/jade coolness, 1 = deep late-night pine-amber warmth.
    var warmthGene: Double = 0.45
    /// 0 = brisk creative cadence, 1 = deep slow meditative cadence.
    var cadenceGene: Double = 0.5
    /// 0 = shy newcomer, 1 = poised long-term companion.
    var poiseGene: Double = 0.08
    var recentDays: [AmbientLightDailySummary] = []

    var companionDays: Int { max(1, recentDays.count) }

    /// Poetic 3-dimension summary reflecting the light's learned local temperament (no gamey numbers).
    var temperamentSummary: String {
        let warmthText: String
        if warmthGene < 0.35 { warmthText = L("晨雾清润") }
        else if warmthGene > 0.62 { warmthText = L("暖琥珀") }
        else { warmthText = L("温润香槟") }

        let cadenceText: String
        if cadenceGene > 0.62 { cadenceText = L("缓息从容") }
        else if cadenceGene < 0.38 { cadenceText = L("轻快灵动") }
        else { cadenceText = L("呼吸匀净") }

        let poiseText: String
        if poiseGene > 0.65 { poiseText = L("深厚默契") }
        else if poiseGene > 0.25 { poiseText = L("渐生熟稔") }
        else { poiseText = L("初见相伴") }

        return "\(warmthText) · \(cadenceText) · \(poiseText)"
    }

    mutating func recordSample(
        duration: TimeInterval,
        state: AmbientLightState,
        lateNightWeight: Double,
        at now: Date,
        calendar: Calendar = .current
    ) {
        guard duration > 0, duration <= 60 else { return }
        if state == .idle { return }

        let key = Self.dayKey(for: now, calendar: calendar)
        totalActiveSeconds += duration

        if let index = recentDays.lastIndex(where: { $0.dayKey == key }) {
            recentDays[index].activeSeconds += duration
            if state == .calm || state == .flow { recentDays[index].calmSeconds += duration }
            if state == .restless { recentDays[index].restlessSeconds += duration }
            if lateNightWeight > 0.35 { recentDays[index].lateNightSeconds += duration }
        } else {
            recentDays.append(AmbientLightDailySummary(
                dayKey: key,
                activeSeconds: duration,
                calmSeconds: (state == .calm || state == .flow) ? duration : 0,
                restlessSeconds: state == .restless ? duration : 0,
                lateNightSeconds: lateNightWeight > 0.35 ? duration : 0
            ))
            if recentDays.count > Self.maxRetainedDays {
                recentDays.removeFirst(recentDays.count - Self.maxRetainedDays)
            }
        }

        // Slow exponential moving averages so both visual & acoustic personality shift subtly over weeks.
        let alpha = min(0.008, duration / 18_000.0)
        let hour = calendar.component(.hour, from: now)
        let circadianWarmth: Double
        if lateNightWeight > 0.2 {
            circadianWarmth = 0.72 + 0.28 * lateNightWeight
        } else if hour >= 5 && hour < 11 {
            circadianWarmth = 0.14
        } else if hour >= 18 {
            circadianWarmth = 0.72
        } else {
            circadianWarmth = 0.46
        }
        warmthGene = Self.clamp01(warmthGene + (circadianWarmth - warmthGene) * alpha)

        let targetCadence: Double = (state == .calm || state == .flow) ? 0.85 : (state == .restless ? 0.18 : 0.65)
        cadenceGene = Self.clamp01(cadenceGene + (targetCadence - cadenceGene) * alpha)

        // Poise grows gently over ~30 hours of companionship across days.
        let poiseTarget = min(1.0, totalActiveSeconds / (30.0 * 3600.0))
        poiseGene = Self.clamp01(max(poiseGene, poiseTarget))
    }

    static func dayKey(for date: Date, calendar: Calendar = .current) -> String {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", comps.year ?? 2026, comps.month ?? 1, comps.day ?? 1)
    }

    private static func clamp01(_ value: Double) -> Double {
        min(max(value, 0), 1)
    }
}

struct AmbientLightMoodWeights: Equatable, Sendable {
    var calm: Double = 1.0
    var flow: Double = 0.0
    var restless: Double = 0.0
    var drowsy: Double = 0.0
    var idle: Double = 0.0

    var dominant: AmbientLightState {
        if idle >= 0.55 { return .idle }
        if drowsy >= 0.52 && restless < 0.65 { return .drowsy }
        if restless >= 0.48 { return .restless }
        if flow >= 0.50 { return .flow }
        return .calm
    }

    static func pure(_ state: AmbientLightState) -> AmbientLightMoodWeights {
        switch state {
        case .calm: return AmbientLightMoodWeights(calm: 1, flow: 0, restless: 0, drowsy: 0, idle: 0)
        case .flow: return AmbientLightMoodWeights(calm: 0, flow: 1, restless: 0, drowsy: 0, idle: 0)
        case .restless: return AmbientLightMoodWeights(calm: 0, flow: 0, restless: 1, drowsy: 0, idle: 0)
        case .drowsy: return AmbientLightMoodWeights(calm: 0, flow: 0, restless: 0, drowsy: 1, idle: 0)
        case .idle: return AmbientLightMoodWeights(calm: 0, flow: 0, restless: 0, drowsy: 0, idle: 1)
        }
    }
}

struct AmbientLightSignals: Equatable, Sendable {
    var now: Date
    var appSwitchesInLastMinute: Int
    var continuousFocusSeconds: TimeInterval
    var idleSeconds: TimeInterval
    var pointerSpeedPtPerSec: Double
    var continuousOnlineSeconds: TimeInterval
}

struct AmbientLightStateEngine: Sendable {
    private(set) var weights = AmbientLightMoodWeights()

    /// Evening wind-down & sleep weight: ramps over 60 min from `bedtimeStartHour` (default 21:00),
    /// holds overnight until 05:00, and fades out 05:00 -> 06:00.
    static func lateNightWeight(at date: Date, calendar: Calendar = .current, bedtimeStartHour: Int = 21) -> Double {
        let startHour = min(max(bedtimeStartHour, 19), 23)
        let startMin = Double(startHour * 60)
        let comps = calendar.dateComponents([.hour, .minute], from: date)
        let minutes = Double((comps.hour ?? 12) * 60 + (comps.minute ?? 0))
        if minutes >= startMin {
            return min(1.0, (minutes - startMin) / 60.0)
        } else if minutes < 5 * 60 {
            return 1.0
        } else if minutes < 6 * 60 {
            return max(0.0, 1.0 - (minutes - 5 * 60) / 60.0)
        }
        return 0.0
    }

    /// Progressive overnight sleep depth (0 at bedtime start -> 1 after 2 hours into wind-down)
    /// used to glide audio entrainment smoothly from Theta (6 Hz) toward Delta (2.8 Hz).
    static func sleepDepth(at date: Date, calendar: Calendar = .current, bedtimeStartHour: Int = 21) -> Double {
        let startHour = min(max(bedtimeStartHour, 19), 23)
        let comps = calendar.dateComponents([.hour, .minute], from: date)
        let minutes = Double((comps.hour ?? 12) * 60 + (comps.minute ?? 0))
        let startMin = Double(startHour * 60)
        if minutes >= startMin {
            return min(1.0, max(0.0, (minutes - startMin) / 120.0))
        } else if minutes < 5 * 60 {
            return 1.0
        } else if minutes < 6 * 60 {
            return max(0.0, 1.0 - (minutes - 5 * 60) / 60.0)
        }
        return 0.0
    }

    mutating func evaluate(
        signals: AmbientLightSignals,
        dt: TimeInterval,
        calendar: Calendar = .current,
        bedtimeStartHour: Int = 21
    ) -> AmbientLightMoodWeights {
        let lateNight = Self.lateNightWeight(at: signals.now, calendar: calendar, bedtimeStartHour: bedtimeStartHour)

        // Idle target ramps between 180s and 300s of no input.
        let targetIdle = clamp01((signals.idleSeconds - 180.0) / 120.0)

        // Restless target requires genuinely frantic app switching (>= 6 switches/min) so normal work stays calm.
        let switchStress = clamp01(Double(max(0, signals.appSwitchesInLastMinute - 5)) / 6.0)
        let pointerStress = clamp01((signals.pointerSpeedPtPerSec - 2200.0) / 2400.0)
        let rawRestless = clamp01(switchStress * 0.88 + pointerStress * 0.22)
        let targetRestless = rawRestless * (1.0 - targetIdle)

        // Drowsy target activates late at night, strengthened by continuous awake stretch.
        let fatigueBoost = 0.68 + 0.32 * clamp01(signals.continuousOnlineSeconds / (90.0 * 60.0))
        let targetDrowsy = lateNight * fatigueBoost * (1.0 - targetIdle * 0.7) * (1.0 - targetRestless * 0.45)

        // Flow target activates after sustained uninterrupted focus (>= 7 min) with low switching and active presence.
        let focusDepth = clamp01((signals.continuousFocusSeconds - 300.0) / 300.0)
        let targetFlow = focusDepth * (1.0 - targetIdle) * (1.0 - targetRestless) * (1.0 - targetDrowsy * 0.65)

        let targetCalm = clamp01(1.0 - max(targetIdle, max(targetRestless, max(targetDrowsy, targetFlow))))

        // Smooth asymmetric smoothing: rises steadily, relaxes gently (no abrupt jitter).
        let step = clamp01(dt / 4.5)
        weights.idle += (targetIdle - weights.idle) * step
        weights.restless += (targetRestless - weights.restless) * clamp01(dt / (targetRestless > weights.restless ? 3.0 : 8.0))
        weights.drowsy += (targetDrowsy - weights.drowsy) * clamp01(dt / 6.0)
        weights.flow += (targetFlow - weights.flow) * clamp01(dt / 5.5)
        weights.calm += (targetCalm - weights.calm) * step

        return weights
    }

    private func clamp01(_ value: Double) -> Double {
        min(max(value, 0), 1)
    }
}

struct AmbientLightVisualParams: Equatable, Sendable {
    var coreColor: SIMD3<Float>
    var carbonColor: SIMD3<Float>
    var siliconColor: SIMD3<Float>
    var breathPeriod: Float
    var pulseRateHz: Float
    var pulseStrength: Float
    var siliconOrder: Float
    var carbonFluidity: Float
    var tremor: Float
    var droop: Float
    var scale: Float
    var opacity: Float
    var targetFPS: Int

    static func resolve(
        weights: AmbientLightMoodWeights,
        profile: AmbientLightProfile,
        presence: AmbientLightPresence,
        isDarkAppearance: Bool,
        dodgeFactor: Float,
        isDragging: Bool,
        reduceMotion: Bool,
        isLowPowerMode: Bool
    ) -> AmbientLightVisualParams {
        let wCalm = Float(weights.calm)
        let wFlow = Float(weights.flow)
        let wRestless = Float(weights.restless)
        let wDrowsy = Float(weights.drowsy)
        let wIdle = Float(weights.idle)
        let total = max(0.001, wCalm + wFlow + wRestless + wDrowsy + wIdle)

        // Analogous luminous warmth arc for calm (morning champagne -> evening honey-amber) + bioluminescent green silicon points.
        let gene = Float(profile.warmthGene)
        let calmCore = mix(SIMD3<Float>(1.00, 0.98, 0.91), SIMD3<Float>(1.00, 0.94, 0.80), t: gene)
        let calmCarbon = mix(SIMD3<Float>(1.00, 0.78, 0.42), SIMD3<Float>(0.98, 0.62, 0.24), t: gene)
        let calmSilicon = mix(SIMD3<Float>(0.22, 0.92, 0.54), SIMD3<Float>(0.34, 0.94, 0.58), t: gene)

        // Flow: luminous pearl-gold carbon heart in harmonic resonance with crisp emerald-green silicon lattice & light points.
        let flowCore = SIMD3<Float>(1.00, 0.99, 0.95)
        let flowCarbon = SIMD3<Float>(1.00, 0.74, 0.38)
        let flowSilicon = SIMD3<Float>(0.18, 0.95, 0.56)

        // Restless: taut white-coral heart, electric vermilion carbon strands, high-frequency violet-cyan silicon phase shift.
        let restlessCore = SIMD3<Float>(1.00, 0.96, 0.94)
        let restlessCarbon = SIMD3<Float>(1.00, 0.40, 0.32)
        let restlessSilicon = SIMD3<Float>(0.76, 0.44, 1.00)

        // Drowsy: molten hearth-amber carbon ember, silicon lattice nearly dissolved into warm smoke.
        let drowsyCore = SIMD3<Float>(1.00, 0.82, 0.46)
        let drowsyCarbon = SIMD3<Float>(0.94, 0.44, 0.14)
        let drowsySilicon = SIMD3<Float>(0.72, 0.34, 0.14)

        // Idle: quiet moonstone-pearl core with faint silver-blue photonic nodes.
        let idleCore = SIMD3<Float>(0.92, 0.95, 1.00)
        let idleCarbon = SIMD3<Float>(0.68, 0.74, 0.84)
        let idleSilicon = SIMD3<Float>(0.46, 0.72, 0.96)

        let core = (calmCore * wCalm + flowCore * wFlow + restlessCore * wRestless + drowsyCore * wDrowsy + idleCore * wIdle) / total
        var carbon = (calmCarbon * wCalm + flowCarbon * wFlow + restlessCarbon * wRestless + drowsyCarbon * wDrowsy + idleCarbon * wIdle) / total
        var silicon = (calmSilicon * wCalm + flowSilicon * wFlow + restlessSilicon * wRestless + drowsySilicon * wDrowsy + idleSilicon * wIdle) / total

        // On light desktops, keep carbon warm-rich and green light points vivid & crisp on pure white.
        if !isDarkAppearance {
            carbon *= SIMD3<Float>(0.94, 0.82, 0.78)
            silicon *= SIMD3<Float>(0.76, 0.92, 0.78)
        }

        let baseCalmPeriod = Float(5.0 + profile.cadenceGene * 1.8)
        let breathPeriod = (baseCalmPeriod * wCalm + 4.4 * wFlow + 1.85 * wRestless + 8.2 * wDrowsy + 7.4 * wIdle) / total

        // Heartbeat pulse rate (Hz) & prominence: calm=subtle breath-synced, flow=steady 62 BPM lub-dub, restless=rapid 108 BPM, drowsy=slow 44 BPM.
        let pulseRateHz = (0.78 * wCalm + 1.04 * wFlow + 1.82 * wRestless + 0.72 * wDrowsy + 0.55 * wIdle) / total
        let pulseStrength = reduceMotion ? 0 : (0.22 * wCalm + 0.88 * wFlow + 1.00 * wRestless + 0.32 * wDrowsy + 0.14 * wIdle) / total

        // Structural balance between silicon lattice order & carbon organic helix fluidity.
        let siliconOrder = (0.38 * wCalm + 0.95 * wFlow + 0.82 * wRestless + 0.10 * wDrowsy + 0.62 * wIdle) / total
        let carbonFluidity = (0.92 * wCalm + 0.88 * wFlow + 0.78 * wRestless + 0.95 * wDrowsy + 0.30 * wIdle) / total

        let tremor = reduceMotion ? 0 : min(1, wRestless * 0.95)
        let droop = min(1, wDrowsy * 0.88 + wIdle * 0.25)

        let baseScale = (1.0 * wCalm + 1.04 * wFlow + 0.92 * wRestless + 0.88 * wDrowsy + 0.70 * wIdle) / total
        let dragLift: Float = isDragging ? 1.08 : 1.0
        let scale = baseScale * presence.scaleMultiplier * dragLift

        let stateOpacity = (0.94 * wCalm + 0.98 * wFlow + 0.98 * wRestless + 0.76 * wDrowsy + 0.52 * wIdle) / total
        let dodgeDim: Float = isDragging ? 1.0 : (1.0 - dodgeFactor * 0.72)
        let opacity = min(1.0, stateOpacity * presence.intensityMultiplier * dodgeDim)

        let targetFPS: Int
        if reduceMotion {
            targetFPS = 4
        } else if isDragging || dodgeFactor > 0.05 {
            targetFPS = isLowPowerMode ? 60 : 120
        } else if wRestless >= 0.42 || wFlow >= 0.48 {
            targetFPS = isLowPowerMode ? 30 : 60
        } else if wIdle >= 0.55 || wDrowsy >= 0.52 {
            targetFPS = 24
        } else {
            targetFPS = isLowPowerMode ? 24 : 30
        }

        return AmbientLightVisualParams(
            coreColor: core,
            carbonColor: carbon,
            siliconColor: silicon,
            breathPeriod: max(1.4, breathPeriod),
            pulseRateHz: pulseRateHz,
            pulseStrength: pulseStrength,
            siliconOrder: siliconOrder,
            carbonFluidity: carbonFluidity,
            tremor: tremor,
            droop: droop,
            scale: scale,
            opacity: opacity,
            targetFPS: targetFPS
        )
    }

    private static func mix(_ a: SIMD3<Float>, _ b: SIMD3<Float>, t: Float) -> SIMD3<Float> {
        let clamped = min(max(t, 0), 1)
        return a + (b - a) * clamped
    }
}
