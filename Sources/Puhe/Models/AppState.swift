import Foundation
import AppKit
import AVFoundation
import FluidAudio
import Network
import ServiceManagement
import os

enum SetupPhase: Equatable {
    case notStarted
    case downloadingModel(progress: String)
    case complete
    case failed(String)

    var description: String {
        switch self {
        case .notStarted: "Ready to set up"
        case .downloadingModel(let progress): "Downloading model... \(progress)"
        case .complete: "Setup complete"
        case .failed(let error): "Setup failed: \(error)"
        }
    }
}

enum RecordingState: Equatable {
    case idle
    case recording
    case transcribing
    case result(String)
    case error(String)
}

@MainActor
class AppState: ObservableObject {
    static let shared = AppState()

    @Published var isSetupComplete: Bool = false
    @Published var setupPhase: SetupPhase = .notStarted
    @Published var downloadProgress: Double?
    @Published var downloadProgressText: String?
    @Published var recordingState: RecordingState = .idle
    @Published var lastTranscription: TranscriptionResult?
    @Published var transcriptionHistory: [TranscriptionResult] = AppState.loadHistory() {
        didSet { saveHistory() }
    }
    @Published var isTranscriptionEngineReady: Bool = false
    /// 0...1 while a better speech model downloads in the background.
    @Published private(set) var modelUpgradeProgress: Double?
    @Published private(set) var isUpgradingModel = false
    @Published var engineError: String?
    /// Technical detail of the last failed recording, transcription or setting, shown in Settings.
    @Published var lastProblem: String?
    @Published var autoPasteEnabled: Bool = UserDefaults.standard.object(forKey: "autoPasteEnabled") as? Bool ?? true {
        didSet { UserDefaults.standard.set(autoPasteEnabled, forKey: "autoPasteEnabled") }
    }
    @Published var toggleMode: Bool = UserDefaults.standard.bool(forKey: "toggleMode") {
        didSet { UserDefaults.standard.set(toggleMode, forKey: "toggleMode") }
    }
    @Published var hotkey: Hotkey = Hotkey(rawValue: UserDefaults.standard.string(forKey: "hotkey") ?? "") ?? .fn {
        didSet { UserDefaults.standard.set(hotkey.rawValue, forKey: "hotkey") }
    }
    @Published var playSounds: Bool = UserDefaults.standard.bool(forKey: "playSounds") {
        didSet { UserDefaults.standard.set(playSounds, forKey: "playSounds") }
    }
    @Published var pauseMedia: Bool = UserDefaults.standard.bool(forKey: "pauseMedia") {
        didSet { UserDefaults.standard.set(pauseMedia, forKey: "pauseMedia") }
    }
    /// nil means the system default input.
    @Published var inputDeviceUID: String? = UserDefaults.standard.string(forKey: "inputDeviceUID") {
        didSet {
            UserDefaults.standard.set(inputDeviceUID, forKey: "inputDeviceUID")
            prepareMicrophone()
        }
    }
    @Published var removeFillers: Bool = UserDefaults.standard.object(forKey: "removeFillers") as? Bool ?? true {
        didSet { UserDefaults.standard.set(removeFillers, forKey: "removeFillers") }
    }
    @Published var splitParagraphs: Bool = UserDefaults.standard.object(forKey: "splitParagraphs") as? Bool ?? true {
        didSet { UserDefaults.standard.set(splitParagraphs, forKey: "splitParagraphs") }
    }
    /// Words the user wants spelled their way, newest first.
    @Published var dictionary: [DictionaryEntry] = UserDefaults.standard.data(forKey: "dictionary")
        .flatMap { try? JSONDecoder().decode([DictionaryEntry].self, from: $0) } ?? [] {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(dictionary), forKey: "dictionary") }
    }
    /// Left Shift was pressed with the hotkey: this recording is pasted if text is normally copied, and the other way round.
    @Published private(set) var isSwapped = false
    var willPaste: Bool { autoPasteEnabled != isSwapped }
    @Published private(set) var resultWasPasted = false
    /// The latest words of the recording in progress, for the overlay. What gets pasted comes from the full recording.
    @Published var liveText = ""
    let meter = AudioMeter()
    let mediaPauser = MediaPauser()
    @Published private(set) var hasAccessibilityPermission = AXIsProcessTrusted()
    @Published private(set) var microphonePermission = AVCaptureDevice.authorizationStatus(for: .audio)

    private lazy var audioRecorder: AudioRecorderService = {
        let recorder = AudioRecorderService()
        recorder.onLevel = { level, brightness in
            DispatchQueue.main.async {
                // Late readings must not bring the orb back to life.
                guard AppState.shared.recordingState == .recording else { return }
                AppState.shared.meter.reading = (level, brightness)
            }
        }
        return recorder
    }()
    /// When the microphone started to listen; nil while it is still starting.
    @Published private(set) var recordingStartTime: Date?
    /// When the hotkey was pressed for the latest recording. Also tells whether an answer from the microphone is late.
    private var pressTime = Date()
    private var hideTask: Task<Void, Never>?
    private var liveTextTask: Task<Void, Never>?
    @Published private(set) var isStartingEngine = false
    /// Bumped on cancel so a transcription that finishes afterwards is dropped.
    private var transcriptionGeneration = 0

    nonisolated static let appSupportURL: URL = {
        let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("Puhe")
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()

    func checkSetupStatus() {
        isSetupComplete = SpeechModel.installed != nil
    }

    func markSetupComplete() throws {
        try SpeechModel.current.markInstalled()
        setupPhase = .complete
        isSetupComplete = true
    }

    // MARK: - Speech Model

    @Published private var setup: SetupService?

    var isDownloadingModel: Bool {
        if case .downloadingModel = setupPhase { true } else { false }
    }

    /// Also fetches a fresh copy of an installed model. The old one keeps working until the new one is complete.
    func downloadModel() {
        guard setup == nil else { return }
        let service = SetupService(appState: self)
        setup = service
        Task {
            await service.runSetup()
            setup = nil
        }
    }

    func cancelModelDownload() { setup?.cancel() }

    /// Not while something uses the model or is about to. An earlier model stays: it is there because a newer one is
    /// on its way or doesn't run on this Mac, and Puhe can't download it again.
    var canRemoveModel: Bool {
        setup == nil && !isStartingEngine && !isUpgradingModel
            && recordingState != .recording && recordingState != .transcribing
    }

    func removeModel() async {
        guard canRemoveModel, SpeechModel.installed == nil || SpeechModel.installed == .current else { return }
        isTranscriptionEngineReady = false
        isSetupComplete = false
        engineError = nil
        setupPhase = .notStarted
        SpeechModel.removeAll()
        await TranscriptionService.shared.shutdown()
    }

    /// Frees the space of earlier models, and of the Python engine (`venv`, `models`) from before the native one.
    private func removeOldEngines() {
        let old = SpeechModel.allCases.filter { $0 != .current }.map(\.directory)
            + ["venv", "models"].map(Self.appSupportURL.appendingPathComponent)
        for url in old { try? FileManager.default.removeItem(at: url) }
    }

    /// Moves an install with an earlier model to the current one. Dictation keeps using the old model until the new
    /// one is loaded. The download is about 630 MB, so it runs only while the network is good for that.
    private func upgradeModel() async {
        // A Mac that couldn't run the model gets another try with the next version, not another download every launch.
        let attempt = "\(SpeechModel.current.rawValue) \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] ?? "")"
        guard !isUpgradingModel, SpeechModel.installed != .current,
              UserDefaults.standard.string(forKey: "failedModelUpgrade") != attempt else { return }
        isUpgradingModel = true
        defer { isUpgradingModel = false }

        while await !downloadUpgrade() {}
        do {
            try await TranscriptionService.shared.load(.current)
            try SpeechModel.current.markInstalled()
            removeOldEngines()
        } catch {
            // FluidAudio has already fetched damaged files again once by now, so this Mac can't run it.
            UserDefaults.standard.set(attempt, forKey: "failedModelUpgrade")
            try? FileManager.default.removeItem(at: SpeechModel.current.directory)
            report("The new speech model didn't start on this Mac, so Puhe keeps using the old one: \(error.localizedDescription)")
        }
    }

    /// False if the download has to be tried again. What was downloaded so far is kept.
    private func downloadUpgrade() async -> Bool {
        await Self.waitForNetwork(goodForDownload: true)
        modelUpgradeProgress = 0
        defer { modelUpgradeProgress = nil }
        let download = Task {
            try await TranscriptionService.downloadModel { progress in
                guard case .downloading = progress.phase else { return }
                Task { @MainActor in
                    // A late callback must not bring the message back.
                    guard AppState.shared.modelUpgradeProgress != nil else { return }
                    AppState.shared.modelUpgradeProgress = progress.fractionCompleted
                }
            }
        }
        let watch = Task {
            await Self.waitForNetwork(goodForDownload: false)
            if !Task.isCancelled { download.cancel() }
        }
        defer { watch.cancel() }
        do {
            try await download.value
            return true
        } catch {
            guard !download.isCancelled else { return false }
            Self.log.error("Speech model download failed: \(error.localizedDescription, privacy: .public)")
            modelUpgradeProgress = nil
            try? await Task.sleep(for: .seconds(3600))
            return false
        }
    }

    /// Good means online, not on a phone hotspot and not in Low Data Mode.
    private static func waitForNetwork(goodForDownload good: Bool) async {
        for await path in NWPathMonitor() where (path.status == .satisfied && !path.isExpensive && !path.isConstrained) == good {
            return
        }
    }

    /// Maps FluidAudio's download progress onto the onboarding step.
    func applyDownloadProgress(_ progress: DownloadProgress) {
        // Callbacks hop to the main actor on their own; a late one must not undo "complete" or "cancelled".
        guard case .downloadingModel = setupPhase else { return }
        switch progress.phase {
        case .listing:
            setupPhase = .downloadingModel(progress: "Checking files...")
        case .downloading(let done, let total):
            downloadProgress = progress.fractionCompleted
            downloadProgressText = "file \(min(done + 1, total)) of \(total)"
        case .compiling:
            setupPhase = .downloadingModel(progress: "Preparing for this Mac...")
            downloadProgress = nil
        }
    }

    // MARK: - Transcription Engine

    /// Load or compile failures of model files that exist on disk.
    private static func isDamagedModel(_ error: Error) -> Bool {
        if error is AsrModelsError { return true }
        switch error as? ASRError {
        case .modelLoadFailed, .modelCompilationFailed, .encoderInstantiationFailed: return true
        default: return false
        }
    }

    /// `reload` switches to a model that was just downloaded; until then the running one keeps working.
    func startTranscriptionEngine(reload: Bool = false) async {
        guard !isStartingEngine, reload || !isTranscriptionEngineReady else { return }
        isStartingEngine = true
        engineError = nil
        defer { isStartingEngine = false }

        do {
            if reload {
                try await TranscriptionService.shared.load(.current)
            } else {
                try await TranscriptionService.shared.start()
            }
            isTranscriptionEngineReady = true
            prepareMicrophone()
            if SpeechModel.installed == .current {
                removeOldEngines()
            } else {
                Task { await upgradeModel() }
            }
        } catch where Self.isDamagedModel(error) {
            // The files are there but won't load (damaged download, disk error): fetch them again in setup.
            isTranscriptionEngineReady = false
            if let model = SpeechModel.installed { try? FileManager.default.removeItem(at: model.directory) }
            try? FileManager.default.removeItem(at: SpeechModel.markerURL)
            isSetupComplete = false
            setupPhase = .notStarted
            engineError = "The speech model was damaged. Download it again in Puhe settings."
            NotificationCenter.default.post(name: .openSettings, object: nil)
        } catch {
            isTranscriptionEngineReady = false
            engineError = error.localizedDescription
        }
    }

    // MARK: - Recording

    func startRecording() {
        switch recordingState {
        case .idle, .result, .error: break
        case .recording, .transcribing: return
        }

        guard isTranscriptionEngineReady else {
            if !isSetupComplete {
                show(.error("Puhe has no speech model yet. Download it in Settings."), hideAfter: 3)
                NotificationCenter.default.post(name: .openSettings, object: nil)
            } else if isStartingEngine {
                show(.error("Engine is still starting, try again in a moment"), hideAfter: 3)
            } else {
                show(.error("Engine stopped, restarting..."), hideAfter: 3)
                Task { await startTranscriptionEngine() }
            }
            return
        }

        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            break
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .audio) { _ in }
            return
        default:
            show(.error("Microphone access is off. Turn it on in System Settings."), hideAfter: 4)
            return
        }

        // Show it at once; the microphone starts meanwhile.
        let pressed = Date()
        pressTime = pressed
        recordingStartTime = nil
        isSwapped = false
        show(.recording)
        if pauseMedia { mediaPauser.start() }
        startLiveText()
        let started = audioRecorder.start(deviceUID: inputDeviceUID)
        Task {
            for await error in started {
                guard let error else {
                    Self.log.info("Microphone on after \(Self.milliseconds(since: pressed)) ms")
                    guard pressTime == pressed, recordingState == .recording else { return }
                    recordingStartTime = Date()
                    playSound("Tink")
                    return
                }
                report("Recording failed: \(error.localizedDescription)")
                // Also when the key is already up, but not over a newer recording or one that was cancelled.
                guard pressTime == pressed else { return }
                liveTextTask?.cancel()
                transcriptionGeneration += 1
                show(.error("Couldn't start the microphone. Check Input in Puhe settings."), hideAfter: 4)
            }
        }
    }

    /// Keeps the microphone connected, so that the next recording starts without a wait.
    func prepareMicrophone() {
        audioRecorder.prepare(deviceUID: inputDeviceUID)
    }

    private func discardRecording() {
        let stopped = audioRecorder.stop(nextDeviceUID: inputDeviceUID)
        Task { for await case let url? in stopped { try? FileManager.default.removeItem(at: url) } }
    }

    private static func milliseconds(since start: Date) -> Int { Int(Date().timeIntervalSince(start) * 1000) }

    private func startLiveText() {
        liveText = ""
        let previous = liveTextTask
        liveTextTask = Task {
            await previous?.value
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(400))
                guard !Task.isCancelled else { return }
                let text = await TranscriptionService.shared.liveText(
                    from: audioRecorder.recentAudio(), dictionary: dictionary, removeFillers: removeFillers)
                // During a pause the oldest words leave the 12 s being heard; keep showing them.
                if !Task.isCancelled, let text, !Self.isEnd(text, of: liveText) { liveText = text }
            }
        }
    }

    /// Ignores case and punctuation, which the model decides again on every pass.
    nonisolated static func isEnd(_ end: String, of text: String) -> Bool {
        func words(_ text: String) -> [String] {
            text.lowercased().split(whereSeparator: \.isWhitespace).map { $0.trimmingCharacters(in: .punctuationCharacters) }
        }
        let endWords = words(end)
        return words(text).suffix(endWords.count) == endWords[...]
    }

    func stopRecordingAndTranscribe() {
        guard case .recording = recordingState else { return }
        liveTextTask?.cancel()

        let released = Date()
        let duration = recordingStartTime.map { released.timeIntervalSince($0) } ?? 0
        let wasListening = recordingStartTime != nil
        recordingStartTime = nil
        meter.reading = (0, 0)

        // Ignore very short presses — the model crashes on empty audio
        guard duration >= 0.3 else {
            discardRecording()
            if !wasListening, released.timeIntervalSince(pressTime) >= 0.6 {
                show(.error("The microphone wasn't ready yet. Wait for the red light and try again."), hideAfter: 4)
            } else {
                show(.idle)
            }
            return
        }

        show(.transcribing)
        playSound("Pop")
        let generation = transcriptionGeneration
        let stopped = audioRecorder.stop(nextDeviceUID: inputDeviceUID)

        Task {
            guard let audioURL = await stopped.first(where: { _ in true }) ?? nil else {
                // The microphone never started, and its own error says so.
                if generation == transcriptionGeneration, recordingState == .transcribing { show(.idle) }
                return
            }
            defer { try? FileManager.default.removeItem(at: audioURL) }
            await liveTextTask?.value

            do {
                let result = try await TranscriptionService.shared.transcribe(
                    audioPath: audioURL.path, dictionary: dictionary,
                    removeFillers: removeFillers, splitParagraphs: splitParagraphs)
                Self.log.info("Text \(Self.milliseconds(since: released)) ms after letting go, \(Int(result.audioDuration * 10) * 100) ms of audio")
                guard generation == transcriptionGeneration else { return }
                guard !result.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    show(.error("No speech heard. Check your microphone and try again."), hideAfter: 3)
                    return
                }
                // While still transcribing, so no new recording can start and get the ⌘V as a key chord.
                let wantsPaste = willPaste && !Self.isInOwnWindowWithoutText
                var paste = false
                if wantsPaste && hasAccessibilityPermission {
                    paste = await modifiersAreReleased()
                    guard generation == transcriptionGeneration else { return }
                }
                lastTranscription = result
                transcriptionHistory.insert(result, at: 0)
                resultWasPasted = paste
                if wantsPaste && !hasAccessibilityPermission {
                    show(.error("Copied, not pasted. Allow pasting in Puhe Settings › Permissions."), hideAfter: 5)
                } else {
                    show(.result(result.text), hideAfter: 2)
                }

                if paste {
                    pasteKeepingClipboard(result.text)
                } else {
                    copyToClipboard(result.text)
                }
            } catch ASRError.invalidAudioData {
                // Under FluidAudio's 0.3 s of samples. After a short press that's a stray tap.
                guard generation == transcriptionGeneration else { return }
                if duration < 1 {
                    show(.idle)
                } else {
                    show(.error("No sound from the microphone. Check Input in Puhe settings."), hideAfter: 4)
                }
            } catch {
                // A cancelled request must not touch the overlay of whatever the user is doing now.
                guard generation == transcriptionGeneration else { return }
                // The overlay can't be clicked, so say what to do; the technical detail lives in Settings.
                if let error = error as? TranscriptionError, error.needsEngineRestart {
                    show(.error("Speech engine restarting. Try again shortly."), hideAfter: 4)
                    await startTranscriptionEngine()
                } else {
                    report("Transcription failed: \(error.localizedDescription)")
                    show(.error("Couldn't transcribe that. Try again."), hideAfter: 4)
                }
            }
        }
    }

    /// Esc, or the hotkey used as part of a key chord: drop the recording or its pending result.
    func cancelRecording() {
        switch recordingState {
        case .recording:
            liveTextTask?.cancel()
            discardRecording()
            pressTime = Date()
            recordingStartTime = nil
            meter.reading = (0, 0)
            show(.idle)
        case .transcribing:
            transcriptionGeneration += 1
            show(.idle)
        case .idle, .result, .error:
            break
        }
    }

    private func playSound(_ name: String) {
        guard playSounds, let sound = NSSound(named: name) else { return }
        sound.volume = 0.35
        sound.play()
    }

    private static let log = Logger(subsystem: "com.digiveljet.puhe", category: "app")

    /// Logs a failure (visible in Console.app) and keeps it for Settings.
    private func report(_ detail: String) {
        Self.log.error("\(detail, privacy: .public)")
        lastProblem = detail
    }

    /// Sets the overlay state. A pending auto-hide is cancelled so it can't hide a newer state.
    private func show(_ state: RecordingState, hideAfter seconds: Double? = nil) {
        hideTask?.cancel()
        hideTask = nil
        if state != .recording { mediaPauser.stop() }
        recordingState = state
        guard let seconds else { return }
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            self?.recordingState = .idle
        }
    }

    // MARK: - History

    private static let historyLimit = 50
    private static var historyURL: URL { appSupportURL.appendingPathComponent("history.json") }

    private static func loadHistory() -> [TranscriptionResult] {
        guard let data = try? Data(contentsOf: historyURL) else { return [] }
        return (try? JSONDecoder().decode([TranscriptionResult].self, from: data)) ?? []
    }

    private func saveHistory() {
        // Assigning inside didSet doesn't re-run didSet, so trim and save in one pass.
        if transcriptionHistory.count > Self.historyLimit {
            transcriptionHistory.removeLast(transcriptionHistory.count - Self.historyLimit)
        }
        if let data = try? JSONEncoder().encode(transcriptionHistory) {
            try? data.write(to: Self.historyURL, options: .atomic)
        }
    }

    func clearHistory() {
        transcriptionHistory = []
        lastTranscription = nil
    }

    // MARK: - Clipboard

    func copyToClipboard(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    /// Pastes `text` into the front app, then puts back whatever the user had copied before.
    private func pasteKeepingClipboard(_ text: String) {
        let pasteboard = NSPasteboard.general
        let saved: [NSPasteboardItem] = (pasteboard.pasteboardItems ?? []).map { item in
            let copy = NSPasteboardItem()
            for type in item.types {
                if let data = item.data(forType: type) { copy.setData(data, forType: type) }
            }
            return copy
        }

        copyToClipboard(text)
        let ourChange = pasteboard.changeCount
        simulatePaste()

        // Slow apps read the clipboard a while after the keystroke arrives.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            guard pasteboard.changeCount == ourChange, !saved.isEmpty else { return }
            pasteboard.clearContents()
            pasteboard.writeObjects(saved)
        }
    }

    // MARK: - Auto-Paste

    func swapDestination() {
        if recordingState == .recording || recordingState == .transcribing { isSwapped = true }
    }

    /// Trying it out on the welcome screen: ⌘V would only beep there.
    private static var isInOwnWindowWithoutText: Bool { NSApp.isActive && !(NSApp.keyWindow?.firstResponder is NSText) }

    /// Shift, or the dictation key in toggle mode, that is still held can turn the pasted ⌘V into ⇧⌘V or ⌥⌘V, which do
    /// something else in many apps. Waits up to a second; false if one is still down, and then the text is copied instead.
    private func modifiersAreReleased() async -> Bool {
        for _ in 0..<40 {
            if CGEventSource.flagsState(.hidSystemState).isDisjoint(with: [.maskShift, .maskAlternate, .maskControl]) { return true }
            try? await Task.sleep(for: .milliseconds(25))
        }
        return false
    }

    private func simulatePaste() {
        // Small delay to ensure clipboard is set and focus returns to target app
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            let source = CGEventSource(stateID: .combinedSessionState)
            // 0x09 = 'v' key
            let keyDown = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: true)
            let keyUp = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: false)
            keyDown?.flags = .maskCommand
            keyUp?.flags = .maskCommand
            keyDown?.post(tap: .cghidEventTap)
            keyUp?.post(tap: .cghidEventTap)
        }
    }

    // MARK: - Permissions and system settings

    /// macOS has no change notification for these, so the app polls.
    func refreshPermissions() {
        let accessibility = AXIsProcessTrusted()
        if accessibility != hasAccessibilityPermission { hasAccessibilityPermission = accessibility }
        let microphone = AVCaptureDevice.authorizationStatus(for: .audio)
        if microphone != microphonePermission {
            microphonePermission = microphone
            prepareMicrophone()
        }
    }

    /// macOS 27.3 renamed the Accessibility privacy pane; the permission itself is the same.
    static let accessibilityPaneName = ProcessInfo.processInfo.isOperatingSystemAtLeast(
        OperatingSystemVersion(majorVersion: 27, minorVersion: 3, patchVersion: 0)
    ) ? "System & App Protection Override" : "Accessibility"

    func requestAccessibilityPermission() {
        let options = [kAXTrustedCheckOptionPrompt.takeRetainedValue(): true] as CFDictionary
        // The prompt only appears while Puhe has no Accessibility entry yet; otherwise the call does nothing.
        if !AXIsProcessTrustedWithOptions(options) {
            Self.openSystemSettings("com.apple.preference.security?Privacy_Accessibility")
        }
    }

    private weak var windowBeforePrompt: NSWindow?

    func requestMicrophonePermission() {
        if microphonePermission == .notDetermined {
            windowBeforePrompt = NSApp.keyWindow
            AVCaptureDevice.requestAccess(for: .audio) { _ in
                Task { @MainActor in
                    AppState.shared.refreshPermissions()
                    await AppState.shared.raiseWindowAfterPrompt()
                }
            }
        } else {
            Self.openSystemSettings("com.apple.preference.security?Privacy_Microphone")
        }
    }

    /// The system prompt hands focus back to the previously active app, not to a menu bar app.
    /// The answer arrives while the prompt is still closing, so wait for it to finish before raising.
    private func raiseWindowAfterPrompt() async {
        try? await Task.sleep(for: .milliseconds(500))
        guard let window = windowBeforePrompt, window.isVisible else { return }
        NSApp.activate(ignoringOtherApps: true)
        // Activation is cooperative on macOS 14+ and can be refused, so also raise the window itself.
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
        Self.log.info("Raised window after microphone prompt; app active: \(NSApp.isActive)")
    }

    /// True when the Globe key also triggers a system action (emoji, dictation, input source).
    var globeKeyHasSystemAction: Bool {
        let value = UserDefaults(suiteName: "com.apple.HIToolbox")?.object(forKey: "AppleFnUsageType") as? Int
        return value != 0
    }

    /// Asking macOS takes a few milliseconds, so not on every redraw: `refreshLaunchAtLogin` reads it.
    @Published private(set) var launchAtLogin = false

    func refreshLaunchAtLogin() {
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    func setLaunchAtLogin(_ newValue: Bool) {
        do {
            if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            report("Open at Login failed: \(error.localizedDescription)")
            // Happens when macOS remembers another build of Puhe, or when the user turned Puhe off there.
            SMAppService.openSystemSettingsLoginItems()
            show(.error("macOS refused. \(newValue ? "Add Puhe with the + button" : "Remove Puhe") in Login Items, which is now open."),
                 hideAfter: 8)
        }
        refreshLaunchAtLogin()
    }

    static func openSystemSettings(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }
}
