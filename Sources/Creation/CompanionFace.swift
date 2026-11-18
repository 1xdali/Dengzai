import AppKit

/// Spherical eye projection, gaze noise and state poses ported from jeremy-prt/bloub.
/// Copyright (c) 2026 Jérémy Perret (MIT). Notice: OpenSourceCredits.swift.
enum CompanionFace {
    struct Pose {
        var yaw = 28.49, pitch = 28.62, roll = -13.0
        var split = 15.46, width = 0.186, height = 0.412
    }
    struct Eye {
        let x: Double, y: Double
        let a: Double, b: Double, c: Double, d: Double
        let depth: Double, width: Double, height: Double
    }
    struct Frame {
        let eyes: [Eye]
        let lid: Double
        let yaw: Double, pitch: Double
    }

    private static func clamp(_ x: Double) -> Double { min(1, max(0, x)) }
    private static func noise(_ time: Double, _ period: Double, _ seed: Double) -> Double {
        let p = time / period * .pi * 2
        return 0.55 * sin(p + seed) + 0.3 * sin(2 * p + seed * 1.7 + 1.1)
            + 0.15 * sin(3 * p + seed * 2.3 + 2.4)
    }

    private static func pose(_ index: Int, _ local: Double) -> Pose {
        switch index {
        case 1: return Pose(yaw: 6.92, pitch: -21.96, roll: 11.6, split: 18.43, width: 0.356, height: 0.875)
        case 2: return Pose(yaw: 19.97, pitch: 26.01, roll: -17.1, split: 11.07, width: 0.164, height: 0.385)
        case 3: return Pose(yaw: -21.94, pitch: -5.82, roll: -12.2, split: 18.89, width: 0.25, height: 0.498)
        case 4: return Pose(yaw: 23.11, pitch: 24.42, roll: -13.3, split: 13.37, width: 0.177, height: 0.411)
        case 5: return Pose(yaw: -5.37, pitch: 4.55, roll: 6.7, split: 16.25, width: 0.236, height: 0.464)
        case 6: return Pose(yaw: 12, pitch: -8, roll: -6, split: 15, width: 0.18, height: 0.34)
        case 7:
            // The eyes sweep around the sphere independently of its silhouette.
            let back = clamp((local - 1.6) / 0.9)
            return Pose(yaw: 28.49 + sin(local * 6.5) * 65 * (1 - back),
                        pitch: -4 + back * 32, roll: -13, split: 15.46,
                        width: 0.18, height: 0.34 + back * 0.07)
        default: return Pose()
        }
    }

    static func sample(index: Int, next: Int, local: Double, blend: Double, time: Double,
                       transitionStart: Double, activity: Double = 1) -> Frame {
        let from = pose(index, local), to = pose(next, 0)
        func mix(_ a: Double, _ b: Double) -> Double { a + (b - a) * blend }
        var gaze = Pose(yaw: mix(from.yaw, to.yaw), pitch: mix(from.pitch, to.pitch),
                        roll: mix(from.roll, to.roll), split: mix(from.split, to.split),
                        width: mix(from.width, to.width), height: mix(from.height, to.height))
        let rest = Pose()
        gaze.yaw = rest.yaw + (gaze.yaw - rest.yaw) * activity
        gaze.pitch = rest.pitch + (gaze.pitch - rest.pitch) * activity
        gaze.roll = rest.roll + (gaze.roll - rest.roll) * activity
        gaze.split = rest.split + (gaze.split - rest.split) * activity
        gaze.width = rest.width + (gaze.width - rest.width) * activity
        gaze.height = rest.height + (gaze.height - rest.height) * activity
        gaze.yaw += noise(time, 11.3, 0.4) * 5.5 + noise(time, 3.7, 2.1) * 1.6
        gaze.pitch += noise(time, 9.1, 1.3) * 4.2 + noise(time, 4.3, 0.7) * 1.3
        gaze.roll += noise(time, 13.7, 3.2) * 2.2

        // Same tangent-frame construction as the reference, not two translated dots.
        func spin(_ u: SIMD3<Double>, _ v: SIMD3<Double>, _ degrees: Double) -> (SIMD3<Double>, SIMD3<Double>) {
            let angle = degrees * .pi / 180
            return (u * cos(angle) + v * sin(angle), v * cos(angle) - u * sin(angle))
        }
        var forward = SIMD3<Double>(0, 0, 1), right = SIMD3<Double>(1, 0, 0), down = SIMD3<Double>(0, 1, 0)
        (forward, right) = spin(forward, right, gaze.yaw)
        (down, forward) = spin(down, forward, gaze.pitch)
        (right, down) = spin(right, down, gaze.roll)
        let eyes = [-1.0, 1.0].map { side -> Eye in
            let (normal, tangent) = spin(forward, right, side * gaze.split)
            return Eye(x: normal.x, y: normal.y, a: tangent.x, b: tangent.y, c: down.x, d: down.y,
                       depth: normal.z, width: gaze.width, height: gaze.height)
        }
        // A short synchronous blink bridges shape changes. Orbit keeps its sweeping gaze.
        let transition = (local - transitionStart) / 0.2
        let forcedLid = next == 7 || transition < 0 || transition > 1 ? 1 : abs(transition * 2 - 1)
        return Frame(eyes: eyes, lid: min(blinkLid(time), 1 - (1 - forcedLid) * activity), yaw: gaze.yaw, pitch: gaze.pitch)
    }

    private static let blinks: [Double] = {
        var seed: UInt32 = 0x5eed
        func random() -> Double {
            seed = seed &+ 0x6d2b79f5
            var t = (seed ^ (seed >> 15)) &* (1 | seed)
            t = (t &+ ((t ^ (t >> 7)) &* (61 | t))) ^ t
            return Double(t ^ (t >> 14)) / 4_294_967_296
        }
        var starts: [Double] = [], time = 1.4
        while time < 900 {
            starts.append(time)
            time += 1.9 + random() * 2.7
            if random() < 0.18 { starts.append(time); time += 0.24 }
        }
        return starts
    }()

    private static func blinkLid(_ time: Double) -> Double {
        let t = time.truncatingRemainder(dividingBy: 900)
        for start in blinks {
            if start > t { break }
            let k = (t - start) / 0.18
            if k <= 1 { return k < 0.45 ? 1 - k / 0.45 : (k - 0.45) / 0.55 }
        }
        return 1
    }
}
