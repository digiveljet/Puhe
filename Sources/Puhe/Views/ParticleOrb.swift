import SwiftUI

/// An abstract, living orb of particles in the app icon's colours.
/// `level` (loudness) swells it and deepens its slow lobes; `brightness` (hiss of s, t, f) makes it shimmer;
/// `thinking` draws it in and spins it faster while transcribing.
struct ParticleOrb: View {
    var level: CGFloat
    var brightness: CGFloat = 0
    var thinking: Bool
    var active: Bool
    /// Resting orb radius as a share of half the canvas; smaller leaves room to open up.
    var sizeFraction: CGFloat = 0.5

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var model = OrbModel()

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 40, paused: !active || reduceMotion)) { context in
            Canvas { gc, size in
                model.draw(in: &gc, size: size,
                           time: context.date.timeIntervalSinceReferenceDate,
                           level: level, brightness: brightness, thinking: thinking, still: reduceMotion,
                           sizeFraction: sizeFraction)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Particle state and drawing. A class so per-frame easing doesn't trigger SwiftUI updates.
final class OrbModel {
    private struct Particle {
        let direction: SIMD3<Double>
        /// Axis the particle drifts around, so the surface flows instead of standing still.
        let driftAxis: SIMD3<Double>
        let driftSpeed: Double
        let shell: Double      // ~1 = surface, < 1 = inner haze, > 1.2 = aura
        let phase: Double
        let size: Double
        let kind: Kind
    }

    private enum Kind { case surface, haze, aura, sparkle }

    /// The app icon's gradient, cyclic: cyan, blue, violet, magenta, coral.
    private static let palette: [SIMD3<Double>] = [
        [0.13, 0.79, 0.96], [0.23, 0.51, 0.96], [0.55, 0.36, 0.96], [0.85, 0.27, 0.94], [1.0, 0.48, 0.42],
    ]

    /// Built once per launch: SwiftUI evaluates `@State`'s initial value on every view update, so `init` must stay cheap.
    private static let particles = makeParticles()
    private var particles: [Particle] { Self.particles }
    private var lastTime: Double?
    private var energy = 0.0
    private var shimmer = 0.0
    private var focus = 0.0
    private var spin = 0.0
    /// Accumulated phases. Never multiply absolute time by a speed that changes: at ~8e8 s since the
    /// reference date, a 1% speed change jumps every particle by thousands of radians (the "beehive").
    private var drift = 0.0
    private var twinkle = 0.0
    private var morph = 0.0

    private static func makeParticles() -> [Particle] {
        var rng = SplitMix(seed: 0x9E37_79B9)
        func unitVector() -> SIMD3<Double> {
            let z = rng.next() * 2 - 1, a = rng.next() * 2 * .pi, r = (1 - z * z).squareRoot()
            return SIMD3(r * cos(a), z, r * sin(a))
        }
        func particle(_ kind: Kind) -> Particle {
            let direction = unitVector()
            let shell: Double = switch kind {
            case .surface: 0.86 + rng.next() * 0.28
            case .haze: 0.25 + rng.next() * 0.6
            case .aura: 1.25 + rng.next() * 0.6
            case .sparkle: 0.9 + rng.next() * 0.3
            }
            return Particle(
                direction: direction,
                driftAxis: unitVector(),
                driftSpeed: (0.08 + rng.next() * 0.22) * (rng.next() < 0.5 ? -1 : 1),
                shell: shell,
                phase: rng.next() * .pi * 2,
                // Mostly fine dust with the odd larger mote, which reads softer than even dots.
                size: kind == .haze ? 0.7 + rng.next() * 0.9 : 0.5 + pow(rng.next(), 2.2) * 2.6,
                kind: kind
            )
        }
        return (0..<540).map { _ in particle(.surface) } + (0..<170).map { _ in particle(.haze) }
            + (0..<90).map { _ in particle(.aura) } + (0..<40).map { _ in particle(.sparkle) }
    }

    /// `dotScale` and `haloOpacity` let the app icon render finer particles and a quieter aura than the overlay.
    func draw(in gc: inout GraphicsContext, size: CGSize, time: Double, level: CGFloat, brightness: CGFloat = 0,
              thinking: Bool, still: Bool, dotScale: Double = 1, haloOpacity: Double = 1, sizeFraction: Double = 0.5) {
        if lastTime == nil { // first frame, also the single still frame of the app icon
            energy = Double(level)
            shimmer = Double(brightness)
            // Reduce Motion renders one fixed pose, the same every time.
            drift = still ? 0 : time * 0.35
            twinkle = still ? 0 : time
            morph = still ? 0 : time
        }
        let dt = lastTime.map { min(max(time - $0, 0), 0.05) } ?? 0
        lastTime = time
        // Calm by design: the voice is followed as a slow breath, not syllable by syllable.
        let target = Double(level)
        energy += (target - energy) * min(1, dt * (target > energy ? 2.5 : 1.2))
        shimmer += (Double(brightness) - shimmer) * min(1, dt * 2)
        focus += ((thinking ? 1 : 0) - focus) * min(1, dt * 2)
        // Speaking clearly livens the resting drift, but smoothly: phases accumulate, so speed changes never jump.
        // Normal speech sits around energy 0.4-0.6, so these give roughly 4x the resting pace while talking.
        spin += dt * (0.12 + 0.45 * focus + 0.75 * energy)
        if !still {
            drift += dt * 0.35 * (1 + 7 * energy)
            twinkle += dt * (0.8 + 1.0 * shimmer)
            morph += dt * (1 + 6 * energy)
        }
        let t = still ? 0 : time

        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let baseRadius = min(size.width, size.height) / 2 * sizeFraction * (1 - 0.18 * focus)
        // Compressed at rest, opening up with the voice: 0.78x silent, ~1.3x at normal speech, 1.9x loud.
        let openness = 0.78 + 1.1 * energy
        let radius = baseRadius * openness
        // Dot size follows the base size, not the openness, so the resting orb reads dense rather than shrunk.
        let unit = baseRadius / 45 * dotScale // particle sizes are tuned for the overlay's 45 pt orb

        // Deep indigo nebula under the particles, so they read over light apps too.
        let night = Color(red: 0.06, green: 0.03, blue: 0.18)
        gc.fill(Path(ellipseIn: CGRect(x: center.x - radius * 1.75, y: center.y - radius * 1.75,
                                       width: radius * 3.5, height: radius * 3.5)),
                with: .radialGradient(Gradient(colors: [night.opacity(0.42), night.opacity(0.14), .clear]),
                                      center: center, startRadius: radius * 0.2, endRadius: radius * 1.75))
        // Inner light that breathes with the voice.
        gc.fill(Path(ellipseIn: CGRect(x: center.x - radius * 1.3, y: center.y - radius * 1.3,
                                       width: radius * 2.6, height: radius * 2.6)),
                with: .radialGradient(Gradient(colors: [Color(red: 0.5, green: 0.32, blue: 1).opacity(0.2 + 0.28 * energy), .clear]),
                                      center: center, startRadius: 0, endRadius: radius * 1.3))

        // Slow lobes: low-order waves over the sphere whose depth follows loudness; finer ripples follow brightness.
        let lobe = 0.03 + 0.38 * energy
        let ripple = 0.01 + 0.05 * shimmer
        let tilt = 0.42 + 0.12 * sin(t * 0.08)
        let (sinSpin, cosSpin) = (sin(spin), cos(spin))
        let (sinTilt, cosTilt) = (sin(tilt), cos(tilt))

        var dots: [(rect: CGRect, color: Color, glow: Double)] = []
        dots.reserveCapacity(particles.count)

        for p in particles {
            // Drift the particle around its own axis (Rodrigues' rotation), so the cloud flows.
            let angle = drift * p.driftSpeed
            let k = p.driftAxis, d = p.direction
            let (s, c) = (sin(angle), cos(angle))
            let cross = SIMD3(k.y * d.z - k.z * d.y, k.z * d.x - k.x * d.z, k.x * d.y - k.y * d.x)
            let kDotD = k.x * d.x + k.y * d.y + k.z * d.z
            let dir = d * c + cross * s + k * (kDotD * (1 - c))

            let lon = atan2(dir.z, dir.x), lat = asin(max(-1, min(1, dir.y)))
            var deform = lobe * (0.55 * sin(2 * lon + morph * 0.25) * cos(lat) + 0.45 * sin(3 * lat - morph * 0.4 + lon))
            deform += ripple * sin(7 * lon + 5 * lat + morph * 1.2 + p.phase)
            // The shell is thin and the dust held close at rest; both loosen as the voice opens the orb.
            var shell = p.shell
            switch p.kind {
            case .surface, .sparkle: shell = 1 + (p.shell - 1) * (0.5 + 2.0 * energy)
            case .aura: shell = 1 + (p.shell - 1) * (0.4 + 2.4 * energy)
            case .haze: break
            }
            var reach = shell * (1 + deform)
            if p.kind == .aura { reach *= 1 + 0.05 * sin(t * 0.35 + p.phase) }
            reach = min(reach, 1.9)

            var v = dir * reach
            v = SIMD3(v.x * cosSpin + v.z * sinSpin, v.y, -v.x * sinSpin + v.z * cosSpin)
            v = SIMD3(v.x, v.y * cosTilt - v.z * sinTilt, v.y * sinTilt + v.z * cosTilt)

            // Limit close-up magnification so lobes and dust near the viewer don't fly off the canvas.
            let perspective = 1.6 / (2.4 - max(-1.6, min(1.2, v.z)))
            let depth = max(0, min(1, (v.z / max(reach, 0.01) + 1) / 2)) // 0 back, 1 front
            let x = center.x + v.x * radius * perspective
            let y = center.y - v.y * radius * perspective

            var alpha = 0.1 + 0.9 * depth * depth
            var dotSize = p.size * unit * (0.5 + 0.75 * depth)
            // Colour by where the particle is now, so colours form regions that flow with the surface.
            let hue = lon / (2 * .pi) + 0.5 + lat * 0.12 + t * 0.006
            var rgb = Self.color(at: hue - floor(hue))
            switch p.kind {
            case .surface:
                alpha *= 0.78 + 0.32 * energy
            case .haze:
                alpha *= 0.4
            case .aura:
                alpha *= (0.35 + 0.4 * energy) * haloOpacity * (1 - 0.6 * focus)
                dotSize *= 0.8
            case .sparkle:
                let twinkle = 0.5 + 0.5 * sin(self.twinkle + p.phase)
                alpha = (0.25 + 0.75 * twinkle) * (0.4 + 0.6 * shimmer) * (0.5 + 0.5 * depth)
                rgb = SIMD3(0.92, 0.9, 1.0)
            }
            alpha *= 1 - 0.25 * focus
            // Fade out toward the canvas edge instead of being cut off by it.
            let edge = min(size.width, size.height) / 2
            let distance = ((x - center.x) * (x - center.x) + (y - center.y) * (y - center.y)).squareRoot()
            alpha *= max(0, min(1, (edge - distance) / (0.22 * edge)))
            dotSize *= 1 + 0.18 * energy
            let color = Color(red: rgb.x, green: rgb.y, blue: rgb.z).opacity(min(1, alpha))
            // Faint particles get no glow disc: invisible anyway, and it saves a third of the fills.
            let glow = alpha < 0.3 ? 0 : (p.kind == .sparkle ? 0.35 : 0.2)
            dots.append((CGRect(x: x - dotSize / 2, y: y - dotSize / 2, width: dotSize, height: dotSize), color, glow))
        }

        // Glow: a wide, faint disc under each dot (much cheaper than a blur filter every frame).
        for d in dots {
            if d.glow > 0 {
                gc.fill(Path(ellipseIn: d.rect.insetBy(dx: -2.4 * unit, dy: -2.4 * unit)), with: .color(d.color.opacity(d.glow)))
            }
            gc.fill(Path(ellipseIn: d.rect), with: .color(d.color))
        }
    }

    private static func color(at hue: Double) -> SIMD3<Double> {
        let scaled = hue * Double(palette.count)
        let i = Int(scaled) % palette.count
        let f = scaled - floor(scaled)
        return palette[i] + (palette[(i + 1) % palette.count] - palette[i]) * f
    }
}

/// Small deterministic generator so the orb looks the same on every launch.
private struct SplitMix {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> Double {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return Double((z ^ (z >> 31)) >> 11) / Double(1 << 53)
    }
}
