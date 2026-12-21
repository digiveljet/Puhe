import SwiftUI

/// First-run guide: permissions, model download and a live test, on one screen.
struct OnboardingView: View {
    static let completedKey = "onboardingComplete"

    @EnvironmentObject var appState: AppState
    @AppStorage(completedKey) private var completed = false
    @Environment(\.dismissWindow) private var dismissWindow
    @Environment(\.controlActiveState) private var windowState
    @State private var setupService: SetupService?
    @State private var appeared = Date()

    private enum Step: Int, CaseIterable { case microphone, accessibility, model, tryIt }

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 10) {
                // The same orb that appears while you dictate, turning calmly as a welcome.
                // Animates only while this window is in front, so a long download in the background costs nothing.
                ParticleOrb(level: 0.2, thinking: false, active: windowState == .key)
                    .frame(width: 150, height: 120)
                    .padding(.top, -24)
                    .padding(.bottom, -14)
                Text("Set up Puhe")
                    .font(.system(size: 22, weight: .semibold))
                    .tracking(-0.4)
                    .foregroundStyle(Theme.text)
                Text("Dictate into any app. Your voice stays on this Mac.")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textSecondary)
            }
            .padding(.top, 44)
            .padding(.bottom, 26)

            Panel {
                StepRow(mark: mark(.microphone), title: "Allow the microphone",
                        detail: "Puhe listens only while you hold the key.") {
                    Button(appState.microphonePermission == .notDetermined ? "Allow" : "Open Settings") {
                        appState.requestMicrophonePermission()
                    }
                    .buttonStyle(style(for: .microphone))
                }
                PanelDivider()
                StepRow(mark: mark(.accessibility), title: "Allow \(AppState.accessibilityPaneName)",
                        detail: "So \(appState.hotkey.shortName) works in every app and text can be pasted for you.") {
                    Button("Open Settings") { appState.requestAccessibilityPermission() }
                        .buttonStyle(style(for: .accessibility))
                }
                PanelDivider()
                StepRow(mark: mark(.model), title: "Download the speech model",
                        detail: "About 470 MB, once. After that Puhe works offline.") {
                    modelButton
                } extra: {
                    modelStatus
                }
                PanelDivider()
                StepRow(mark: mark(.tryIt), title: "Try it", detail: tryItDetail) {
                    EmptyView()
                } extra: {
                    tryItExtra
                }
            }
            .padding(.horizontal, 24)

            HStack {
                Label("Nothing you say leaves your Mac", systemImage: "lock.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                Spacer()
                Button("Done") {
                    completed = true
                    dismissWindow(id: "settings")
                }
                // The current step owns the one filled button until only the optional try-out is left.
                .buttonStyle(PuheButtonStyle(kind: currentStep == nil || currentStep == .tryIt ? .primary : .secondary))
                .keyboardShortcut(.defaultAction)
                .disabled(!appState.isSetupComplete)
            }
            .padding(24)
        }
        .animation(Theme.settle, value: currentStep)
    }

    // MARK: Step state

    private func isDone(_ step: Step) -> Bool {
        switch step {
        case .microphone: appState.microphonePermission == .authorized
        case .accessibility: appState.hasAccessibilityPermission
        case .model: appState.isSetupComplete
        case .tryIt: triedIt
        }
    }

    private var currentStep: Step? { Step.allCases.first { !isDone($0) } }

    private func mark(_ step: Step) -> StepMark.State {
        if isDone(step) { return .done }
        return step == currentStep ? .current : .pending
    }

    private func style(for step: Step) -> PuheButtonStyle {
        PuheButtonStyle(kind: step == currentStep ? .primary : .secondary)
    }

    private var isSettingUp: Bool {
        switch appState.setupPhase {
        case .downloadingModel: true
        default: false
        }
    }

    private var triedIt: Bool {
        appState.lastTranscription.map { $0.timestamp > appeared } ?? false
    }

    private var tryItDetail: String {
        guard appState.isSetupComplete else { return "Once the model is in, dictate your first sentence." }
        guard appState.isTranscriptionEngineReady else { return "Preparing the speech engine for this Mac. The first time takes a few seconds." }
        return appState.toggleMode ? "Press the key, say something, press it again." : "Hold the key, say something, let go."
    }

    // MARK: Step content

    @ViewBuilder
    private var modelButton: some View {
        if isSettingUp {
            Button("Cancel") { setupService?.cancel() }
                .buttonStyle(.puhe)
        } else if case .failed = appState.setupPhase {
            Button("Try Again", action: startSetup)
                .buttonStyle(.puhePrimary)
        } else {
            Button("Download", action: startSetup)
                .buttonStyle(style(for: .model))
        }
    }

    @ViewBuilder
    private var modelStatus: some View {
        if isSettingUp {
            VStack(alignment: .leading, spacing: 6) {
                if case .downloadingModel = appState.setupPhase, let progress = appState.downloadProgress {
                    ProgressView(value: progress)
                    Text("Downloading \(appState.downloadProgressText ?? "")")
                } else {
                    ProgressView().progressViewStyle(.linear)
                    Text(appState.setupPhase.description).lineLimit(1).truncationMode(.middle)
                }
            }
            .font(.system(size: 11.5).monospacedDigit())
            .foregroundStyle(Theme.textSecondary)
            .transition(.opacity)
        } else if case .failed(let details) = appState.setupPhase {
            VStack(alignment: .leading, spacing: 6) {
                Text(SetupError.headline(for: details))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.warning)
                DisclosureGroup("Details") {
                    ScrollView {
                        Text(details)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(Theme.textSecondary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 96)
                    Button("Copy Details") { appState.copyToClipboard(details) }
                        .buttonStyle(.puhe)
                }
                .font(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
            }
            .transition(.opacity)
        }
    }

    @ViewBuilder
    private var tryItExtra: some View {
        if let text = appState.lastTranscription?.text, triedIt {
            Text("“\(text)”")
                .font(.system(size: 13))
                .foregroundStyle(Theme.text)
                .textSelection(.enabled)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 7))
                .transition(.opacity.combined(with: .move(edge: .top)))
        } else if appState.isTranscriptionEngineReady {
            HStack(spacing: 6) {
                Text(appState.toggleMode ? "Press" : "Hold")
                KeyCap(appState.hotkey.shortName)
                Text("and speak")
            }
            .font(.system(size: 12))
            .foregroundStyle(Theme.textSecondary)
        }
    }

    private func startSetup() {
        let service = SetupService(appState: appState)
        setupService = service
        Task {
            await service.runSetup()
            setupService = nil
        }
    }
}

/// Status mark at the start of a step: an empty ring, the current step's violet ring, or a check.
struct StepMark: View {
    enum State { case pending, current, done }
    let state: State

    var body: some View {
        ZStack {
            Circle()
                .strokeBorder(state == .pending ? Color.white.opacity(0.18) : Theme.accent, lineWidth: 1.5)
            if state == .done {
                Circle().fill(Theme.accent)
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
                Image(systemName: "checkmark")
                    .font(.system(size: 9, weight: .heavy))
                    .foregroundStyle(.white)
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
            } else if state == .current {
                Circle().fill(Theme.accent).frame(width: 6, height: 6)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .frame(width: 18, height: 18)
        .animation(Theme.settle, value: state)
        .accessibilityHidden(true)
    }
}

private struct StepRow<Action: View, Extra: View>: View {
    let mark: StepMark.State
    let title: String
    let detail: String
    @ViewBuilder let action: () -> Action
    @ViewBuilder var extra: () -> Extra

    init(mark: StepMark.State, title: String, detail: String,
         @ViewBuilder action: @escaping () -> Action,
         @ViewBuilder extra: @escaping () -> Extra = { EmptyView() }) {
        self.mark = mark
        self.title = title
        self.detail = detail
        self.action = action
        self.extra = extra
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            StepMark(state: mark)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(mark == .done ? Theme.textSecondary : Theme.text)
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                extra()
                    .padding(.top, 4)
            }
            Spacer(minLength: 8)
            if mark != .done {
                action()
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
        .background(mark == .current ? Color.white.opacity(0.025) : .clear)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(title)\(mark == .done ? ", done" : "")")
    }
}
