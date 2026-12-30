import SwiftUI

struct ContentView: View {
    @EnvironmentObject var appState: AppState
    @AppStorage(OnboardingView.completedKey) private var onboardingComplete = false

    var body: some View {
        ZStack {
            if onboardingComplete {
                SettingsView()
                    .transition(.opacity)
            } else {
                OnboardingView()
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.25), value: onboardingComplete)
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
    @FocusState private var focusedEntry: UUID?

    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(.horizontal, 24)
                .padding(.top, 40)
                .padding(.bottom, 18)

            if let error = headerProblem {
                Text(error)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.warning)
                    .lineLimit(3)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 16)
            }

            if let progress = appState.modelUpgradeProgress {
                Text("Getting a more accurate speech model: \(Int(progress * 100))%. You can keep dictating.")
                    .font(.system(size: 12).monospacedDigit())
                    .foregroundStyle(Theme.textSecondary)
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
                    dictionarySection
                    microphoneSection
                    afterSection
                    permissionsSection
                    SpeechModelSection()
                    generalSection
                    footer
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.never)
        }
        .frame(height: 640)
        .onAppear {
            devices = AudioRecorderService.inputDevices()
            appState.dictionary.removeAll(where: \.isBlank)
            appState.refreshLaunchAtLogin()
        }
        // Back from System Settings, where it can be changed too.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            appState.refreshLaunchAtLogin()
        }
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

    /// Why there is no dictation right now, if something went wrong.
    private var headerProblem: String? {
        if appState.isTranscriptionEngineReady || appState.isDownloadingModel { return nil }
        if case .failed(let details) = appState.setupPhase { return SetupError.headline(for: details) }
        return appState.engineError
    }

    @ViewBuilder
    private var engineStatus: some View {
        if appState.isDownloadingModel {
            StatusPill(color: Theme.warning, text: appState.downloadProgress.map { "Downloading \(Int($0 * 100))%" } ?? "Preparing…")
        } else if !appState.isSetupComplete {
            HStack(spacing: 8) {
                StatusPill(color: Theme.danger, text: "No speech model")
                Button(headerProblem == nil ? "Download" : "Try Again") { appState.downloadModel() }
                    .buttonStyle(.puhePrimary)
            }
        } else if appState.isTranscriptionEngineReady {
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
                PanelDivider()
                SettingRow(title: "Pause music and video", detail: "While you dictate. Playback continues when you stop.") {
                    Toggle("Pause music and video", isOn: $appState.pauseMedia)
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

    private var dictionarySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: "Dictionary")
            Panel {
                SettingRow(title: "Your words", detail: "Names and terms Puhe should spell your way.") {
                    Button("Add Word") {
                        let entry = DictionaryEntry()
                        appState.dictionary.insert(entry, at: 0)
                        // The new field exists only after the next view update.
                        DispatchQueue.main.async { focusedEntry = entry.id }
                    }
                    .buttonStyle(.puhe)
                }
                ForEach(appState.dictionary) { entry in
                    PanelDivider()
                    dictionaryRow(entry)
                }
            }
            if !appState.dictionary.isEmpty {
                Text("Still comes out wrong? After “instead of”, type what Puhe writes now.")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.leading, 2)
                    .padding(.top, 2)
            }
        }
    }

    private func dictionaryRow(_ entry: DictionaryEntry) -> some View {
        HStack(spacing: 8) {
            PuheTextField(title: "Word", prompt: "Word or name", text: dictionaryText(entry.id, \.written))
                .focused($focusedEntry, equals: entry.id)
            Text("instead of")
                .font(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize()
                .accessibilityHidden(true)
            PuheTextField(title: "Instead of", prompt: "Optional", text: dictionaryText(entry.id, \.heard))
            Button {
                appState.dictionary.removeAll { $0.id == entry.id }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: 24, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Remove")
            .accessibilityLabel("Remove \(entry.written)")
        }
        .padding(.leading, 14)
        .padding(.trailing, 8)
        .padding(.vertical, 8)
    }

    /// Looked up by id, not index: a field that is still being edited can write once more after its row is removed.
    private func dictionaryText(_ id: UUID, _ field: WritableKeyPath<DictionaryEntry, String>) -> Binding<String> {
        Binding(
            get: { appState.dictionary.first { $0.id == id }?[keyPath: field] ?? "" },
            set: { text in
                guard let index = appState.dictionary.firstIndex(where: { $0.id == id }) else { return }
                appState.dictionary[index][keyPath: field] = text
            }
        )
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
                               ? "Pasted where you're typing, and your clipboard is restored. Press left ⇧ with \(appState.hotkey.shortName) to only copy."
                               : "Copied to the clipboard. Press left ⇧ with \(appState.hotkey.shortName) to paste instead.") {
                    Picker("Send text to", selection: $appState.autoPasteEnabled) {
                        Text("Clipboard").tag(false)
                        Text("Active app").tag(true)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .fixedSize()
                }
                PanelDivider()
                SettingRow(title: "Remove filler words", detail: "Leaves out “um”, “uh” and phrases said twice in a row.") {
                    Toggle("Remove filler words", isOn: $appState.removeFillers)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                }
                PanelDivider()
                SettingRow(title: "New paragraph after a pause", detail: "Finish a sentence, then wait about three seconds.") {
                    Toggle("New paragraph after a pause", isOn: $appState.splitParagraphs)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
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
                        set: { appState.setLaunchAtLogin($0) }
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
