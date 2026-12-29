import FluidAudio
import Foundation

/// The speech models Puhe has shipped with. The raw value goes in the setup marker, which says what is installed.
/// To change the model, add a case and make it `current`: existing installs then move to it in the background.
enum SpeechModel: String, CaseIterable {
    case ultra = "fluidaudio-parakeet-ultra-1"
    /// Puhe 2026.12.4 and earlier.
    case v3 = "fluidaudio-parakeet-v3-1"

    static let current = SpeechModel.ultra

    var version: AsrModelVersion {
        switch self {
        case .ultra: .ultra
        case .v3: .v3
        }
    }

    private static var engineDirectory: URL { AppState.appSupportURL.appendingPathComponent("engine") }
    static var markerURL: URL { engineDirectory.appendingPathComponent(".puhe-setup-version") }

    /// Application Support/Puhe/engine/<name>. Not `models/`, which older versions filled with the Python engine's files.
    var directory: URL {
        Self.engineDirectory.appendingPathComponent(AsrModels.defaultCacheDirectory(for: version).lastPathComponent)
    }

    /// nil until setup has finished once. A half-finished download doesn't count, because the marker is written last.
    static var installed: SpeechModel? {
        let marker = (try? String(contentsOf: markerURL, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let model = marker.flatMap(SpeechModel.init), AsrModels.modelsExist(at: model.directory, version: model.version)
        else { return nil }
        return model
    }

    func markInstalled() throws {
        try rawValue.write(to: Self.markerURL, atomically: true, encoding: .utf8)
    }
}
