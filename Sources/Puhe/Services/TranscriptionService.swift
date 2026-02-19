import Foundation
import Darwin

@MainActor
class TranscriptionService {
    static let shared = TranscriptionService()

    private var process: Process?
    private var stdinPipe: Pipe?
    private var stdoutPipe: Pipe?
    private var pendingContinuation: CheckedContinuation<TranscriptionResponse, Error>?
    private var isReady = false
    var onProcessTerminated: (() -> Void)?

    private init() {}

    var isRunning: Bool { process?.isRunning ?? false }

    func start(venvURL: URL, modelCacheURL: URL) async throws {
        guard !isRunning else { return }

        let pythonPath = venvURL.appendingPathComponent("bin/python3").path
        guard FileManager.default.fileExists(atPath: pythonPath) else {
            throw TranscriptionError.pythonNotFound
        }

        // Find transcription_server.py: bundled Resources first, then project directory (dev builds)
        let scriptPath: String = {
            if let bundled = Bundle.main.resourcePath {
                let path = URL(fileURLWithPath: bundled).appendingPathComponent("PythonScripts/transcription_server.py").path
                if FileManager.default.fileExists(atPath: path) { return path }
            }
            // Dev fallback: relative to executable (SPM puts it in .build/debug/)
            let execURL = URL(fileURLWithPath: ProcessInfo.processInfo.arguments[0])
            let projectDir = execURL.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            return projectDir.appendingPathComponent("PythonScripts/transcription_server.py").path
        }()

        guard FileManager.default.fileExists(atPath: scriptPath) else {
            throw TranscriptionError.scriptNotFound
        }

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: pythonPath)
        proc.arguments = [scriptPath]

        var env = ProcessInfo.processInfo.environment
        env.removeValue(forKey: "PYTHONPATH")
        env.removeValue(forKey: "PYTHONHOME")
        env.removeValue(forKey: "VIRTUAL_ENV")
        env["HF_HOME"] = modelCacheURL.path
        proc.environment = env

        let stdin = Pipe()
        let stdout = Pipe()
        let stderr = Pipe()
        proc.standardInput = stdin
        proc.standardOutput = stdout
        proc.standardError = stderr

        self.stdinPipe = stdin
        self.stdoutPipe = stdout
        self.process = proc

        // Buffer for accumulating partial JSON lines
        let buffer = LineBuffer()

        stdout.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else { return }

            buffer.append(data)
            while let line = buffer.nextLine() {
                let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { continue }

                guard let jsonData = trimmed.data(using: .utf8),
                      let response = try? JSONDecoder().decode(TranscriptionResponse.self, from: jsonData) else {
                    continue
                }

                Task { @MainActor [weak self] in
                    if response.status == "ready" {
                        self?.isReady = true
                    }
                    self?.pendingContinuation?.resume(returning: response)
                    self?.pendingContinuation = nil
                }
            }
        }

        stderr.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if let text = String(data: data, encoding: .utf8), !text.isEmpty {
                print("[Puhe Python stderr] \(text)")
            }
        }

        proc.terminationHandler = { [weak self] proc in
            Task { @MainActor [weak self] in
                self?.isReady = false
                self?.pendingContinuation?.resume(throwing: TranscriptionError.processTerminated(proc.terminationStatus))
                self?.pendingContinuation = nil
                self?.onProcessTerminated?()
            }
        }

        try proc.run()

        // Wait for "ready" signal
        let _: TranscriptionResponse = try await withCheckedThrowingContinuation { continuation in
            self.pendingContinuation = continuation
        }
    }

    func transcribe(audioPath: String) async throws -> TranscriptionResult {
        guard isRunning, isReady else {
            throw TranscriptionError.notReady
        }

        let request = TranscriptionRequest.transcribe(audioPath: audioPath)
        let response = try await sendRequest(request)

        guard response.status == "success", let text = response.text else {
            throw TranscriptionError.transcriptionFailed(response.error ?? "Unknown error")
        }

        return TranscriptionResult(
            text: text,
            audioDuration: response.audioDuration ?? 0,
            processingTime: response.processingTime ?? 0
        )
    }

    func shutdown() async {
        guard isRunning else { return }

        if let request = try? JSONEncoder().encode(TranscriptionRequest.shutdown),
           let stdinPipe {
            stdinPipe.fileHandleForWriting.write(request)
            stdinPipe.fileHandleForWriting.write("\n".data(using: .utf8)!)
        }

        // Give it a moment to shut down gracefully
        try? await Task.sleep(for: .milliseconds(500))

        if process?.isRunning == true {
            process?.terminate()
        }

        stdoutPipe?.fileHandleForReading.readabilityHandler = nil
        process = nil
        stdinPipe = nil
        stdoutPipe = nil
        isReady = false
        pendingContinuation = nil
    }

    /// Returns the Python process resident memory in bytes, or nil if not running
    func pythonMemoryBytes() -> UInt64? {
        guard let process, process.isRunning else { return nil }
        var info = proc_taskinfo()
        let size = Int32(MemoryLayout<proc_taskinfo>.size)
        let result = proc_pidinfo(process.processIdentifier, PROC_PIDTASKINFO, 0, &info, size)
        guard result == size else { return nil }
        return info.pti_resident_size
    }

    private func sendRequest(_ request: TranscriptionRequest) async throws -> TranscriptionResponse {
        guard let stdinPipe else { throw TranscriptionError.notReady }

        let data = try JSONEncoder().encode(request)
        stdinPipe.fileHandleForWriting.write(data)
        stdinPipe.fileHandleForWriting.write("\n".data(using: .utf8)!)

        return try await withCheckedThrowingContinuation { continuation in
            self.pendingContinuation = continuation
        }
    }
}

/// Accumulates data and yields complete newline-delimited lines
private class LineBuffer: @unchecked Sendable {
    private var buffer = Data()
    private let lock = NSLock()

    func append(_ data: Data) {
        lock.lock()
        buffer.append(data)
        lock.unlock()
    }

    func nextLine() -> String? {
        lock.lock()
        defer { lock.unlock() }

        guard let newlineIndex = buffer.firstIndex(of: UInt8(ascii: "\n")) else {
            return nil
        }

        let lineData = buffer[buffer.startIndex..<newlineIndex]
        buffer = Data(buffer[(newlineIndex + 1)...])
        return String(data: lineData, encoding: .utf8)
    }
}

enum TranscriptionError: LocalizedError {
    case pythonNotFound
    case scriptNotFound
    case notReady
    case processTerminated(Int32)
    case transcriptionFailed(String)

    var errorDescription: String? {
        switch self {
        case .pythonNotFound: "Python runtime not found in app bundle"
        case .scriptNotFound: "Transcription script not found in app bundle"
        case .notReady: "Transcription engine is not ready"
        case .processTerminated(let code): "Python process terminated with code \(code)"
        case .transcriptionFailed(let error): "Transcription failed: \(error)"
        }
    }
}
