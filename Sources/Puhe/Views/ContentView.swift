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
        .frame(width: 400, height: 340)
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
            }
            .font(.callout)

            Divider()

            // Auto-paste toggle
            VStack(alignment: .leading, spacing: 8) {
                Toggle(isOn: $appState.autoPasteEnabled) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Auto-paste after transcription")
                        Text("Pastes text directly into the active app")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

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

            // Hint
            Label("Press and hold Fn to record", systemImage: "keyboard")
                .font(.callout)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)

            Spacer()
        }
        .padding(24)
    }
}
