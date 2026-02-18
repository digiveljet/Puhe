import SwiftUI

struct PushToTalkButton: View {
    let recordingState: RecordingState
    let onPressStart: () -> Void
    let onPressEnd: () -> Void

    @State private var isPressed = false
    @State private var pulseScale: CGFloat = 1.0

    private var buttonColor: Color {
        switch recordingState {
        case .recording: .red
        case .transcribing: .gray
        default: .blue
        }
    }

    private var isDisabled: Bool {
        switch recordingState {
        case .transcribing: true
        default: false
        }
    }

    var body: some View {
        ZStack {
            // Pulse ring (recording only)
            if case .recording = recordingState {
                Circle()
                    .stroke(Color.red.opacity(0.3), lineWidth: 3)
                    .frame(width: 140, height: 140)
                    .scaleEffect(pulseScale)
                    .opacity(2 - Double(pulseScale))
                    .animation(
                        .easeInOut(duration: 1.0).repeatForever(autoreverses: false),
                        value: pulseScale
                    )
                    .onAppear { pulseScale = 2.0 }
                    .onDisappear { pulseScale = 1.0 }
            }

            // Main button
            Circle()
                .fill(buttonColor.gradient)
                .frame(width: 120, height: 120)
                .overlay {
                    Image(systemName: buttonIcon)
                        .font(.system(size: 40, weight: .medium))
                        .foregroundStyle(.white)
                }
                .scaleEffect(isPressed ? 0.92 : 1.0)
                .shadow(color: buttonColor.opacity(0.4), radius: isPressed ? 4 : 8, y: isPressed ? 2 : 4)
                .animation(.easeInOut(duration: 0.15), value: isPressed)
        }
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    guard !isDisabled, !isPressed else { return }
                    isPressed = true
                    onPressStart()
                }
                .onEnded { _ in
                    guard isPressed else { return }
                    isPressed = false
                    onPressEnd()
                }
        )
        .allowsHitTesting(!isDisabled)
    }

    private var buttonIcon: String {
        switch recordingState {
        case .recording: "mic.fill"
        case .transcribing: "ellipsis"
        default: "mic.fill"
        }
    }
}
