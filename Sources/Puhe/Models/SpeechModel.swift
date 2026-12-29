import FluidAudio
import Foundation

/// The speech models Puhe has shipped with. The raw value goes in the setup marker, which says what is installed.
/// To change the model, add a case and make it `current`: existing installs then move to it in the background.
enum SpeechModel: String, CaseIterable {
    case ultra = "fluidaudio-parakeet-ultra-1"
    /// Puhe 2026.12.4 and earlier.
    case v3 = "fluidaudio-parakeet-v3-1"

    static let current = SpeechModel.ultra
    /// The pinned FluidAudio version, which the library doesn't tell at runtime. A test compares it with Package.resolved.
    static let engineVersion = "0.18.7"

    var name: String {
        switch self {
        case .ultra: "Parakeet Ultra"
        case .v3: "Parakeet TDT v3"
        }
    }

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

    /// Downloads land here and move to `directory` when complete, so a failed one never costs a working model.
    private static var stagingDirectory: URL { engineDirectory.appendingPathComponent(".download") }

    func download(progress: @escaping ProgressHandler) async throws {
        let staged = Self.stagingDirectory.appendingPathComponent(directory.lastPathComponent)
        try await AsrModels.download(to: staged, version: version, progressHandler: progress)
        try Task.checkCancellation()
        try? FileManager.default.removeItem(at: directory)
        try FileManager.default.moveItem(at: staged, to: directory)
    }

    /// Space taken by all models, finished or not.
    static var bytesOnDisk: Int64 {
        (allCases.map(\.directory) + [stagingDirectory]).reduce(0) { total, url in
            let files = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey])
            return (files?.allObjects as? [URL] ?? []).reduce(total) {
                $0 + Int64((try? $1.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
            }
        }
    }

    /// The marker goes first, so an interrupted removal counts as removed.
    static func removeAll() {
        for url in [markerURL, stagingDirectory] + allCases.map(\.directory) { try? FileManager.default.removeItem(at: url) }
    }

    func markInstalled() throws {
        try rawValue.write(to: Self.markerURL, atomically: true, encoding: .utf8)
    }
}
