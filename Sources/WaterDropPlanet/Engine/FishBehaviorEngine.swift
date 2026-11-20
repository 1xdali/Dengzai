import Foundation
import QuartzCore

enum FishMotionState: String { case cruise, turn, hover, dart, flee, approach }

/// One swimming individual. Positions are normalized to the tank's swim rect (0...1 on both axes),
/// so the compact and full renderers draw the same fish at the same place.
struct FishAgent {
    let instanceID: UUID
    let species: FishSpeciesDefinition
    var position: SIMD2<Double>
    var velocity: SIMD2<Double>
    var target: SIMD2<Double>
    var state: FishMotionState = .cruise
    var stateTime: Double = 0
    var facingRight = true
    var turnTimer: Double = 0
    var phase: Double
    var rng: SplitMix64

    var zone: ClosedRange<Double> { species.activityZone.band }
    var speed: Double {
        let range = species.swimSpeedRange
        return (range.lowerBound + range.upperBound) / 2
    }
}

/// Fish behaviour and simplified boids. Only one instance runs no matter how many views are visible.
final class AquariumSimulation {
    private(set) var agents: [FishAgent] = []
    /// Normalized decoration obstacle centers so fish gently steer around placed ornaments.
    var obstacles: [SIMD2<Double>] = []
    /// Width / height of the swim space used to keep distances isotropic.
    var aspect: Double = 3.2
    var lastTick: CFTimeInterval = 0
    private(set) var tickCount = 0
    var minimumInterval: CFTimeInterval = 1.0 / 60

    /// Adds or removes agents to match the displayed individuals; existing fish keep their positions.
    func sync(with fish: [FishInstance]) {
        let wanted = Set(fish.map(\.instanceID))
        agents.removeAll { !wanted.contains($0.instanceID) }
        for instance in fish where !agents.contains(where: { $0.instanceID == instance.instanceID }) {
            guard let species = PlanetCatalog.species(instance.speciesID) else { continue }
            var rng = SplitMix64(seed: instance.randomSeed)
            let band = species.activityZone.band
            let start = SIMD2(Double.random(in: 0.1...0.9, using: &rng), Double.random(in: band, using: &rng))
            let dir: Double = Bool.random(using: &rng) ? 1 : -1
            agents.append(FishAgent(instanceID: instance.instanceID, species: species, position: start,
                                    velocity: SIMD2(dir * species.swimSpeedRange.lowerBound, 0), target: start,
                                    facingRight: dir > 0, phase: Double.random(in: 0...6.28, using: &rng), rng: rng))
            pickTarget(&agents[agents.count - 1])
        }
    }

    /// Advances at most once per configured interval, using elapsed time for motion.
    func advance(to time: CFTimeInterval) {
        if lastTick == 0 { lastTick = time; return }
        let dt = time - lastTick
        guard dt >= minimumInterval * 0.9 else { return }
        lastTick = time
        step(min(dt, 0.1))
    }

    func step(_ dt: Double) {
        tickCount += 1
        let snapshot = agents
        for index in agents.indices { update(&agents[index], dt: dt, neighbours: snapshot) }
    }

    private func update(_ fish: inout FishAgent, dt: Double, neighbours: [FishAgent]) {
        fish.stateTime += dt
        fish.turnTimer = max(0, fish.turnTimer - dt)
        fish.phase += dt * (fish.state == .dart ? 12 : fish.state == .hover ? 2.4 : 5.2)
        var desired = fish.target - fish.position
        desired.x *= aspect
        let distance = (desired.x * desired.x + desired.y * desired.y).squareRoot()

        // Natural kick-and-glide speed cadence instead of robotic constant velocity.
        let glidePulse = 0.82 + 0.24 * sin(fish.phase * 0.45)
        var speed = fish.speed * glidePulse
        switch fish.state {
        case .hover:
            speed *= 0.14
            if fish.stateTime > Double.random(in: 1.6...2.8, using: &fish.rng) {
                setState(&fish, .cruise)
                pickTarget(&fish, allowReverse: true)
            }
        case .dart:
            speed = fish.species.swimSpeedRange.upperBound * 2.1
            if fish.stateTime > 0.55 { setState(&fish, .cruise) }
        case .flee:
            speed = fish.species.swimSpeedRange.upperBound * 2.0
            if fish.stateTime > 0.75 { setState(&fish, .cruise); pickTarget(&fish, allowReverse: true) }
        case .approach:
            speed = fish.species.swimSpeedRange.upperBound * 1.15
            if fish.stateTime > 2.6 || distance < 0.09 { setState(&fish, .hover) }
        case .turn:
            speed *= 0.48
            if fish.stateTime > 0.34 { setState(&fish, .cruise) }
        case .cruise:
            if distance < 0.08 {
                let roll = Double.random(in: 0...1, using: &fish.rng)
                switch fish.species.behaviorType {
                case .slow, .longFin, .solitary, .cruise:
                    if roll < 0.38 { setState(&fish, .hover) }
                case .fast, .dart:
                    if roll < 0.22 { setState(&fish, .dart) }
                case .glide, .bottom, .schooling, .surface:
                    if roll < 0.14 { setState(&fish, .hover) }
                }
                pickTarget(&fish, allowReverse: false)
            }
        }

        // Real fish swim predominantly horizontally with gentle, graceful climbs & dives.
        var steer = distance > 0.0001 ? desired / distance * speed : .zero
        steer.x /= aspect
        steer.y *= 0.52
        // Subtle organic vertical wave bobbing (like real buoyant fish in water).
        steer.y += sin(fish.phase * 0.38) * 0.012

        // Soft, bounded linear personal-space separation (no explosive 1/d^2 jerks!).
        for other in neighbours where other.instanceID != fish.instanceID {
            var offset = fish.position - other.position
            offset.x *= aspect
            let d = (offset.x * offset.x + offset.y * offset.y).squareRoot()
            if d < 0.14, d > 0.0001 {
                let strength = (1.0 - d / 0.14) * 0.022
                let dir = offset / d
                steer += SIMD2(dir.x * strength / aspect, dir.y * strength * 0.7)
            }
        }

        // Gentle schooling alignment for schooling species.
        if let group = fish.species.schoolingGroup, fish.state == .cruise || fish.state == .turn {
            var separation = SIMD2<Double>.zero, alignment = SIMD2<Double>.zero, center = SIMD2<Double>.zero
            var count = 0.0
            for other in neighbours where other.instanceID != fish.instanceID && other.species.schoolingGroup == group {
                var offset = fish.position - other.position
                offset.x *= aspect
                let d = (offset.x * offset.x + offset.y * offset.y).squareRoot()
                guard d < 0.45 else { continue }
                count += 1
                alignment += other.velocity
                center += other.position
                if d < 0.08, d > 0.0001 { separation += (offset / d) * ((1.0 - d / 0.08) * 0.018) }
            }
            if count > 0 {
                alignment /= count; center /= count
                steer += (alignment - fish.velocity) * 0.28
                steer += (center - fish.position) * 0.18
                steer += SIMD2(separation.x / aspect, separation.y * 0.6)
            }
        }

        // Gentle decoration avoidance.
        for obstacle in obstacles {
            var offset = fish.position - obstacle
            offset.x *= aspect
            let d = (offset.x * offset.x + offset.y * offset.y).squareRoot()
            if d < 0.12, d > 0.0001 {
                let strength = (1.0 - d / 0.12) * 0.018
                let dir = offset / d
                steer += SIMD2(dir.x * strength / aspect, dir.y * strength)
            }
        }

        // Smooth curved wall-avoidance well before reaching the glass edge.
        let band = fish.zone
        if fish.position.x < 0.10 {
            steer.x += (0.10 - fish.position.x) * 0.65
        } else if fish.position.x > 0.90 {
            steer.x -= (fish.position.x - 0.90) * 0.65
        }
        if fish.position.y < band.lowerBound {
            steer.y += (band.lowerBound - fish.position.y) * 0.45
        } else if fish.position.y > band.upperBound {
            steer.y -= (fish.position.y - band.upperBound) * 0.45
        }

        // Smooth inertial velocity blending for buttery aquarium glide.
        let blend = min(1, dt * (fish.state == .dart || fish.state == .flee ? 4.2 : 1.45))
        fish.velocity += (steer - fish.velocity) * blend
        let maxSpeed = max(speed, fish.species.swimSpeedRange.upperBound) * 1.15
        let magnitude = (fish.velocity.x * fish.velocity.x * aspect * aspect + fish.velocity.y * fish.velocity.y).squareRoot()
        if magnitude > maxSpeed * aspect { fish.velocity *= maxSpeed * aspect / magnitude }
        fish.position += fish.velocity * dt
        fish.position.x = min(0.99, max(0.01, fish.position.x))
        fish.position.y = min(0.97, max(0.03, fish.position.y))

        // Turn with a 1.1s cooldown so fish never jitter left-right when passing neighbours.
        let wantsRight = fish.velocity.x >= 0
        if wantsRight != fish.facingRight && abs(fish.velocity.x) > 0.006 && fish.turnTimer <= 0 {
            fish.facingRight = wantsRight
            fish.turnTimer = 1.1
            if fish.state == .cruise { setState(&fish, .turn) }
        }
    }

    private func setState(_ fish: inout FishAgent, _ state: FishMotionState) { fish.state = state; fish.stateTime = 0 }

    private func pickTarget(_ fish: inout FishAgent, allowReverse: Bool = true) {
        let band = fish.zone
        // Prefer long, graceful forward cruises across the tank; reverse calmly near walls.
        var dir: Double = fish.facingRight ? 1 : -1
        if fish.position.x < 0.16 {
            dir = 1
        } else if fish.position.x > 0.84 {
            dir = -1
        } else if allowReverse && Double.random(in: 0...1, using: &fish.rng) < 0.35 {
            dir = -dir
        }
        let span = fish.species.behaviorType == .glide ? Double.random(in: 0.42...0.78, using: &fish.rng)
                                                       : Double.random(in: 0.28...0.62, using: &fish.rng)
        let x = min(0.92, max(0.08, fish.position.x + dir * span))
        // Gentle vertical drift near current altitude instead of wild top-to-bottom jumps.
        let targetY = min(band.upperBound, max(band.lowerBound, fish.position.y + Double.random(in: -0.22...0.22, using: &fish.rng)))
        fish.target = SIMD2(x, targetY)
    }

    /// Clicked water: nearby fish briefly flee.
    func disturb(at point: SIMD2<Double>, radius: Double = 0.18) {
        for i in agents.indices {
            var offset = agents[i].position - point
            offset.x *= aspect
            let d = (offset.x * offset.x + offset.y * offset.y).squareRoot()
            guard d < radius else { continue }
            agents[i].state = .flee; agents[i].stateTime = 0
            let away = d > 0.0001 ? offset / d : SIMD2(1, 0)
            agents[i].target = SIMD2(min(0.95, max(0.05, agents[i].position.x + away.x * 0.3 / aspect)),
                                     min(0.95, max(0.05, agents[i].position.y + away.y * 0.3)))
        }
    }

    /// A drink drop: a few fish curiously approach the splash.
    func attract(toX x: Double) {
        let curious = agents.indices.shuffled().prefix(max(1, agents.count / 2))
        for i in curious {
            agents[i].state = .approach; agents[i].stateTime = 0
            agents[i].target = SIMD2(min(0.95, max(0.05, x + Double.random(in: -0.08...0.08))), min(0.92, agents[i].zone.upperBound))
        }
    }
}
