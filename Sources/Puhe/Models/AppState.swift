import Foundation
import AppKit

enum SetupPhase: Equatable {
    case notStarted
    case creatingVenv
    case installingDeps(progress: String)
    case downloadingModel(progress: String)
    case complete
    case failed(String)

    var description: String {
        switch self {
        case .notStarted: "Ready to set up"
        case .creatingVenv: "Creating Python environment..."
        case .installingDeps(let progress): "Installing dependencies... \(progress)"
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
    @Published var transcriptionHistory: [TranscriptionResult] = []
    @Published var isTranscriptionEngineReady: Bool = false
    @Published var autoPasteEnabled: Bool = UserDefaults.standard.bool(forKey: "autoPasteEnabled") {
        didSet { UserDefaults.standard.set(autoPasteEnabled, forKey: "autoPasteEnabled") }
    }
    @Published var toggleMode: Bool = UserDefaults.standard.bool(forKey: "toggleMode") {
        didSet { UserDefaults.standard.set(toggleMode, forKey: "toggleMode") }
    }
    @Published var pythonMemoryMB: Int?

    private lazy var audioRecorder = AudioRecorderService()
    private var recordingStartTime: Date?
    private var memoryPollTimer: Timer?

    static let appSupportURL: URL = {
        let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("Puhe")
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()

    var venvURL: URL { Self.appSupportURL.appendingPathComponent("venv") }
    var modelCacheURL: URL { Self.appSupportURL.appendingPathComponent("models") }

    /// Bump this when Python dependencies change to force re-setup
    static let setupVersion = "onnx-asr-1"

    func checkSetupStatus() {
        let venvPython = venvURL.appendingPathComponent("bin/python3").path
        let versionFile = venvURL.appendingPathComponent(".puhe-setup-version").path

        guard FileManager.default.fileExists(atPath: venvPython),
              let version = try? String(contentsOfFile: versionFile, encoding: .utf8),
              version.trimmingCharacters(in: .whitespacesAndNewlines) == Self.setupVersion
        else {
            isSetupComplete = false
            return
        }

        isSetupComplete = true
    }

    // MARK: - Transcription Engine

    func startTranscriptionEngine() async {
        TranscriptionService.shared.onProcessTerminated = { [weak self] in
            self?.isTranscriptionEngineReady = false
            self?.stopMemoryPolling()
            self?.pythonMemoryMB = nil
        }

        do {
            try await TranscriptionService.shared.start(
                venvURL: venvURL,
                modelCacheURL: modelCacheURL
            )
            isTranscriptionEngineReady = true
            startMemoryPolling()
        } catch {
            isTranscriptionEngineReady = false
            recordingState = .error("Failed to start engine: \(error.localizedDescription)")
        }
    }

    private func startMemoryPolling() {
        stopMemoryPolling()
        pollMemory()
        memoryPollTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.pollMemory()
            }
        }
    }

    private func stopMemoryPolling() {
        memoryPollTimer?.invalidate()
        memoryPollTimer = nil
    }

    private func pollMemory() {
        if let bytes = TranscriptionService.shared.pythonMemoryBytes() {
            pythonMemoryMB = Int(bytes / (1024 * 1024))
        } else {
            pythonMemoryMB = nil
        }
    }

    // MARK: - Recording

    func startRecording() {
        guard isTranscriptionEngineReady else { return }
        do {
            try audioRecorder.startRecording()
            recordingStartTime = Date()
            recordingState = .recording
        } catch {
            recordingState = .error("Recording failed: \(error.localizedDescription)")
        }
    }

    func stopRecordingAndTranscribe() {
        guard case .recording = recordingState else { return }

        let duration = recordingStartTime.map { Date().timeIntervalSince($0) } ?? 0
        let audioURL = audioRecorder.stopRecording()
        recordingStartTime = nil

        // Ignore very short presses — the model crashes on empty audio
        guard duration >= 0.3 else {
            audioRecorder.cleanupTempFile()
            recordingState = .idle
            return
        }

        recordingState = .transcribing

        Task {
            defer { audioRecorder.cleanupTempFile() }

            guard let audioURL else {
                recordingState = .error("No audio recorded")
                return
            }

            do {
                let result = try await TranscriptionService.shared.transcribe(audioPath: audioURL.path)
                lastTranscription = result
                transcriptionHistory.insert(result, at: 0)
                recordingState = .result(result.text)

                // Copy to clipboard
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(result.text, forType: .string)

                // Auto-paste if enabled
                if autoPasteEnabled {
                    simulatePaste()
                }

                // Auto-hide after 2 seconds
                try? await Task.sleep(for: .seconds(2))
                recordingState = .idle
            } catch TranscriptionError.notReady {
                isTranscriptionEngineReady = false
                recordingState = .error("Engine stopped — restarting...")
                await startTranscriptionEngine()
                if isTranscriptionEngineReady {
                    recordingState = .idle
                }
            } catch {
                recordingState = .error("Transcription failed: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Auto-Paste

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

    var hasAccessibilityPermission: Bool {
        AXIsProcessTrusted()
    }

    func requestAccessibilityPermission() {
        let options = [kAXTrustedCheckOptionPrompt.takeRetainedValue(): true] as CFDictionary
        AXIsProcessTrustedWithOptions(options)
    }
}
