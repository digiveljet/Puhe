import SwiftUI

/// Floats above the Dock: the glowing orb while you talk, with a chip under it that carries
/// the timer, then "Transcribing", then the result or the problem.
struct RecordingOverlayView: View {
    @ObservedObject var appState: AppState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Last non-idle state, kept on screen while the panel fades out.
    @State private var lastShown: RecordingState = .idle

    private var state: RecordingState {
        appState.recordingState == .idle ? lastShown : appState.recordingState
    }

    var body: some View {
        VStack(spacing: -6) {
            orb
            chip
        }
        .padding(.bottom, 26)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .environment(\.colorScheme, .dark)
        .onChange(of: appState.recordingState) { _, newState in
            if newState != .idle { lastShown = newState }
        }
        .task(id: appState.recordingState) {
            // Once the panel has faded out, drop the lingering content so its pulse, timer and spinner stop.
            guard appState.recordingState == .idle else { return }
            try? await Task.sleep(for: .milliseconds(400))
            if !Task.isCancelled { lastShown = .idle }
        }
    }

    // MARK: Orb

    private var orbVisible: Bool {
        switch state {
        case .recording, .transcribing: true
        default: false
        }
    }

    private var orb: some View {
        // Animate only while actually recording or transcribing; `state` lingers during the fade-out.
        ParticleOrb(level: CGFloat(appState.audioLevel), brightness: CGFloat(appState.audioBrightness),
                    thinking: state == .transcribing,
                    active: appState.recordingState == .recording || appState.recordingState == .transcribing,
                    sizeFraction: 0.375)
            // Larger canvas, same resting size (0.375 x 120 = 45 pt), so the orb can open up to ~1.9x.
            .frame(width: 260, height: 240)
            .scaleEffect(orbVisible || reduceMotion ? 1 : 0.7)
            .opacity(orbVisible ? 1 : 0)
            .blur(radius: orbVisible ? 0 : 8)
            .animation(.easeOut(duration: 0.32), value: orbVisible)
    }

    // MARK: Chip

    private var chip: some View {
        chipContent
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(minHeight: 34)
            // Same as a capsule on one line; stays a soft pill when an error wraps to two.
            .background(Theme.panel.opacity(0.94), in: RoundedRectangle(cornerRadius: 17))
            .overlay(RoundedRectangle(cornerRadius: 17).strokeBorder(Color.white.opacity(0.09)))
            .shadow(color: .black.opacity(0.4), radius: 16, y: 8)
            .animation(reduceMotion ? .easeOut(duration: 0.15) : Theme.settle, value: stateKey)
            .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var chipContent: some View {
        switch state {
        case .recording:
            HStack(spacing: 9) {
                RecordingDot(animated: !reduceMotion)
                if let start = appState.recordingStartTime {
                    TimelineView(.periodic(from: start, by: 1)) { context in
                        Text(Duration.seconds(max(0, context.date.timeIntervalSince(start))),
                             format: .time(pattern: .minuteSecond))
                            .font(.system(size: 13, weight: .medium).monospacedDigit())
                            .foregroundStyle(Theme.text)
                            .contentTransition(.numericText())
                    }
                }
                KeyCap("esc").opacity(0.7)
            }
            .transition(.chip)
            .accessibilityLabel("Recording")

        case .transcribing:
            HStack(spacing: 8) {
                Spinner(animated: !reduceMotion)
                Text("Transcribing")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.text)
            }
            .transition(.chip)

        case .result(let result):
            let text = result.replacingOccurrences(of: "\n\n", with: " ")
            HStack(spacing: 8) {
                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Theme.accentText)
                Text(text)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: 300, alignment: .leading)
                    .fixedSize(horizontal: text.count < 44, vertical: false)
                Text(appState.autoPasteEnabled ? "Pasted" : "Copied")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.textSecondary)
            }
            .transition(.chip)

        case .error(let message):
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.warning)
                Text(message)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.text)
                    .lineLimit(2)
                    .frame(maxWidth: 340, alignment: .leading)
                    .fixedSize(horizontal: message.count < 46, vertical: true)
            }
            .transition(.chip)

        case .idle:
            EmptyView()
        }
    }

    private var stateKey: String {
        switch state {
        case .idle: "idle"
        case .recording: "recording"
        case .transcribing: "transcribing"
        case .result: "result"
        case .error: "error"
        }
    }
}

/// Thin light arc; AppKit's spinner ignores SwiftUI's colour scheme inside this panel.
private struct Spinner: View {
    let animated: Bool
    @State private var turning = false

    var body: some View {
        Circle()
            .trim(from: 0, to: 0.7)
            .stroke(Theme.text.opacity(0.8), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
            .frame(width: 12, height: 12)
            .rotationEffect(.degrees(turning ? 360 : 0))
            .onAppear {
                guard animated else { return }
                withAnimation(.linear(duration: 0.9).repeatForever(autoreverses: false)) { turning = true }
            }
    }
}

/// Red recording light with a slow, calm pulse.
private struct RecordingDot: View {
    let animated: Bool
    @State private var dim = false

    var body: some View {
        Circle()
            .fill(Theme.danger)
            .frame(width: 8, height: 8)
            .opacity(dim ? 0.45 : 1)
            .onAppear {
                guard animated else { return }
                withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { dim = true }
            }
    }
}

private extension AnyTransition {
    /// Chip contents swap with a short blur-fade, so the capsule reads as one object changing.
    static var chip: AnyTransition {
        .modifier(active: BlurFade(amount: 1), identity: BlurFade(amount: 0))
    }
}

private struct BlurFade: ViewModifier {
    let amount: CGFloat
    func body(content: Content) -> some View {
        content.opacity(1 - amount).blur(radius: 4 * amount)
    }
}
