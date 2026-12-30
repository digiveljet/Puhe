import SwiftUI
import AppKit
import Combine

@main
struct PuhuApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    @ObservedObject private var appState: AppState

    init() {
        // Before AppState reads the settings and the history.
        FormerName.takeOver()
        _appState = ObservedObject(wrappedValue: .shared)
        #if ALWAYS_ONBOARDING
        // ./build.sh --onboarding: forget "Done" on every launch to test the first-run flow.
        UserDefaults.standard.removeObject(forKey: OnboardingView.completedKey)
        #endif
    }

    var body: some Scene {
        MenuBarExtra {
            MenuBarMenu()
        } label: {
            MenuBarLabel(appState: appState)
        }

        Window("Puhu", id: "settings") {
            ContentView()
                .environmentObject(appState)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
    }
}

struct MenuBarMenu: View {
    @Environment(\.openWindow) private var openWindow
    @ObservedObject private var appState = AppState.shared
    @ObservedObject private var updater = UpdaterService.shared

    var body: some View {
        Text(statusText)
        if let progress = appState.modelUpgradeProgress {
            Text("Getting a better speech model: \(Int(progress * 100))%")
        }

        if let version = updater.pendingVersion {
            Button("Install Update \(version)…") {
                updater.checkForUpdates()
            }
        }

        if !appState.transcriptionHistory.isEmpty {
            Divider()
            Section("Recent — click to copy") {
                ForEach(appState.transcriptionHistory.prefix(10)) { item in
                    Button(menuTitle(item.text)) {
                        appState.copyToClipboard(item.text)
                    }
                }
            }
            Button("Clear History") {
                appState.clearHistory()
            }
        }

        Divider()
        Button("Settings...") {
            openSettingsWindow()
        }
        .keyboardShortcut(",", modifiers: .command)
        Button("Check for Updates…") {
            updater.checkForUpdates()
        }
        Button("Quit Puhu") {
            NSApplication.shared.terminate(nil)
        }
        .keyboardShortcut("q", modifiers: .command)
    }

    private var statusText: String {
        if !appState.isSetupComplete { return "Setup needed: open Settings" }
        if appState.isTranscriptionEngineReady {
            let key = appState.hotkey.shortName
            return appState.toggleMode ? "Ready: press \(key) to dictate" : "Ready: hold \(key) to dictate"
        }
        return appState.engineError == nil ? "Starting engine..." : "Engine stopped: open Settings"
    }

    private func menuTitle(_ text: String) -> String {
        let oneLine = text.replacingOccurrences(of: "\n\n", with: " ")
        return oneLine.count > 50 ? String(oneLine.prefix(50)) + "…" : oneLine
    }

    private func openSettingsWindow() {
        openWindow(id: "settings")
        NSApp.activate(ignoringOtherApps: true)
    }
}

/// The menu bar icon. It is always rendered (the menu content is not until clicked), so it also handles `.openSettings`.
struct MenuBarLabel: View {
    @ObservedObject var appState: AppState
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Image(nsImage: appState.recordingState == .recording ? MenuBarIcon.active : MenuBarIcon.idle)
            .onReceive(NotificationCenter.default.publisher(for: .openSettings)) { _ in
                open()
            }
            .task {
                appState.checkSetupStatus()
                if !appState.isSetupComplete || !UserDefaults.standard.bool(forKey: OnboardingView.completedKey) {
                    open()
                }
            }
    }

    private func open() {
        openWindow(id: "settings")
        NSApp.activate(ignoringOtherApps: true)
    }
}

@MainActor
class AppDelegate: NSObject, NSApplicationDelegate {
    private lazy var overlayPanel = RecordingOverlayPanel(appState: AppState.shared)
    private var keyMonitors: [Any] = []
    private var tracker = HotkeyTracker()
    private var permissionTimer: Timer?
    private var releaseWatchdog: Timer?
    private var cancellables = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let appState = AppState.shared
        _ = UpdaterService.shared

        appState.checkSetupStatus()
        if appState.isSetupComplete {
            Task { @MainActor in
                await appState.startTranscriptionEngine()
            }
        }

        installKeyMonitors()
        _ = overlayPanel // building it takes a moment, which the first dictation shouldn't wait for

        appState.$recordingState
            .receive(on: RunLoop.main)
            .sink { [weak self] state in
                self?.handleRecordingStateChange(state)
            }
            .store(in: &cancellables)

        // Global key monitors only receive events once the app is trusted, so reinstall them when that happens.
        appState.$hasAccessibilityPermission
            .removeDuplicates()
            .dropFirst()
            .filter { $0 }
            .sink { [weak self] _ in self?.installKeyMonitors() }
            .store(in: &cancellables)

        permissionTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { _ in
            Task { @MainActor in AppState.shared.refreshPermissions() }
        }
    }

    /// Quitting or updating in the middle of a recording must not leave the music paused.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let playback = AppState.shared.mediaPauser.stop() else { return .terminateNow }
        Task {
            await playback.value
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    func applicationWillTerminate(_ notification: Notification) {
        removeKeyMonitors()
        Task {
            await TranscriptionService.shared.shutdown()
        }
    }

    // MARK: - Hotkey Monitoring

    private func installKeyMonitors() {
        removeKeyMonitors()
        let onFlags: (NSEvent) -> Void = { [weak self] event in
            MainActor.assumeIsolated { self?.handleFlagsChanged(event) }
        }
        let onKeyDown: (NSEvent) -> Void = { [weak self] event in
            MainActor.assumeIsolated { self?.handleKeyDown(event) }
        }
        keyMonitors = [
            NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged, handler: onFlags),
            NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { onFlags($0); return $0 },
            NSEvent.addGlobalMonitorForEvents(matching: .keyDown, handler: onKeyDown),
            NSEvent.addLocalMonitorForEvents(matching: .keyDown) { onKeyDown($0); return $0 },
        ].compactMap { $0 }
    }

    private func removeKeyMonitors() {
        keyMonitors.forEach(NSEvent.removeMonitor)
        keyMonitors = []
    }

    private func handleFlagsChanged(_ event: NSEvent) {
        let appState = AppState.shared
        let flags = event.modifierFlags.rawValue
        perform(tracker.hotkey(
            down: appState.hotkey.isDown(flags),
            toggleMode: appState.toggleMode,
            isRecording: appState.recordingState == .recording
        ))
        // After the action, so a press that starts a recording and one that stops it both count.
        if appState.hotkey.isDownWithLeftShift(flags),
           tracker.shiftCounts(isRecording: appState.recordingState == .recording) { appState.swapDestination() }
    }

    private func handleKeyDown(_ event: NSEvent) {
        guard !event.isARepeat else { return }
        let state = AppState.shared.recordingState
        perform(tracker.otherKey(
            isEscape: event.keyCode == 53,
            isRecording: state == .recording,
            isTranscribing: state == .transcribing
        ))
    }

    /// Global monitors miss events (e.g. while a password field has Secure Input on), so while a hold-to-talk
    /// recording runs, poll the real key state and treat a missed release as a release.
    private func updateReleaseWatchdog(for state: RecordingState) {
        releaseWatchdog?.invalidate()
        releaseWatchdog = nil
        let hotkey = AppState.shared.hotkey
        // Arm only if the system reports the key as held right now, so a key this API can't see never cuts a recording short.
        guard state == .recording, !AppState.shared.toggleMode, hotkey.isDown(Self.hardwareFlags()) else { return }
        releaseWatchdog = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let appState = AppState.shared
                guard self.tracker.isHeld, !hotkey.isDown(Self.hardwareFlags()) else { return }
                self.perform(self.tracker.hotkey(down: false, toggleMode: appState.toggleMode,
                                                 isRecording: appState.recordingState == .recording))
            }
        }
    }

    private static func hardwareFlags() -> UInt {
        UInt(CGEventSource.flagsState(.hidSystemState).rawValue)
    }

    private func perform(_ action: HotkeyTracker.Action) {
        let appState = AppState.shared
        switch action {
        case .start: appState.startRecording()
        case .stop: appState.stopRecordingAndTranscribe()
        case .cancel: appState.cancelRecording()
        case .none: break
        }
    }

    // MARK: - Overlay Management

    private func handleRecordingStateChange(_ state: RecordingState) {
        updateReleaseWatchdog(for: state)
        switch state {
        case .recording:
            // Just long enough that a stray tap or a key chord doesn't flash the pill.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
                guard AppState.shared.recordingState == .recording else { return }
                self?.overlayPanel.showOverlay()
            }
        case .transcribing, .result, .error:
            overlayPanel.showOverlay()
        case .idle:
            overlayPanel.hideOverlay()
        }
    }
}

extension Notification.Name {
    static let openSettings = Notification.Name("openSettings")
}
