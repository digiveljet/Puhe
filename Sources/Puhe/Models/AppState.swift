import Foundation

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
    @Published var isSetupComplete: Bool = false
    @Published var setupPhase: SetupPhase = .notStarted
    @Published var downloadProgress: Double?
    @Published var downloadProgressText: String?
    @Published var recordingState: RecordingState = .idle
    @Published var lastTranscription: TranscriptionResult?
    @Published var transcriptionHistory: [TranscriptionResult] = []
    @Published var isTranscriptionEngineReady: Bool = false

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
}
