import Foundation

/// Pauses the music or video that is playing while the user dictates, and starts it again afterwards.
@MainActor
final class MediaPauser {
    /// Given nil, pauses and returns what was playing, or nil if nothing was. Given that, starts it again.
    typealias Control = @Sendable (_ resuming: String?) async -> String?

    private let control: Control
    private let delay: Duration
    /// Lasts from the pause until playback has started again.
    private var pause: Task<Void, Never>?

    /// The delay keeps stray taps and chords like Fn + arrow from interrupting the music.
    init(delay: Duration = .milliseconds(200), control: @escaping Control = MediaPauser.system) {
        self.delay = delay
        self.control = control
    }

    func start() {
        let previous = pause
        pause = Task { [control, delay] in
            try? await Task.sleep(for: delay)
            await previous?.value
            guard !Task.isCancelled, let playing = await control(nil) else { return }
            while !Task.isCancelled { try? await Task.sleep(for: .seconds(3600)) }
            _ = await control(playing)
        }
    }

    /// The task is done when playback has started again.
    @discardableResult
    func stop() -> Task<Void, Never>? {
        pause?.cancel()
        return pause
    }

    /// Private API: since macOS 15.4 only Apple's own programs may see what is playing, so `osascript` does it.
    /// If a macOS update breaks this, nothing is paused. Play is sent only if the same title in the same app is still
    /// there: with no player macOS would open Music, and a browser can have an older video in another tab.
    /// The wait at the end is for players that are slow to say they paused; resuming would think they still play.
    private nonisolated static let script = """
    function run([resuming]) {
      $.NSBundle.bundleWithPath('/System/Library/PrivateFrameworks/MediaRemote.framework').load;
      ObjC.bindFunction('MRMediaRemoteSendCommand', ['bool', ['int', 'id']]);
      const media = $.NSClassFromString('MRNowPlayingRequest');
      const app = ObjC.unwrap(media.localNowPlayingPlayerPath.client.bundleIdentifier);
      const title = ObjC.unwrap(media.localNowPlayingItem.nowPlayingInfo.valueForKey('kMRMediaRemoteNowPlayingInfoTitle'));
      const playing = encodeURIComponent(app + ' ' + title);
      if (!app || media.localIsPlaying === !!resuming || resuming && playing !== resuming) return '';
      $.MRMediaRemoteSendCommand(resuming ? 0 : 1, $());
      for (let i = 0; i < 20 && media.localIsPlaying === !resuming; i++) delay(0.05);
      return playing;
    }
    """

    nonisolated static let system: Control = { resuming in
        let process = Process(), output = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-l", "JavaScript", "-e", script] + (resuming.map { [$0] } ?? [])
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        return await withCheckedContinuation { result in
            process.terminationHandler = { _ in
                let playing = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                result.resume(returning: playing.isEmpty ? nil : playing)
            }
            do { try process.run() } catch { return result.resume(returning: nil) }
            // Stuck, it would hold up every later pause.
            DispatchQueue.global().asyncAfter(deadline: .now() + 3) { if process.isRunning { process.terminate() } }
        }
    }
}
