import Foundation

/// First-run setup: download the speech model, mark setup done, start the engine.
@MainActor
final class SetupService {
    private let appState: AppState
    private var download: Task<Void, Error>?
    private var isCancelled = false

    init(appState: AppState) {
        self.appState = appState
    }

    func runSetup() async {
        appState.setupPhase = .downloadingModel(progress: "Starting...")
        appState.downloadProgress = nil
        appState.downloadProgressText = nil

        let appState = self.appState
        let work = Task {
            try await TranscriptionService.downloadModel { progress in
                Task { @MainActor in appState.applyDownloadProgress(progress) }
            }
        }
        download = work

        do {
            try await work.value
            // The Core ML compile step may not stop for task cancellation, so check again.
            guard !isCancelled else {
                appState.downloadProgress = nil
                appState.setupPhase = .notStarted
                return
            }
            appState.downloadProgress = nil
            try appState.markSetupComplete()
            await appState.startTranscriptionEngine(reload: true)
        } catch {
            appState.downloadProgress = nil
            appState.setupPhase = isCancelled ? .notStarted : .failed(error.localizedDescription)
        }
    }

    /// Stops the download. Setup can be started again later.
    func cancel() {
        isCancelled = true
        download?.cancel()
    }
}

enum SetupError {
    /// One plain sentence for a failed download's error text.
    static func headline(for output: String) -> String {
        let text = output.lowercased()
        if text.contains("no space left") || text.contains("not enough space") || text.contains("disk is full") {
            return "Your disk is full. Free up about 1 GB and try again."
        }
        if text.contains("offline") || text.contains("not connected") || text.contains("network")
            || text.contains("timed out") || text.contains("could not connect") || text.contains("hostname") {
            return "Couldn't download. Check your internet connection and try again."
        }
        return "Setup didn't finish. Try again, or copy the details into a GitHub issue."
    }
}
