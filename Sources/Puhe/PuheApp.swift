import SwiftUI
import AppKit
import Combine

@main
struct PuheApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    @ObservedObject private var appState = AppState.shared
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        MenuBarExtra {
            MenuBarMenu()
        } label: {
            Image(systemName: menuBarIcon)
        }

        Window("Puhe Settings", id: "settings") {
            ContentView()
                .environmentObject(appState)
        }
        .windowResizability(.contentSize)
    }

    private var menuBarIcon: String {
        switch appState.recordingState {
        case .recording: "mic.fill"
        case .transcribing: "ellipsis.circle"
        default: "waveform"
        }
    }
}

struct MenuBarMenu: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("Settings...") {
            openSettingsWindow()
        }
        .keyboardShortcut(",", modifiers: .command)
        Divider()
        Button("Quit Puhe") {
            NSApplication.shared.terminate(nil)
        }
        .keyboardShortcut("q", modifiers: .command)
        .onReceive(NotificationCenter.default.publisher(for: .openSettings)) { _ in
            openSettingsWindow()
        }
    }

    private func openSettingsWindow() {
        openWindow(id: "settings")
        NSApp.activate(ignoringOtherApps: true)
    }
}

@MainActor
class AppDelegate: NSObject, NSApplicationDelegate {
    private lazy var overlayPanel = RecordingOverlayPanel(appState: AppState.shared)
    private var localFnMonitor: Any?
    private var globalFnMonitor: Any?
    private var isFnHeld = false
    private var cancellables = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let appState = AppState.shared

        // Check setup and start engine if ready
        appState.checkSetupStatus()
        if appState.isSetupComplete {
            Task { @MainActor in
                await appState.startTranscriptionEngine()
            }
        }

        // Install Fn key monitors
        installFnKeyMonitors()

        // Observe recording state to show/hide overlay
        appState.$recordingState
            .receive(on: RunLoop.main)
            .sink { [weak self] state in
                self?.handleRecordingStateChange(state)
            }
            .store(in: &cancellables)

        // Auto-open settings if setup not complete
        if !appState.isSetupComplete {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                NotificationCenter.default.post(name: .openSettings, object: nil)
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        removeFnKeyMonitors()
        Task {
            await TranscriptionService.shared.shutdown()
        }
    }

    // MARK: - Fn Key Monitoring

    private func installFnKeyMonitors() {
        localFnMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            self?.handleFnKey(event)
            return event
        }

        globalFnMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            self?.handleFnKey(event)
        }
    }

    private func removeFnKeyMonitors() {
        if let monitor = localFnMonitor {
            NSEvent.removeMonitor(monitor)
            localFnMonitor = nil
        }
        if let monitor = globalFnMonitor {
            NSEvent.removeMonitor(monitor)
            globalFnMonitor = nil
        }
    }

    private func handleFnKey(_ event: NSEvent) {
        let fnDown = event.modifierFlags.contains(.function)

        if AppState.shared.toggleMode {
            // Toggle mode: press Fn once to start, press again to stop
            if fnDown, !isFnHeld {
                isFnHeld = true
                Task { @MainActor in
                    let appState = AppState.shared
                    if case .recording = appState.recordingState {
                        appState.stopRecordingAndTranscribe()
                    } else {
                        appState.startRecording()
                    }
                }
            } else if !fnDown {
                isFnHeld = false
            }
        } else {
            // Hold mode: hold Fn to record, release to stop
            if fnDown, !isFnHeld {
                isFnHeld = true
                Task { @MainActor in
                    AppState.shared.startRecording()
                }
            } else if !fnDown, isFnHeld {
                isFnHeld = false
                Task { @MainActor in
                    AppState.shared.stopRecordingAndTranscribe()
                }
            }
        }
    }

    // MARK: - Overlay Management

    private func handleRecordingStateChange(_ state: RecordingState) {
        switch state {
        case .recording, .transcribing, .result, .error:
            overlayPanel.showOverlay()
        case .idle:
            overlayPanel.hideOverlay()
        }
    }
}

extension Notification.Name {
    static let openSettings = Notification.Name("openSettings")
}
