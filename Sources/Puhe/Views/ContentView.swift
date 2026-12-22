import SwiftUI

struct ContentView: View {
    @EnvironmentObject var appState: AppState
    @AppStorage(OnboardingView.completedKey) private var onboardingComplete = false

    var body: some View {
        ZStack {
            if appState.isSetupComplete && onboardingComplete {
                SettingsView()
                    .transition(.opacity)
            } else {
                OnboardingView()
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.25), value: appState.isSetupComplete && onboardingComplete)
        .frame(width: 520)
        .background(WindowGround())
        .tint(Theme.accent)
        .preferredColorScheme(.dark)
        .onAppear {
            appState.checkSetupStatus()
            appState.refreshPermissions()
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject var appState: AppState
    @ObservedObject private var updater = UpdaterService.shared
    @State private var devices: [AudioRecorderService.InputDevice] = []

    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(.horizontal, 24)
                .padding(.top, 40)
                .padding(.bottom, 18)

            if !appState.isTranscriptionEngineReady, let error = appState.engineError {
                Text(error)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.warning)
                    .lineLimit(3)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 16)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    if let problem = appState.lastProblem {
                        problemSection(problem)
                    }
                    shortcutSection
                    microphoneSection
                    afterSection
                    permissionsSection
                    generalSection
                    footer
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.never)
        }
        .frame(height: 640)
        .onAppear { devices = AudioRecorderService.inputDevices() }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 12) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 40, height: 40)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Puhe")
                    .font(.system(size: 17, weight: .semibold))
                    .tracking(-0.3)
                    .foregroundStyle(Theme.text)
                Text(versionText)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            engineStatus
        }
    }

    @ViewBuilder
    private var engineStatus: some View {
        if appState.isTranscriptionEngineReady {
            StatusPill(color: Theme.success, text: "Ready")
        } else if let error = appState.engineError {
            HStack(spacing: 8) {
                StatusPill(color: Theme.danger, text: "Engine stopped")
                    .help(error)
                Button("Restart") {
                    Task { await appState.startTranscriptionEngine() }
                }
                .buttonStyle(.puhe)
            }
        } else {
            StatusPill(color: Theme.warning, text: "Starting…")
        }
    }

    private var versionText: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        return "Version \(version)"
    }

    // MARK: Sections

    private func problemSection(_ problem: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: "Last problem")
            Panel {
                SettingRow(title: "Something went wrong", detail: problem) {
                    HStack(spacing: 8) {
                        Button("Copy") { appState.copyToClipboard(problem) }
                            .buttonStyle(.puhe)
                        Button("Clear") { appState.lastProblem = nil }
                            .buttonStyle(.puhe)
                    }
                }
            }
        }
    }

    private var shortcutSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: "Shortcut")
            Panel {
                SettingRow(title: "Dictation key", detail: "Hold it in any app to talk.") {
                    MenuField(title: "Dictation key",
                              options: Hotkey.allCases.map { ($0, $0.title) },
                              selection: $appState.hotkey)
                }
                PanelDivider()
                SettingRow(title: "Mode") {
                    MenuField(title: "Mode",
                              options: [(false, "Hold to talk"), (true, "Press to start and stop")],
                              selection: $appState.toggleMode)
                }
                if appState.hotkey == .fn && appState.globeKeyHasSystemAction {
                    PanelDivider()
                    SettingRow(title: "Globe key does something else",
                               detail: "Set “Press 🌐 key to” to “Do Nothing” so it only starts Puhe.") {
                        Button("Keyboard Settings") {
                            AppState.openSystemSettings("com.apple.Keyboard-Settings.extension")
                        }
                        .buttonStyle(.puhe)
                    }
                }
                PanelDivider()
                SettingRow(title: "Sounds", detail: "A soft click when recording starts and stops.") {
                    Toggle("Sounds", isOn: $appState.playSounds)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                }
            }
            HStack(spacing: 6) {
                KeyCap("esc")
                Text("cancels a recording. Pressing \(Text(appState.hotkey.shortName).foregroundStyle(Theme.text)) with another key never records.")
            }
            .font(.system(size: 12))
            .foregroundStyle(Theme.textSecondary)
            .padding(.leading, 2)
            .padding(.top, 2)
        }
    }

    private var microphoneSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: "Microphone")
            Panel {
                SettingRow(title: "Input") {
                    MenuField(title: "Input",
                              options: [(String?.none, "System default")] + devices.map { (Optional($0.id), $0.name) },
                              selection: $appState.inputDeviceUID)
                }
            }
        }
    }

    private var afterSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: "After transcription")
            Panel {
                SettingRow(title: "Send text to",
                           detail: appState.autoPasteEnabled
                               ? "Pasted where you're typing. Your clipboard is restored after."
                               : "Copied to the clipboard, ready to paste.") {
                    Picker("Send text to", selection: $appState.autoPasteEnabled) {
                        Text("Clipboard").tag(false)
                        Text("Active app").tag(true)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .fixedSize()
                }
            }
        }
    }

    private var permissionsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: "Permissions")
            Panel {
                PermissionRow(
                    title: AppState.accessibilityPaneName,
                    detail: "Notices \(appState.hotkey.shortName) in other apps and pastes for you.",
                    granted: appState.hasAccessibilityPermission,
                    buttonTitle: "Open Settings"
                ) { appState.requestAccessibilityPermission() }
                PanelDivider()
                PermissionRow(
                    title: "Microphone",
                    detail: "Listens only while you dictate. Audio never leaves this Mac.",
                    granted: appState.microphonePermission == .authorized,
                    buttonTitle: appState.microphonePermission == .notDetermined ? "Allow" : "Open Settings"
                ) { appState.requestMicrophonePermission() }
            }
        }
    }

    private var generalSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: "General")
            Panel {
                SettingRow(title: "Open at login") {
                    Toggle("Open at login", isOn: Binding(
                        get: { appState.launchAtLogin },
                        set: { appState.launchAtLogin = $0 }
                    ))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
                }
                PanelDivider()
                SettingRow(title: "Check for updates automatically",
                           detail: "Asks GitHub once a day. Sends no audio or text.") {
                    Toggle("Check for updates automatically", isOn: $updater.automaticallyChecks)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                }
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 6) {
            Image(systemName: "lock.fill").font(.system(size: 10))
            Text("Free, open source and fully on-device.")
            Spacer()
            Link("Source code", destination: URL(string: "https://github.com/digiveljet/Puhe")!)
                .foregroundStyle(Theme.accentText)
        }
        .font(.system(size: 12))
        .foregroundStyle(Theme.textSecondary)
        .padding(.horizontal, 2)
    }
}

struct PermissionRow: View {
    let title: String
    let detail: String
    let granted: Bool
    let buttonTitle: String
    let action: () -> Void

    var body: some View {
        SettingRow(title: title, detail: detail) {
            if granted {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .bold))
                    Text("Allowed")
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.success)
                .transition(.opacity.combined(with: .scale(scale: 0.9)))
            } else {
                Button(buttonTitle, action: action)
                    .buttonStyle(.puhe)
                    .transition(.opacity)
            }
        }
        .animation(Theme.settle, value: granted)
        .accessibilityValue(granted ? "Allowed" : "Not allowed")
    }
}
