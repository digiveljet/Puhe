import SwiftUI

struct RecordingOverlayView: View {
    @ObservedObject var appState: AppState

    var body: some View {
        HStack(spacing: 10) {
            switch appState.recordingState {
            case .recording:
                Image(systemName: "mic.fill")
                    .font(.title2)
                    .foregroundStyle(.red)
                    .overlay {
                        Circle()
                            .stroke(.red.opacity(0.5), lineWidth: 2)
                            .scaleEffect(pulseScale)
                            .opacity(pulseOpacity)
                    }
                Text("Recording...")
                    .font(.callout.weight(.medium))

            case .transcribing:
                ProgressView()
                    .controlSize(.small)
                Text("Transcribing...")
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.secondary)

            case .result:
                Image(systemName: "checkmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.green)
                Text("Copied to clipboard")
                    .font(.callout.weight(.medium))

            case .error(let message):
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.title2)
                    .foregroundStyle(.orange)
                Text(message)
                    .font(.callout.weight(.medium))
                    .lineLimit(1)

            case .idle:
                EmptyView()
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
        .shadow(color: .black.opacity(0.2), radius: 8, y: 2)
    }

    // MARK: - Pulse animation state

    @State private var pulseScale: CGFloat = 1.0
    @State private var pulseOpacity: Double = 0.8

    var isRecording: Bool { appState.recordingState == .recording }

    func startPulse() {
        withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) {
            pulseScale = 1.6
            pulseOpacity = 0.0
        }
    }

    func resetPulse() {
        pulseScale = 1.0
        pulseOpacity = 0.8
    }
}
