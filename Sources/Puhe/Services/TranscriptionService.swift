import FluidAudio
import Foundation

/// Runs the speech model (Parakeet) in-process with FluidAudio (Core ML, Apple Neural Engine). No Python.
@MainActor
final class TranscriptionService {
    static let shared = TranscriptionService()

    private var manager: AsrManager?
    private init() {}

    var isReady: Bool { manager != nil }

    /// Downloads the current model if needed. Compiling for this Mac's Neural Engine happens here too and takes a while once.
    static func downloadModel(progress: @escaping ProgressHandler) async throws {
        try await AsrModels.download(to: SpeechModel.current.directory, version: SpeechModel.current.version) { step in
            // FluidAudio counts the download as the first half and compiling as the second.
            guard case .downloading = step.phase else { return progress(step) }
            progress(DownloadProgress(fractionCompleted: min(1, step.fractionCompleted * 2), phase: step.phase))
        }
    }

    func start() async throws {
        guard manager == nil else { return }
        guard let model = SpeechModel.installed else { throw TranscriptionError.modelMissing }
        try await load(model)
    }

    /// Replaces the running model once the new one is ready. A transcription in progress finishes on the old one.
    func load(_ model: SpeechModel) async throws {
        let models = try await AsrModels.load(from: model.directory, version: model.version)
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

    /// What is being said right now, from the end of the recording. nil while there is nothing to show.
    func liveText(from audio: RecentAudio, dictionary: [DictionaryEntry], removeFillers: Bool) async -> String? {
        let samples = audio.samples
        // Under a second is a guess, and the model can hear "Yeah." in the noise of a quiet room. Speech is still
        // understood when it peaks at 0.006.
        guard let manager, samples.count >= 16000, samples.contains(where: { abs($0) > 0.005 }) else { return nil }
        await manager.setCustomVocabulary(dictionary.words.map { CustomVocabularyTerm(text: $0) })
        var state = TdtDecoderState.make()
        guard let result = try? await manager.transcribe(samples, decoderState: &state) else { return nil }
        var text = result.text
        // The cut can fall inside a word that is being said right at the start.
        if audio.isCut, let first = result.tokenTimings?.first, first.startTime < 0.4 { text = text.split(separator: " ").dropFirst().joined(separator: " ") }
        if removeFillers { text = FillerWords.remove(from: [text], keeping: dictionary.phrases)[0] }
        // The model ends every pass like a finished sentence.
        let live = dictionary.apply(to: text).trimmingCharacters(in: CharacterSet(charactersIn: ".-… "))
        return live.isEmpty ? nil : live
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
