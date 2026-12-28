import Foundation
import AVFoundation
import CoreAudio
import os

@MainActor
class AudioRecorderService {
    private var engine: AVAudioEngine?
    private var audioFile: AVAudioFile?
    private var tempFileURL: URL?
    /// Called on the audio thread with the input level and its brightness, both 0...1.
    var onLevel: (@Sendable (Float, Float) -> Void)?

    /// Filled on the audio thread.
    private let recent = OSAllocatedUnfairLock(initialState: RecentAudio())

    func recentAudio() -> RecentAudio { recent.withLock { $0 } }

    /// `deviceUID` nil, or a device that is gone, records from the system default input.
    func startRecording(deviceUID: String? = nil) throws {
        let engine = AVAudioEngine()
        self.engine = engine

        let inputNode = engine.inputNode
        if let deviceUID, var id = Self.deviceID(forUID: deviceUID),
           let unit = inputNode.audioUnit {
            AudioUnitSetProperty(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0,
                                 &id, UInt32(MemoryLayout<AudioDeviceID>.size))
        }
        let hardwareFormat = inputNode.outputFormat(forBus: 0)

        // Target: 16kHz mono PCM float32 for the transcription model
        guard let targetFormat = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: 16000,
            channels: 1,
            interleaved: false
        ) else {
            throw AudioError.formatError
        }

        // Create temp file
        let tempDir = FileManager.default.temporaryDirectory
        let tempURL = tempDir.appendingPathComponent("puhe_recording_\(UUID().uuidString).wav")
        self.tempFileURL = tempURL

        // Write as standard 16-bit PCM WAV (format tag 1) for broad compatibility.
        // AVAudioFile converts from the float32 processing format automatically.
        let fileSettings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 16000,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
        ]

        let audioFile = try AVAudioFile(
            forWriting: tempURL,
            settings: fileSettings,
            commonFormat: .pcmFormatFloat32,
            interleaved: false
        )
        self.audioFile = audioFile

        // Create converter from hardware format to 16kHz mono
        guard let converter = AVAudioConverter(from: hardwareFormat, to: targetFormat) else {
            throw AudioError.converterError
        }

        let onLevel = self.onLevel
        let recent = self.recent
        recent.withLock { $0 = RecentAudio() }
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: hardwareFormat) { buffer, _ in
            let frameCount = AVAudioFrameCount(
                Double(buffer.frameLength) * targetFormat.sampleRate / hardwareFormat.sampleRate
            )
            guard let convertedBuffer = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: frameCount) else {
                return
            }

            // Hand over each input buffer once; returning it again would duplicate audio.
            var consumed = false
            var error: NSError?
            let status = converter.convert(to: convertedBuffer, error: &error) { _, outStatus in
                if consumed {
                    outStatus.pointee = .noDataNow
                    return nil
                }
                consumed = true
                outStatus.pointee = .haveData
                return buffer
            }

            // .inputRanDry still carries frames (the resampler's latency), so write whatever came out.
            if status != .error, convertedBuffer.frameLength > 0 {
                try? audioFile.write(from: convertedBuffer)
                if let samples = convertedBuffer.floatChannelData?[0] {
                    let new = Array(UnsafeBufferPointer(start: samples, count: Int(convertedBuffer.frameLength)))
                    recent.withLock { $0.append(new) }
                }
                let features = Self.features(of: convertedBuffer)
                onLevel?(features.level, features.brightness)
            }
        }

        engine.prepare()
        try engine.start()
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

    private static func deviceID(forUID uid: String) -> AudioDeviceID? {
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
    nonisolated static func features(of buffer: AVAudioPCMBuffer) -> (level: Float, brightness: Float) {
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

    /// Stops recording and hands the file to the caller, who must delete it.
    func stopRecording() -> URL? {
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
        audioFile = nil
        // Audio is not kept once a recording is over.
        recent.withLock { $0 = RecentAudio() }
        defer { tempFileURL = nil }
        return tempFileURL
    }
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
