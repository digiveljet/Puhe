import SwiftUI
import AppKit

struct MainView: View {
    @EnvironmentObject var appState: AppState
    @State private var audioRecorder = AudioRecorderService()
    @State private var showCopiedIndicator = false

    var body: some View {
        VStack(spacing: 24) {
            Spacer()

            statusText

            PushToTalkButton(
                recordingState: appState.recordingState,
                onPressStart: startRecording,
                onPressEnd: stopRecordingAndTranscribe
            )

            resultView

            Spacer()
        }
        .padding(40)
        .task {
            await startTranscriptionEngine()
        }
    }

    @ViewBuilder
    private var statusText: some View {
        switch appState.recordingState {
        case .idle:
            if appState.isTranscriptionEngineReady {
                Text("Press and hold to talk")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            } else {
                HStack(spacing: 8) {
                    ProgressView()
                        .scaleEffect(0.8)
                    Text("Starting transcription engine...")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
            }
        case .recording:
            Text("Recording...")
                .font(.title3)
                .foregroundStyle(.red)
        case .transcribing:
            HStack(spacing: 8) {
                ProgressView()
                    .scaleEffect(0.8)
                Text("Transcribing...")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
        case .result:
            if showCopiedIndicator {
                Label("Copied to clipboard", systemImage: "checkmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.green)
            } else {
                Text("Press and hold to talk")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
        case .error(let message):
            Text(message)
                .font(.callout)
                .foregroundStyle(.red)
                .multilineTextAlignment(.center)
        }
    }

    @ViewBuilder
    private var resultView: some View {
        if let result = appState.lastTranscription {
            VStack(spacing: 8) {
                Text(result.text)
                    .font(.body)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 8))

                HStack {
                    if result.audioDuration > 0 {
                        Text(String(format: "%.1fs audio", result.audioDuration))
                    }
                    if result.processingTime > 0 {
                        Text(String(format: "%.1fs processing", result.processingTime))
                    }
                }
                .font(.caption)
                .foregroundStyle(.tertiary)
            }
        }
    }

    private func startTranscriptionEngine() async {
        TranscriptionService.shared.onProcessTerminated = { [weak appState] in
            appState?.isTranscriptionEngineReady = false
        }

        do {
            try await TranscriptionService.shared.start(
                venvURL: appState.venvURL,
                modelCacheURL: appState.modelCacheURL
            )
            appState.isTranscriptionEngineReady = true
        } catch {
            appState.isTranscriptionEngineReady = false
            appState.recordingState = .error("Failed to start engine: \(error.localizedDescription)")
        }
    }

    private func startRecording() {
        guard appState.isTranscriptionEngineReady else { return }
        do {
            try audioRecorder.startRecording()
            appState.recordingState = .recording
        } catch {
            appState.recordingState = .error("Recording failed: \(error.localizedDescription)")
        }
    }

    private func stopRecordingAndTranscribe() {
        guard case .recording = appState.recordingState else { return }

        let audioURL = audioRecorder.stopRecording()
        appState.recordingState = .transcribing

        Task {
            defer { audioRecorder.cleanupTempFile() }

            guard let audioURL else {
                appState.recordingState = .error("No audio recorded")
                return
            }

            do {
                let result = try await TranscriptionService.shared.transcribe(audioPath: audioURL.path)
                appState.lastTranscription = result
                appState.transcriptionHistory.insert(result, at: 0)
                appState.recordingState = .result(result.text)

                // Copy to clipboard
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(result.text, forType: .string)

                // Show copied indicator
                showCopiedIndicator = true
                try? await Task.sleep(for: .seconds(2))
                showCopiedIndicator = false
                appState.recordingState = .idle
            } catch TranscriptionError.notReady {
                appState.isTranscriptionEngineReady = false
                appState.recordingState = .error("Engine stopped — restarting...")
                await startTranscriptionEngine()
                if appState.isTranscriptionEngineReady {
                    appState.recordingState = .idle
                }
            } catch {
                appState.recordingState = .error("Transcription failed: \(error.localizedDescription)")
            }
        }
    }
}
