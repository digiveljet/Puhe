// Renders the app icon master from the same particle orb the recording overlay draws.
// Usage: ./scripts/make-icon.sh   (compiles this with Sources/Puhe/Views/ParticleOrb.swift)
import AppKit
import SwiftUI

private let violet = Color(red: 0.43, green: 0.35, blue: 1.0)

private struct OrbIcon: View {
    var body: some View {
        let tile = RoundedRectangle(cornerRadius: 185, style: .continuous)
        ZStack {
            tile
                .fill(LinearGradient(colors: [Color(red: 0.09, green: 0.07, blue: 0.24), Color(red: 0.02, green: 0.02, blue: 0.07)],
                                     startPoint: .top, endPoint: .bottom))
                .overlay(RadialGradient(colors: [violet.opacity(0.32), .clear], center: .center, startRadius: 0, endRadius: 380).clipShape(tile))
                .overlay(tile.strokeBorder(Color.white.opacity(0.09), lineWidth: 2))
                .frame(width: 824, height: 824)
                .shadow(color: .black.opacity(0.35), radius: 14, y: 12)
            // Inner light so the orb still reads as glowing at 16 and 32 px.
            Circle()
                .fill(RadialGradient(colors: [Color(red: 0.62, green: 0.38, blue: 1).opacity(0.75),
                                              Color(red: 0.85, green: 0.3, blue: 0.9).opacity(0.28), .clear],
                                     center: .center, startRadius: 0, endRadius: 250))
                .frame(width: 500, height: 500)
            Canvas { gc, size in
                OrbModel().draw(in: &gc, size: size, time: 1234.5, level: 0.35, thinking: false, still: false,
                                dotScale: 0.62, haloOpacity: 0.4)
            }
            .frame(width: 824, height: 824)
            .clipShape(tile)
        }
        .frame(width: 1024, height: 1024)
    }
}

@main
struct MakeOrbIcon {
    @MainActor static func main() {
        let out = CommandLine.arguments.dropFirst().first ?? "Resources/AppIcon-1024.png"
        let renderer = ImageRenderer(content: OrbIcon())
        renderer.scale = 1
        guard let image = renderer.cgImage,
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
            fatalError("Could not render the icon")
        }
        try! png.write(to: URL(fileURLWithPath: out))
        print("Wrote \(out)")
    }
}
