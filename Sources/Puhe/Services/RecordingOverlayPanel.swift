import AppKit
import SwiftUI

class RecordingOverlayPanel: NSPanel {
    private let hostingView: NSHostingView<RecordingOverlayView>

    init(appState: AppState) {
        let overlayView = RecordingOverlayView(appState: appState)
        self.hostingView = NSHostingView(rootView: overlayView)

        super.init(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )

        isFloatingPanel = true
        level = .floating
        isOpaque = false
        backgroundColor = .clear
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isMovableByWindowBackground = false
        hasShadow = false

        contentView = hostingView
    }

    func showOverlay() {
        guard let screen = NSScreen.main else { return }
        ignoresMouseEvents = true
        setFrame(screen.frame, display: true)
        orderFrontRegardless()
    }

    func hideOverlay() {
        orderOut(nil)
    }
}
