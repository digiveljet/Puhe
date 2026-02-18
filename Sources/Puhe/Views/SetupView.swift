import SwiftUI

struct SetupView: View {
    @EnvironmentObject var appState: AppState
    @State private var isSettingUp = false

    var body: some View {
        VStack(spacing: 24) {
            Spacer()

            Image(systemName: "waveform.circle.fill")
                .font(.system(size: 80))
                .foregroundStyle(.blue)

            Text("Puhe")
                .font(.largeTitle.bold())

            Text("Push-to-talk speech transcription")
                .font(.title3)
                .foregroundStyle(.secondary)

            Spacer()

            if isSettingUp {
                VStack(spacing: 12) {
                    if case .downloadingModel = appState.setupPhase,
                       let progress = appState.downloadProgress {
                        ProgressView(value: progress)
                            .progressViewStyle(.linear)
                            .frame(maxWidth: 300)

                        Text("Downloading model\(appState.downloadProgressText.map { " — \($0)" } ?? "")...")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    } else {
                        ProgressView()
                            .scaleEffect(1.2)

                        Text(appState.setupPhase.description)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 350)
                    }
                }
                .padding()
            } else {
                switch appState.setupPhase {
                case .failed(let error):
                    VStack(spacing: 12) {
                        Text("Setup failed")
                            .font(.headline)
                            .foregroundStyle(.red)

                        ScrollView {
                            Text(error)
                                .font(.system(.caption, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .textSelection(.enabled)
                        }
                        .frame(maxWidth: 400, maxHeight: 200)
                        .padding(8)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 6))

                        Button("Try Again") {
                            startSetup()
                        }
                        .buttonStyle(.borderedProminent)
                    }

                case .complete:
                    // Handled by ContentView routing
                    EmptyView()

                default:
                    VStack(spacing: 12) {
                        Text("First-time setup required")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        Text("This will download the speech recognition model (~700 MB)")
                            .font(.caption)
                            .foregroundStyle(.tertiary)

                        Button("Start Setup") {
                            startSetup()
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                    }
                }
            }

            Spacer()
        }
        .padding(40)
    }

    private func startSetup() {
        isSettingUp = true
        let service = SetupService(appState: appState)
        Task {
            await service.runSetup()
            isSettingUp = false
        }
    }
}
