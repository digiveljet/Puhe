import FluidAudio
import Foundation

/// Runs Parakeet TDT 0.6B v3 in-process with FluidAudio (Core ML, Apple Neural Engine). No Python.
@MainActor
final class TranscriptionService {
    static let shared = TranscriptionService()

    private var manager: AsrManager?
    private init() {}

    var isReady: Bool { manager != nil }

    /// Where the Core ML model lives: Application Support/Puhe/engine/parakeet-tdt-0.6b-v3.
    /// Not `models/`, which older versions filled with the Python engine's ONNX files.
    static var modelDirectory: URL {
        AppState.appSupportURL
            .appendingPathComponent("engine")
            .appendingPathComponent(AsrModels.defaultCacheDirectory(for: .v3).lastPathComponent)
    }

    static var isModelDownloaded: Bool {
        AsrModels.modelsExist(at: modelDirectory, version: .v3)
    }

    /// Downloads the model if needed. Compiling for this Mac's Neural Engine happens here too and takes a while once.
    static func downloadModel(progress: @escaping ProgressHandler) async throws {
        try await AsrModels.download(to: modelDirectory, version: .v3, progressHandler: progress)
    }

    func start() async throws {
        guard manager == nil else { return }
        guard Self.isModelDownloaded else { throw TranscriptionError.modelMissing }
        let models = try await AsrModels.load(from: Self.modelDirectory, version: .v3)
        let manager = AsrManager(config: .default)
        try await manager.loadModels(models)
        self.manager = manager
    }

    func transcribe(
        audioPath: String, dictionary: [DictionaryEntry], removeFillers: Bool, splitParagraphs: Bool
    ) async throws -> TranscriptionResult {
        guard let manager else { throw TranscriptionError.notReady }
        await manager.setCustomVocabulary(dictionary.words.map { CustomVocabularyTerm(text: $0) })
        var state = TdtDecoderState.make()
        let result = try await manager.transcribe(URL(fileURLWithPath: audioPath), decoderState: &state)
        var paragraphs = splitParagraphs ? Paragraphs.split(result.text, timings: result.tokenTimings ?? []) : [result.text]
        if removeFillers { paragraphs = FillerWords.remove(from: paragraphs, keeping: dictionary.phrases) }
        return TranscriptionResult(
            text: paragraphs.map(dictionary.apply).joined(separator: "\n\n"),
            audioDuration: result.duration,
            processingTime: result.processingTime
        )
    }

    func shutdown() async {
        await manager?.cleanup()
        manager = nil
    }
}

enum TranscriptionError: LocalizedError {
    case modelMissing
    case notReady

    var errorDescription: String? {
        switch self {
        case .modelMissing: "The speech model isn't downloaded. Run setup again."
        case .notReady: "Speech engine is not ready"
        }
    }

    /// The engine has to be started (again) before it can transcribe.
    var needsEngineRestart: Bool { self == .notReady }
}
