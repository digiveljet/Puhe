import XCTest
@testable import Puhu

@MainActor
final class MediaPauserTests: XCTestCase {
    private actor Player {
        var playing: Bool
        var commands: [String] = []
        init(playing: Bool) { self.playing = playing }

        func control(_ resuming: String?) -> String? {
            guard playing == (resuming == nil) else { return nil }
            playing = resuming != nil
            commands.append(playing ? "play" : "pause")
            return "player"
        }
    }

    private func commands(playing: Bool, delay: Duration = .zero, _ use: (MediaPauser) async throws -> Void) async throws -> [String] {
        let player = Player(playing: playing)
        try await use(MediaPauser(delay: delay) { await player.control($0) })
        try await Task.sleep(for: .milliseconds(100))
        return await player.commands
    }

    func testPausesAndStartsAgain() async throws {
        let sent = try await commands(playing: true) {
            $0.start()
            try await Task.sleep(for: .milliseconds(50))
            await $0.stop()?.value
        }
        XCTAssertEqual(sent, ["pause", "play"])
    }

    func testNothingPlayingIsNeverStarted() async throws {
        let sent = try await commands(playing: false) {
            $0.start()
            try await Task.sleep(for: .milliseconds(50))
            $0.stop()
        }
        XCTAssertEqual(sent, [])
    }

    func testStrayTapLeavesTheMusicAlone() async throws {
        let sent = try await commands(playing: true, delay: .seconds(5)) {
            $0.start()
            $0.stop()
        }
        XCTAssertEqual(sent, [])
    }

    func testNextRecordingWaitsForTheMusicToStartAgain() async throws {
        let sent = try await commands(playing: true) {
            $0.start()
            try await Task.sleep(for: .milliseconds(50))
            $0.stop()
            $0.start()
        }
        XCTAssertEqual(sent, ["pause", "play", "pause"])
    }
}
