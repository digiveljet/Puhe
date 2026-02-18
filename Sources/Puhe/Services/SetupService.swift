import Foundation

@MainActor
class SetupService {
    private let appState: AppState

    init(appState: AppState) {
        self.appState = appState
    }

    func runSetup() async {
        do {
            // Step 1: Create directories
            try FileManager.default.createDirectory(at: appState.modelCacheURL, withIntermediateDirectories: true)

            // Step 2: Create venv
            appState.setupPhase = .creatingVenv
            try await createVenv()

            // Step 3: Install dependencies
            appState.setupPhase = .installingDeps(progress: "Starting...")
            try await installDependencies()

            // Step 4: Download model
            appState.setupPhase = .downloadingModel(progress: "Starting...")
            try await downloadModel()

            // Write version marker so we detect dependency changes
            try AppState.setupVersion.write(
                to: appState.venvURL.appendingPathComponent(".puhe-setup-version"),
                atomically: true, encoding: .utf8
            )

            appState.setupPhase = .complete
            appState.isSetupComplete = true
        } catch {
            appState.setupPhase = .failed(error.localizedDescription)
        }
    }

    private var pythonPath: String {
        let fm = FileManager.default

        // 1. Bundled Python (production builds)
        let bundlePath = Bundle.main.resourcePath ?? ""
        let bundled = "\(bundlePath)/python/bin/python3"
        if fm.isExecutableFile(atPath: bundled) { return bundled }

        // 2. Homebrew Python 3.12 (keep for safety — some wheels may still need it)
        let homebrew312 = "/opt/homebrew/bin/python3.12"
        if fm.isExecutableFile(atPath: homebrew312) { return homebrew312 }

        // 3. Homebrew Python (generic, may be 3.13+ which lacks some wheels)
        let homebrew = "/opt/homebrew/bin/python3"
        if fm.isExecutableFile(atPath: homebrew) { return homebrew }

        // 4. System Python
        let system = "/usr/bin/python3"
        if fm.isExecutableFile(atPath: system) { return system }

        // 5. Miniconda
        let home = fm.homeDirectoryForCurrentUser.path
        let conda = "\(home)/miniconda3/bin/python3"
        if fm.isExecutableFile(atPath: conda) { return conda }

        return "/usr/bin/python3"
    }

    private var venvPythonPath: String {
        appState.venvURL.appendingPathComponent("bin/python3").path
    }

    private var venvPipPath: String {
        appState.venvURL.appendingPathComponent("bin/pip3").path
    }

    private func cleanEnvironment() -> [String: String] {
        var env = ProcessInfo.processInfo.environment
        env.removeValue(forKey: "PYTHONPATH")
        env.removeValue(forKey: "PYTHONHOME")
        env.removeValue(forKey: "VIRTUAL_ENV")
        env["HF_HOME"] = appState.modelCacheURL.path
        return env
    }

    private func createVenv() async throws {
        // Delete stale venv if it exists (previous failed attempt)
        let venvPath = appState.venvURL.path
        if FileManager.default.fileExists(atPath: venvPath) {
            try? FileManager.default.removeItem(atPath: venvPath)
        }

        let resolvedPython = pythonPath
        print("[Puhe] Using Python at: \(resolvedPython)")
        print("[Puhe] Exists: \(FileManager.default.fileExists(atPath: resolvedPython))")

        try await runProcess(
            executablePath: resolvedPython,
            arguments: ["-m", "venv", appState.venvURL.path]
        )
    }

    private func installDependencies() async throws {
        try await runProcess(
            executablePath: venvPipPath,
            arguments: ["install", "onnx-asr[cpu,hub]", "soundfile"]
        ) { [weak self] line in
            Task { @MainActor [weak self] in
                let display = line.count > 80 ? String(line.prefix(80)) + "..." : line
                self?.appState.setupPhase = .installingDeps(progress: display)
            }
        }
    }

    private func downloadModel() async throws {
        // Monkey-patch tqdm so huggingface_hub prints clean progress lines
        let script = """
        import sys, os, io

        # Patch tqdm before anything imports it
        import tqdm, tqdm.auto
        _OrigTqdm = tqdm.tqdm

        class _PipeTqdm(_OrigTqdm):
            def __init__(self, *a, **kw):
                kw['file'] = io.StringIO()  # suppress default output
                super().__init__(*a, **kw)
            def update(self, n=1):
                super().update(n)
                if self.total and self.total > 1_000_000:
                    pct = min(100.0, self.n / self.total * 100)
                    mb_done = self.n / 1_000_000
                    mb_total = self.total / 1_000_000
                    print(f"PROGRESS:{pct:.1f}:{mb_done:.0f}/{mb_total:.0f} MB", flush=True)

        tqdm.tqdm = _PipeTqdm
        tqdm.auto.tqdm = _PipeTqdm

        import onnx_asr
        print("Downloading model...", flush=True)
        model = onnx_asr.load_model("nemo-parakeet-tdt-0.6b-v3", quantization="int8")
        print("PROGRESS:100.0:done", flush=True)
        print("Model downloaded successfully", flush=True)
        """

        appState.downloadProgress = nil
        appState.downloadProgressText = nil

        try await runProcess(
            executablePath: venvPythonPath,
            arguments: ["-c", script]
        ) { [weak self] line in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if line.hasPrefix("PROGRESS:") {
                    let parts = line.dropFirst("PROGRESS:".count).split(separator: ":", maxSplits: 1)
                    if let pctStr = parts.first, let pct = Double(pctStr) {
                        self.appState.downloadProgress = pct / 100.0
                        if parts.count > 1 {
                            self.appState.downloadProgressText = String(parts[1])
                        }
                    }
                } else {
                    let display = line.count > 80 ? String(line.prefix(80)) + "..." : line
                    self.appState.setupPhase = .downloadingModel(progress: display)
                }
            }
        }

        appState.downloadProgress = nil
        appState.downloadProgressText = nil
    }

    /// Runs a process without blocking the main thread.
    /// Uses terminationHandler + CheckedContinuation instead of waitUntilExit().
    private func runProcess(
        executablePath: String,
        arguments: [String],
        onOutput: (@Sendable (String) -> Void)? = nil
    ) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: executablePath)
            process.arguments = arguments
            process.environment = cleanEnvironment()

            let outputCollector = OutputCollector()

            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = pipe

            pipe.fileHandleForReading.readabilityHandler = { handle in
                let data = handle.availableData
                guard !data.isEmpty, let text = String(data: data, encoding: .utf8) else { return }
                outputCollector.append(text)
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    onOutput?(trimmed)
                }
            }

            process.terminationHandler = { process in
                pipe.fileHandleForReading.readabilityHandler = nil
                if process.terminationStatus == 0 {
                    continuation.resume()
                } else {
                    let lastOutput = outputCollector.lastLines(10)
                    continuation.resume(throwing: SetupError.processFailed(
                        "[\(executablePath) exit \(process.terminationStatus)]\n\(lastOutput)"
                    ))
                }
            }

            do {
                try process.run()
            } catch {
                pipe.fileHandleForReading.readabilityHandler = nil
                continuation.resume(throwing: error)
            }
        }
    }
}

/// Thread-safe collector that keeps the last N lines of process output for error reporting
private final class OutputCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var lines: [String] = []

    func append(_ text: String) {
        lock.lock()
        lines.append(contentsOf: text.components(separatedBy: .newlines).filter { !$0.isEmpty })
        lock.unlock()
    }

    func lastLines(_ count: Int) -> String {
        lock.lock()
        defer { lock.unlock() }
        return lines.suffix(count).joined(separator: "\n")
    }
}

enum SetupError: LocalizedError {
    case processFailed(String)

    var errorDescription: String? {
        switch self {
        case .processFailed(let output): output
        }
    }
}
