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
            defer: false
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
        hostingView.layoutSubtreeIfNeeded()
        let fittingSize = hostingView.fittingSize

        guard let screen = NSScreen.main else { return }
        let screenFrame = screen.visibleFrame
        let padding: CGFloat = 20

        let origin = NSPoint(
            x: screenFrame.maxX - fittingSize.width - padding,
            y: screenFrame.minY + padding
        )

        setFrame(NSRect(origin: origin, size: fittingSize), display: true)
        orderFrontRegardless()
    }

    func hideOverlay() {
        orderOut(nil)
    }
}
