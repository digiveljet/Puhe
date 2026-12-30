import XCTest
@testable import Puhu

@MainActor
final class FormerNameTests: XCTestCase {
    private let files = FileManager.default
    private var root: URL!
    private var old: URL { root.appendingPathComponent("old") }
    private var new: URL { root.appendingPathComponent("new") }

    override func setUp() async throws {
        root = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try files.createDirectory(at: old.appendingPathComponent("engine/parakeet-ultra"), withIntermediateDirectories: true)
        try files.createDirectory(at: new, withIntermediateDirectories: true)
        try "old".write(to: old.appendingPathComponent("history.json"), atomically: true, encoding: .utf8)
        try "model".write(to: old.appendingPathComponent("engine/.puhe-setup-version"), atomically: true, encoding: .utf8)
    }

    override func tearDown() async throws { try files.removeItem(at: root) }

    private func text(_ path: String) -> String? { try? String(contentsOf: new.appendingPathComponent(path), encoding: .utf8) }

    func testModelAndHistoryMoveAndNothingIsLeft() {
        FormerName.moveFiles(from: old, to: new)
        FormerName.moveFiles(from: old, to: new) // every launch after the first
        XCTAssertEqual(text("history.json"), "old")
        XCTAssertEqual(text("engine/.puhu-setup-version"), "model")
        XCTAssertTrue(files.fileExists(atPath: new.appendingPathComponent("engine/parakeet-ultra").path))
        XCTAssertFalse(files.fileExists(atPath: old.path))
    }

    func testNewerFilesAreKeptAndTheOldOnesNotDeleted() throws {
        try "new".write(to: new.appendingPathComponent("history.json"), atomically: true, encoding: .utf8)
        FormerName.moveFiles(from: old, to: new)
        XCTAssertEqual(text("history.json"), "new")
        XCTAssertTrue(files.fileExists(atPath: old.appendingPathComponent("history.json").path))
    }

    func testSettingsMoveButTheWelcomeScreenShowsAgain() {
        let settings = FormerName.settings(from: ["hotkey": "rightControl", "pauseMedia": true, OnboardingView.completedKey: true],
                                           keeping: ["pauseMedia": false])
        XCTAssertEqual(settings["hotkey"] as? String, "rightControl")
        XCTAssertEqual(settings["pauseMedia"] as? Bool, false, "already chosen in the new app")
        XCTAssertNil(settings[OnboardingView.completedKey])
    }
}
