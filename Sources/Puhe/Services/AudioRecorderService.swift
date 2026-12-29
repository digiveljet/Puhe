import Foundation
import AVFoundation
import CoreAudio
import os

/// Records the microphone to a WAV file. Connecting, starting and stopping take 10 to 170 ms, so all of it runs in
/// order on `queue`, never on the main thread, and a connection is kept ready so that the first syllable isn't lost.
final class AudioRecorderService: @unchecked Sendable {
    /// Called on the audio thread with the input level and its brightness, both 0...1.
    var onLevel: (@Sendable (Float, Float) -> Void)?

    private let queue = DispatchQueue(label: "com.digiveljet.puhe.recorder", qos: .userInteractive)
    /// Only touched on `queue`.
    private var ready: Microphone?
    private var running: Microphone?

    /// Filled on the audio thread.
    private let recent = OSAllocatedUnfairLock(initialState: RecentAudio())

    func recentAudio() -> RecentAudio { recent.withLock { $0 } }

    /// Connects the microphone without listening to it: macOS shows it as in use only while it runs.
    func prepare(deviceUID: String?) {
        queue.async { self.connect(deviceUID: deviceUID) }
    }

    /// `deviceUID` nil, or a device that is gone, records from the system default input.
    func start(deviceUID: String?) -> AsyncStream<Error?> {
        inOrder {
            do { try self.startNow(deviceUID: deviceUID) } catch { return error }
            return nil
        }
    }

    /// Stops recording and hands the file to the caller, who must delete it. Gets the next recording ready.
    func stop(nextDeviceUID: String?) -> AsyncStream<URL?> {
        defer { prepare(deviceUID: nextDeviceUID) }
        return inOrder { self.stopNow() }
    }

    /// The work is in line before this returns, so a stop can never overtake its start and leave the microphone on.
    private func inOrder<T>(_ work: @escaping () -> T) -> AsyncStream<T> {
        AsyncStream { result in
            queue.async {
                result.yield(work())
                result.finish()
            }
        }
    }

    private func connect(deviceUID: String?) {
        // Touching the input without permission would bring up the system's question.
        guard running == nil, AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else { return }
        let source = Source(deviceUID: deviceUID)
        if ready?.source != source { ready = source.canStayConnected ? try? Microphone(source: source, onAudio: receive) : nil }
    }

    private func startNow(deviceUID: String?) throws {
        if running != nil { discard(stopNow()) }
        let source = Source(deviceUID: deviceUID)
        let prepared = ready
        ready = nil
        // The microphone, or its sample rate, can have changed since it was connected. Then a new connection is made.
        guard let prepared, prepared.source == source, (try? begin(with: prepared)) != nil else {
            return try begin(with: Microphone(source: source, onAudio: receive))
        }
        // One from before the Mac slept can start without an error and stay silent. Sound normally comes within 0.1 s.
        queue.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self, running === prepared, !prepared.hasDelivered else { return }
            discard(stopNow())
            try? begin(with: Microphone(source: source, onAudio: receive))
        }
    }

    private func begin(with microphone: Microphone) throws {
        let recording = try Recording(from: microphone.format)
        recent.withLock { $0 = RecentAudio() }
        do {
            try microphone.start(recording)
        } catch {
            discard(recording.url)
            throw error
        }
        running = microphone
    }

    private func discard(_ url: URL?) {
        if let url { try? FileManager.default.removeItem(at: url) }
    }

    private func stopNow() -> URL? {
        let url = running?.stop()
        running = nil
        // Audio is not kept once a recording is over.
        recent.withLock { $0 = RecentAudio() }
        return url
    }

    /// On the audio thread.
    private func receive(_ buffer: AVAudioPCMBuffer, for recording: Recording) {
        guard let converted = recording.convert(buffer) else { return }
        try? recording.file.write(from: converted)
        if let samples = converted.floatChannelData?[0] {
            let new = Array(UnsafeBufferPointer(start: samples, count: Int(converted.frameLength)))
            recent.withLock { $0.append(new) }
        }
        let features = Self.features(of: converted)
        onLevel?(features.level, features.brightness)
    }

    struct InputDevice: Identifiable, Hashable {
        let id: String
        let name: String
    }

    static func inputDevices() -> [InputDevice] {
        AVCaptureDevice.DiscoverySession(deviceTypes: [.microphone, .external], mediaType: .audio, position: .unspecified)
            .devices
            .map { InputDevice(id: $0.uniqueID, name: $0.localizedName) }
    }

    fileprivate static func deviceID(forUID uid: String) -> AudioDeviceID? {
        var cfUID = uid as CFString
        var deviceID = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyTranslateUIDToDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = withUnsafeMutablePointer(to: &cfUID) { uidPointer in
            AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address,
                                       UInt32(MemoryLayout<CFString>.size), uidPointer, &size, &deviceID)
        }
        return status == noErr && deviceID != kAudioObjectUnknown ? deviceID : nil
    }

    /// `level`: RMS mapped from -50...0 dBFS to 0...1, which matches speech at a normal distance.
    /// `brightness`: energy of the sample-to-sample difference (a cheap high-pass) relative to the signal:
    /// near 0 for vowels, high for "s", "t" and "f". No FFT needed for an orb.
    static func features(of buffer: AVAudioPCMBuffer) -> (level: Float, brightness: Float) {
        guard let samples = buffer.floatChannelData?[0], buffer.frameLength > 1 else { return (0, 0) }
        let count = Int(buffer.frameLength)
        var energy: Float = 0
        var diffEnergy: Float = 0
        var previous = samples[0]
        for i in 0..<count {
            let x = samples[i]
            energy += x * x
            diffEnergy += (x - previous) * (x - previous)
            previous = x
        }
        let rms = (energy / Float(count)).squareRoot()
        let db = 20 * log10(max(rms, 1e-7))
        let level = min(max((db + 50) / 50, 0), 1)
        // White noise gives a ratio of 2; a 4 kHz tone at 16 kHz also about 2; a 200 Hz vowel about 0.006.
        let ratio = energy > 1e-9 ? min(1, (diffEnergy / energy / 2).squareRoot()) : 0
        // A mic's noise floor between words is as "bright" as white noise, so only count it once there is speech.
        let gate = min(max((level - 0.15) / 0.2, 0), 1)
        return (level, ratio * gate * gate * (3 - 2 * gate))
    }
}

/// The input in use and its sample rate. If either changes, a connection made earlier no longer fits.
private struct Source: Equatable {
    let device: AudioDeviceID
    let isDefault: Bool
    let sampleRate: Double
    /// Only inputs that are always there. A headset would switch to call quality, and an iPhone would wake up.
    let canStayConnected: Bool

    init(deviceUID: String?) {
        let chosen = deviceUID.flatMap(AudioRecorderService.deviceID(forUID:))
        isDefault = chosen == nil
        var id = AudioDeviceID(0), size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultInputDevice,
                                                 mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &id)
        device = chosen ?? id
        var rate = 0.0
        size = UInt32(MemoryLayout<Double>.size)
        address.mSelector = kAudioDevicePropertyNominalSampleRate
        AudioObjectGetPropertyData(device, &address, 0, nil, &size, &rate)
        sampleRate = rate
        var transport = UInt32(0)
        size = UInt32(MemoryLayout<UInt32>.size)
        address.mSelector = kAudioDevicePropertyTransportType
        AudioObjectGetPropertyData(device, &address, 0, nil, &size, &transport)
        canStayConnected = [kAudioDeviceTransportTypeBuiltIn, kAudioDeviceTransportTypeUSB].contains(transport)
    }
}

/// An input that is connected and ready to start.
private final class Microphone {
    let source: Source
    let format: AVAudioFormat
    private let engine = AVAudioEngine()
    private let recording = OSAllocatedUnfairLock<Recording?>(uncheckedState: nil)
    private let delivered = OSAllocatedUnfairLock(initialState: false)

    /// Any sound at all since `start`, silence included.
    var hasDelivered: Bool { delivered.withLock { $0 } }

    init(source: Source, onAudio: @escaping (AVAudioPCMBuffer, Recording) -> Void) throws {
        self.source = source
        let input = engine.inputNode
        if !source.isDefault, let unit = input.audioUnit {
            var id = source.device
            AudioUnitSetProperty(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0,
                                 &id, UInt32(MemoryLayout<AudioDeviceID>.size))
        }
        format = input.outputFormat(forBus: 0)
        // Installing a tap on an input without channels is an exception Swift can't catch.
        guard format.channelCount > 0, format.sampleRate > 0 else { throw AudioError.formatError }
        let recording = self.recording, delivered = self.delivered
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            delivered.withLock { $0 = true }
            if let current = recording.withLockUnchecked({ $0 }) { onAudio(buffer, current) }
        }
        engine.prepare()
    }

    func start(_ new: Recording) throws {
        recording.withLockUnchecked { $0 = new }
        try engine.start()
    }

    func stop() -> URL? {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        return recording.withLockUnchecked { current in
            defer { current = nil } // closes the file
            return current?.url
        }
    }
}

/// One WAV file being written: 16 kHz mono 16-bit, what the speech model wants.
private final class Recording {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("puhe_recording_\(UUID().uuidString).wav")
    let file: AVAudioFile
    private let converter: AVAudioConverter

    init(from input: AVAudioFormat) throws {
        // Written as standard 16-bit PCM (format tag 1) for broad compatibility; the file converts from float itself.
        file = try AVAudioFile(forWriting: url, settings: [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 16000,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
        ], commonFormat: .pcmFormatFloat32, interleaved: false)
        guard let converter = AVAudioConverter(from: input, to: file.processingFormat) else { throw AudioError.converterError }
        self.converter = converter
    }

    func convert(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        let frames = AVAudioFrameCount(Double(buffer.frameLength) * file.processingFormat.sampleRate / buffer.format.sampleRate)
        guard let converted = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: frames) else { return nil }
        // Hand over each input buffer once; returning it again would duplicate audio.
        var consumed = false
        var error: NSError?
        let status = converter.convert(to: converted, error: &error) { _, outStatus in
            if consumed {
                outStatus.pointee = .noDataNow
                return nil
            }
            consumed = true
            outStatus.pointee = .haveData
            return buffer
        }
        // .inputRanDry still carries frames (the resampler's latency), so use whatever came out.
        return status != .error && converted.frameLength > 0 ? converted : nil
    }
}

/// The voice level, about 47 times a second. Kept out of `AppState`, or every view that watches the app's state would
/// redraw that often, the hidden Settings window included, and dictation would lag behind.
@MainActor
final class AudioMeter: ObservableObject {
    @Published var reading: (level: Float, brightness: Float) = (0, 0)
}

/// The end of a recording at 16 kHz, for live text. 12 s always fits one pass of the model, so live text costs the
/// same however long the recording is.
struct RecentAudio {
    static let limit = 12 * 16000
    private var buffer: [Float] = []

    var samples: [Float] { Array(buffer.suffix(Self.limit)) }
    /// True once the recording is longer than `samples`.
    var isCut: Bool { buffer.count > Self.limit }

    mutating func append(_ new: [Float]) {
        buffer += new
        // Trimmed rarely, and never down to the limit, so `isCut` stays true.
        if buffer.count > Self.limit * 2 { buffer.removeFirst(Self.limit / 2) }
    }
}

enum AudioError: LocalizedError {
    case formatError
    case converterError
    case permissionDenied

    var errorDescription: String? {
        switch self {
        case .formatError: "Could not create target audio format"
        case .converterError: "Could not create audio converter"
        case .permissionDenied: "Microphone access denied"
        }
    }
}
