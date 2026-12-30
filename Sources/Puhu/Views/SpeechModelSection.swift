import SwiftUI

/// Settings: which speech model is on this Mac and how much space it takes, with remove and download.
struct SpeechModelSection: View {
    @EnvironmentObject var appState: AppState
    // Read from disk only when something changed, not on every audio level update.
    @State private var installed: SpeechModel?
    @State private var bytes: Int64 = 0
    @State private var confirmsRemoval = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: "Speech model")
            Panel {
                SettingRow(title: (installed ?? .current).name, detail: detail) {
                    HStack(spacing: 8) { buttons }
                }
                if appState.isDownloadingModel || isFailed {
                    ModelDownloadStatus()
                        .padding(.horizontal, 14)
                        .padding(.bottom, 12)
                }
                PanelDivider()
                SettingRow(title: "Speech engine", detail: "The open-source library that runs the model.") {
                    Text("FluidAudio \(SpeechModel.engineVersion)")
                        .font(.system(size: 12.5).monospacedDigit())
                        .foregroundStyle(Theme.textSecondary)
                        .textSelection(.enabled)
                }
            }
        }
        .onAppear(perform: refresh)
        .onChange(of: appState.setupPhase) { refresh() }
        .onChange(of: appState.isSetupComplete) { refresh() }
        .onChange(of: appState.isUpgradingModel) { refresh() }
        .onChange(of: appState.canRemoveModel) { if !appState.canRemoveModel { confirmsRemoval = false } }
        .alert("Remove the speech model?", isPresented: $confirmsRemoval) {
            Button("Remove", role: .destructive) { Task { await appState.removeModel() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Puhu can't dictate until you download it again (about 630 MB).")
        }
    }

    @ViewBuilder
    private var buttons: some View {
        if appState.isDownloadingModel {
            Button("Cancel") { appState.cancelModelDownload() }
                .buttonStyle(.puhu)
        } else if installed == nil || installed == .current {
            Button(installed == nil ? "Download" : "Download Again") { appState.downloadModel() }
                .buttonStyle(.puhu)
            if bytes > 0 {
                Button("Remove") { confirmsRemoval = true }
                    .buttonStyle(.puhu)
                    .disabled(!appState.canRemoveModel)
            }
        }
    }

    private var detail: String {
        let size = ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
        if appState.isDownloadingModel { return installed == nil ? "About 630 MB." : "About 630 MB. You can keep dictating." }
        if installed != nil { return "\(size) on this Mac." }
        return bytes > 0 ? "Partly downloaded (\(size))." : "Not on this Mac. Puhu needs it to dictate."
    }

    private var isFailed: Bool {
        if case .failed = appState.setupPhase { true } else { false }
    }

    private func refresh() {
        installed = SpeechModel.installed
        bytes = SpeechModel.bytesOnDisk
    }
}

/// Progress of a running model download, or why the last one failed. Shared with the welcome screen.
struct ModelDownloadStatus: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        if appState.isDownloadingModel {
            VStack(alignment: .leading, spacing: 6) {
                if case .downloadingModel = appState.setupPhase, let progress = appState.downloadProgress {
                    ProgressView(value: progress)
                    Text("Downloading \(appState.downloadProgressText ?? "")")
                } else {
                    ProgressView().progressViewStyle(.linear)
                    Text(appState.setupPhase.description).lineLimit(1).truncationMode(.middle)
                }
            }
            .font(.system(size: 11.5).monospacedDigit())
            .foregroundStyle(Theme.textSecondary)
            .transition(.opacity)
        } else if case .failed(let details) = appState.setupPhase {
            VStack(alignment: .leading, spacing: 6) {
                Text(SetupError.headline(for: details))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.warning)
                DisclosureGroup("Details") {
                    ScrollView {
                        Text(details)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(Theme.textSecondary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 96)
                    Button("Copy Details") { appState.copyToClipboard(details) }
                        .buttonStyle(.puhu)
                }
                .font(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
            }
            .transition(.opacity)
        }
    }
}
