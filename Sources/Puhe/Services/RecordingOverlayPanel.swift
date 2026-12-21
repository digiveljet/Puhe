import AppKit
import SwiftUI

/// Click-through panel near the bottom of the active screen that hosts the orb and its chip.
class RecordingOverlayPanel: NSPanel {
    private static let size = NSSize(width: 560, height: 310)

    init(appState: AppState) {
        super.init(
            contentRect: NSRect(origin: .zero, size: Self.size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )

        isFloatingPanel = true
        level = .statusBar
        isOpaque = false
        backgroundColor = .clear
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        hasShadow = false
        ignoresMouseEvents = true
        alphaValue = 0
        appearance = NSAppearance(named: .darkAqua)

        contentView = NSHostingView(rootView: RecordingOverlayView(appState: appState))
    }

    func showOverlay() {
        if !isVisible || alphaValue < 1 {
            let mouse = NSEvent.mouseLocation
            if let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main {
                let visible = screen.visibleFrame
                setFrameOrigin(NSPoint(x: visible.midX - Self.size.width / 2, y: visible.minY))
            }
        }
        orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.15
            animator().alphaValue = 1
        }
    }

    func hideOverlay() {
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.2
            animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            guard let self, self.alphaValue == 0 else { return }
            self.orderOut(nil)
        })
    }
}
