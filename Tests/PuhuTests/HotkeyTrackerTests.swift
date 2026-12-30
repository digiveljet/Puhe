import AVFoundation
import XCTest
@testable import Puhu

final class HotkeyTrackerTests: XCTestCase {
    func testHoldModeStartsOnPressAndStopsOnRelease() {
        var t = HotkeyTracker()
        XCTAssertEqual(t.hotkey(down: true, toggleMode: false, isRecording: false), .start)
        XCTAssertEqual(t.hotkey(down: true, toggleMode: false, isRecording: true), .none, "repeat flag events are ignored")
        XCTAssertEqual(t.hotkey(down: false, toggleMode: false, isRecording: true), .stop)
    }

    func testToggleModeStartsThenStopsOnNextPress() {
        var t = HotkeyTracker()
        XCTAssertEqual(t.hotkey(down: true, toggleMode: true, isRecording: false), .start)
        XCTAssertEqual(t.hotkey(down: false, toggleMode: true, isRecording: true), .none)
        XCTAssertEqual(t.hotkey(down: true, toggleMode: true, isRecording: true), .stop)
        XCTAssertEqual(t.hotkey(down: false, toggleMode: true, isRecording: false), .none)
    }

    func testPasteNeedsTheHotkeyAndLeftShiftTogether() {
        let fn = NSEvent.ModifierFlags.function.rawValue, shift = NSEvent.ModifierFlags.shift.rawValue
        XCTAssertTrue(Hotkey.fn.isDownWithLeftShift(fn | shift | 0x2))
        XCTAssertFalse(Hotkey.fn.isDownWithLeftShift(fn), "no Shift")
        XCTAssertFalse(Hotkey.fn.isDownWithLeftShift(shift | 0x2), "typing a capital in another app")
        XCTAssertFalse(Hotkey.fn.isDownWithLeftShift(fn | shift | 0x4), "right Shift")
    }

    func testShiftCountsOnlyForTheRecordingItsPressBelongsTo() {
        for toggleMode in [false, true] {
            var t = HotkeyTracker()
            _ = t.hotkey(down: true, toggleMode: toggleMode, isRecording: false)
            XCTAssertTrue(t.shiftCounts(isRecording: true), "the press that started it")
            _ = t.hotkey(down: false, toggleMode: toggleMode, isRecording: true)
            if toggleMode {
                _ = t.hotkey(down: true, toggleMode: true, isRecording: true)
                XCTAssertTrue(t.shiftCounts(isRecording: false), "the press that stopped it, now transcribing")
                _ = t.hotkey(down: false, toggleMode: true, isRecording: false)
            }
            _ = t.hotkey(down: true, toggleMode: toggleMode, isRecording: false)
            XCTAssertFalse(t.shiftCounts(isRecording: false), "a new press while the last one is transcribed")
        }
    }

    func testShiftDoesNotStopARecording() {
        var t = HotkeyTracker()
        XCTAssertEqual(t.hotkey(down: true, toggleMode: false, isRecording: false), .start)
        XCTAssertEqual(t.hotkey(down: true, toggleMode: false, isRecording: true), .none, "Shift sends the same flags event")
        XCTAssertEqual(t.hotkey(down: false, toggleMode: false, isRecording: true), .stop)
    }

    func testChordCancelsTheRecordingItStarted() {
        var t = HotkeyTracker()
        _ = t.hotkey(down: true, toggleMode: false, isRecording: false)
        XCTAssertEqual(t.otherKey(isEscape: false, isRecording: true, isTranscribing: false), .cancel)
        XCTAssertEqual(t.otherKey(isEscape: false, isRecording: true, isTranscribing: false), .none, "only cancels once")
        XCTAssertEqual(t.hotkey(down: false, toggleMode: false, isRecording: false), .none)
    }

    func testTypingWhileHotkeyIsUpDoesNothing() {
        var t = HotkeyTracker()
        XCTAssertEqual(t.otherKey(isEscape: false, isRecording: false, isTranscribing: false), .none)
        _ = t.hotkey(down: true, toggleMode: true, isRecording: false)
        _ = t.hotkey(down: false, toggleMode: true, isRecording: true)
        XCTAssertEqual(t.otherKey(isEscape: false, isRecording: true, isTranscribing: false), .none, "toggle-mode recording survives other keys")
    }

    func testChordDuringTranscriptionKeepsTheTranscription() {
        var t = HotkeyTracker()
        _ = t.hotkey(down: true, toggleMode: false, isRecording: false) // ignored by the app: still transcribing
        XCTAssertEqual(t.otherKey(isEscape: false, isRecording: false, isTranscribing: true), .none)
    }

    func testEscapeCancelsOnlyWhileActive() {
        var t = HotkeyTracker()
        XCTAssertEqual(t.otherKey(isEscape: true, isRecording: false, isTranscribing: false), .none)
        XCTAssertEqual(t.otherKey(isEscape: true, isRecording: false, isTranscribing: true), .cancel)
    }

    func testRightHandKeysIgnoreLeftHandKeys() {
        let leftOption = NSEvent.ModifierFlags.option.rawValue | 0x20
        let rightOption = NSEvent.ModifierFlags.option.rawValue | 0x40
        XCTAssertFalse(Hotkey.rightOption.isDown(leftOption))
        XCTAssertTrue(Hotkey.rightOption.isDown(rightOption))
        XCTAssertTrue(Hotkey.fn.isDown(NSEvent.ModifierFlags.function.rawValue))
        XCTAssertFalse(Hotkey.fn.isDown(rightOption))
    }

    func testSetupErrorsGetAPlainHeadline() {
        XCTAssertTrue(SetupError.headline(for: "The Internet connection appears to be offline.").contains("internet"))
        XCTAssertTrue(SetupError.headline(for: "The request timed out.").contains("internet"))
        XCTAssertTrue(SetupError.headline(for: "No space left on device").contains("disk"))
        XCTAssertTrue(SetupError.headline(for: "something odd").contains("Try again"))
    }

    /// The ids are on people's disks, so changing one would send them through setup again.
    func testInstalledModelsAreRecognised() {
        XCTAssertEqual(SpeechModel(rawValue: "fluidaudio-parakeet-v3-1"), .v3)
        XCTAssertEqual(SpeechModel(rawValue: "fluidaudio-parakeet-ultra-1"), .current)
        XCTAssertEqual(SpeechModel.v3.directory.lastPathComponent, "parakeet-tdt-0.6b-v3")
        XCTAssertEqual(SpeechModel.ultra.directory.lastPathComponent, "parakeet-ultra")
    }

    func testShownEngineVersionIsTheOneWeBuildWith() throws {
        let resolved = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../Package.resolved")
        struct Resolved: Decodable { struct Pin: Decodable { struct State: Decodable { let version: String? }; let identity: String; let state: State }; let pins: [Pin] }
        let pins = try JSONDecoder().decode(Resolved.self, from: Data(contentsOf: resolved)).pins
        XCTAssertEqual(SpeechModel.engineVersion, pins.first { $0.identity == "fluidaudio" }?.state.version)
    }

    /// It changes 47 times a second. When it was part of the app's state, the hidden Settings window redrew that often
    /// and dictation lagged by 300 ms.
    @MainActor
    func testVoiceLevelDoesNotRedrawTheApp() {
        var redraws = 0, readings = 0
        let app = AppState.shared.objectWillChange.sink { redraws += 1 }
        let orb = AppState.shared.meter.objectWillChange.sink { readings += 1 }
        for i in 1...47 { AppState.shared.meter.reading = (Float(i) / 47, 0) }
        XCTAssertEqual(redraws, 0)
        XCTAssertEqual(readings, 47)
        app.cancel()
        orb.cancel()
    }

    func testRecentAudioKeepsTheLastTwelveSeconds() {
        var audio = RecentAudio()
        let recording = (0..<60 * 16000).map(Float.init)
        for start in stride(from: 0, to: recording.count, by: 1000) {
            audio.append(Array(recording[start..<start + 1000]))
            let end = start + 1000
            XCTAssertEqual(audio.samples.first, recording[max(0, end - RecentAudio.limit)])
            XCTAssertEqual(audio.samples.last, recording[end - 1])
            XCTAssertEqual(audio.isCut, end > RecentAudio.limit)
        }
    }

    func testLiveTextKeepsOlderWordsDuringAPause() {
        let shown = "we should ship it, and the thing is ready"
        XCTAssertTrue(AppState.isEnd("The thing is ready", of: shown))
        XCTAssertTrue(AppState.isEnd(shown, of: shown))
        XCTAssertFalse(AppState.isEnd("the thing is ready to", of: shown))
        XCTAssertFalse(AppState.isEnd("The thing is red", of: shown))
        XCTAssertFalse(AppState.isEnd("Hello", of: ""))
    }

    func testBrightnessSeparatesVowelsFromHiss() throws {
        func features(frequency: Double) throws -> (level: Float, brightness: Float) {
            let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 16000, channels: 1))
            let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 1600))
            buffer.frameLength = 1600
            for i in 0..<1600 { buffer.floatChannelData![0][i] = Float(0.3 * sin(2 * .pi * frequency * Double(i) / 16000)) }
            return AudioRecorderService.features(of: buffer)
        }
        let vowel = try features(frequency: 200)
        let hiss = try features(frequency: 5000)
        XCTAssertLessThan(vowel.brightness, 0.15)
        XCTAssertGreaterThan(hiss.brightness, 0.7)
        XCTAssertGreaterThan(vowel.level, 0.5, "a -13 dBFS tone is clearly audible")
    }

    func testQuietNoiseBetweenWordsIsNotBright() throws {
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 16000, channels: 1))
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 1600))
        buffer.frameLength = 1600
        var seed: UInt32 = 1
        for i in 0..<1600 {
            seed = seed &* 1_664_525 &+ 1_013_904_223
            buffer.floatChannelData![0][i] = (Float(seed % 2000) / 1000 - 1) * 0.001 // white noise at about -65 dBFS
        }
        XCTAssertEqual(AudioRecorderService.features(of: buffer).brightness, 0, accuracy: 0.01)
    }
}
