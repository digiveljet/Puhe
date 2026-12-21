import AppKit
import SwiftUI

extension Color {
    /// Puhe violet, shared by the app icon, overlay and setup screens.
    static let puheAccent = Color(red: 0.43, green: 0.35, blue: 1.0)
}

/// Menu bar glyph: the particle orb at its most minimal, a sphere of particles around a faint inner light.
/// Front particles are larger and solid, back ones small and faint, so it reads as a sphere.
/// While recording the inner light brightens and the particles grow. Template image: macOS tints it; alpha carries depth.
enum MenuBarIcon {
    static let idle = make(recording: false)
    static let active = make(recording: true)

    private static func make(recording: Bool) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            let center = CGPoint(x: 9, y: 9)
            // Faint inner light; it brightens while recording.
            let glow = NSRect(x: center.x - 5.5, y: center.y - 5.5, width: 11, height: 11)
            NSGradient(colors: [.black.withAlphaComponent(recording ? 1 : 0.65), .black.withAlphaComponent(0)])?
                .draw(in: NSBezierPath(ovalIn: glow), relativeCenterPosition: .zero)

            // Fibonacci sphere, turned and tilted like the overlay orb.
            let count = 46, radius = 7.4, spin = 0.6, tilt = 0.45
            let golden = Double.pi * (3 - 5.0.squareRoot())
            var dots: [(point: CGPoint, size: Double, alpha: Double, z: Double)] = []
            for i in 0..<count {
                let y = 1 - (Double(i) + 0.5) / Double(count) * 2
                let r = (1 - y * y).squareRoot()
                let theta = golden * Double(i)
                var v = (x: cos(theta) * r, y: y, z: sin(theta) * r)
                v = (v.x * cos(spin) + v.z * sin(spin), v.y, -v.x * sin(spin) + v.z * cos(spin))
                v = (v.x, v.y * cos(tilt) - v.z * sin(tilt), v.y * sin(tilt) + v.z * cos(tilt))
                let depth = (v.z + 1) / 2
                let size = (recording ? 1.1 : 0.95) + (recording ? 1.5 : 1.35) * depth
                dots.append((CGPoint(x: center.x + v.x * radius, y: center.y + v.y * radius), size, 0.45 + 0.55 * depth, v.z))
            }
            for dot in dots.sorted(by: { $0.z < $1.z }) {
                NSColor.black.withAlphaComponent(dot.alpha).setFill()
                NSBezierPath(ovalIn: NSRect(x: dot.point.x - dot.size / 2, y: dot.point.y - dot.size / 2,
                                            width: dot.size, height: dot.size)).fill()
            }
            return true
        }
        image.isTemplate = true
        return image
    }
}
