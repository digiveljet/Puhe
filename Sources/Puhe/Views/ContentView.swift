import SwiftUI

struct ContentView: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        Group {
            if appState.isSetupComplete {
                settingsView
            } else {
                SetupView()
            }
        }
        .frame(width: 400, height: 420)
        .onAppear {
            appState.checkSetupStatus()
        }
    }

    private var settingsView: some View {
        VStack(spacing: 20) {
            // Status
            HStack(spacing: 8) {
                Image(systemName: appState.isTranscriptionEngineReady ? "checkmark.circle.fill" : "hourglass")
                    .foregroundStyle(appState.isTranscriptionEngineReady ? .green : .secondary)
                Text(appState.isTranscriptionEngineReady ? "Engine ready" : "Starting engine...")
                    .foregroundStyle(appState.isTranscriptionEngineReady ? .primary : .secondary)
                Spacer()
                if let mb = appState.pythonMemoryMB {
                    Text("\(mb) MB")
                        .font(.caption)
                        .foregroundStyle(mb > 2048 ? .red : .secondary)
                        .help("Transcription engine memory usage")
                }
            }
            .font(.callout)

            Divider()

            // Paste behavior
            VStack(alignment: .leading, spacing: 8) {
                Text("After transcription")
                    .font(.headline)

                Picker("", selection: $appState.autoPasteEnabled) {
                    Text("Copy to clipboard").tag(false)
                    Text("Auto-paste").tag(true)
                }
                .pickerStyle(.radioGroup)
                .labelsHidden()
                .frame(maxWidth: .infinity, alignment: .leading)

                if appState.autoPasteEnabled && !appState.hasAccessibilityPermission {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        Text("Accessibility permission required")
                            .font(.caption)
                        Spacer()
                        Button("Grant Access") {
                            appState.requestAccessibilityPermission()
                        }
                        .font(.caption)
                        .controlSize(.small)
                    }
                    .padding(8)
                    .background(.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 6))
                }
            }

            Divider()

            // Shortcut mode
            VStack(alignment: .leading, spacing: 8) {
                Text("Shortcut mode")
                    .font(.headline)

                Picker("", selection: $appState.toggleMode) {
                    Text("Hold Fn to record").tag(false)
                    Text("Press Fn to toggle").tag(true)
                }
                .pickerStyle(.radioGroup)
                .labelsHidden()
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Divider()

            // Hint
            Label(
                appState.toggleMode ? "Press Fn to start/stop recording" : "Press and hold Fn to record",
                systemImage: "keyboard"
            )
                .font(.callout)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)

            Spacer()
        }
        .padding(24)
    }
}
