import AppKit

/// Modifier keys that can be held on their own to dictate.
enum Hotkey: String, CaseIterable, Identifiable {
    case fn
    case rightOption
    case rightCommand
    case rightControl

    var id: String { rawValue }

    var title: String {
        switch self {
        case .fn: "Fn (Globe)"
        case .rightOption: "Right Option ⌥"
        case .rightCommand: "Right Command ⌘"
        case .rightControl: "Right Control ⌃"
        }
    }

    var shortName: String {
        switch self {
        case .fn: "Fn"
        case .rightOption: "Right ⌥"
        case .rightCommand: "Right ⌘"
        case .rightControl: "Right ⌃"
        }
    }

    /// Reads the key's state from `NSEvent.modifierFlags.rawValue`.
    /// Right-hand keys use the device-dependent bits (NX_DEVICER*KEYMASK) so the left-hand key doesn't count.
    func isDown(_ rawFlags: UInt) -> Bool {
        switch self {
        case .fn: rawFlags & NSEvent.ModifierFlags.function.rawValue != 0
        case .rightOption: rawFlags & 0x40 != 0
        case .rightCommand: rawFlags & 0x10 != 0
        case .rightControl: rawFlags & 0x2000 != 0
        }
    }

    /// Asks to paste this recording instead of copying it, or the other way round. Shift alone doesn't count: in toggle
    /// mode people type capitals in other apps while they record. 0x2 is NX_DEVICELSHIFTKEYMASK, the left Shift only.
    func isDownWithLeftShift(_ rawFlags: UInt) -> Bool { isDown(rawFlags) && rawFlags & 0x2 != 0 }
}

/// Turns hotkey presses and other key presses into recording actions. Pure logic, no side effects.
struct HotkeyTracker {
    enum Action: Equatable { case start, stop, cancel, none }

    private(set) var isHeld = false
    private var startedThisPress = false

    mutating func hotkey(down: Bool, toggleMode: Bool, isRecording: Bool) -> Action {
        guard down != isHeld else { return .none }
        isHeld = down
        if down {
            if toggleMode && isRecording {
                startedThisPress = false
                return .stop
            }
            startedThisPress = true
            return .start
        }
        startedThisPress = false
        return !toggleMode && isRecording ? .stop : .none
    }

    /// Shift counts for the recording this press started or stopped. A press while the last one is still transcribed was
    /// meant for a new recording, so its Shift must not change where the last one goes.
    func shiftCounts(isRecording: Bool) -> Bool { isRecording || !startedThisPress }

    /// Esc cancels a recording or transcription; a chord only cancels the recording its own press started.
    mutating func otherKey(isEscape: Bool, isRecording: Bool, isTranscribing: Bool) -> Action {
        if isEscape && (isRecording || isTranscribing) {
            startedThisPress = false
            return .cancel
        }
        // The hotkey was used as a modifier (Fn+arrow, ⌘C), so this press wasn't meant for dictation.
        if isHeld && startedThisPress && isRecording {
            startedThisPress = false
            return .cancel
        }
        return .none
    }
}
