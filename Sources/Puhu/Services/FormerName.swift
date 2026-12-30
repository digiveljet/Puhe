import AppKit

/// Up to 2026.12.8 the app was called Puhe. Takes over what it saved, so nobody has to start again.
/// Called at launch and not from `AppState`: the tests open that, and would move the real data of whoever runs them.
@MainActor
enum FormerName {
    private static let bundleID = "com.digiveljet.puhe"

    static func takeOver() {
        quit()
        moveSettings()
        let new = AppState.appSupportURL
        moveFiles(from: new.deletingLastPathComponent().appendingPathComponent("Puhe"), to: new)
        // Replaced, as in an update. Open at Login would start it again, and both would answer the dictation key.
        for app in NSWorkspace.shared.urlsForApplications(withBundleIdentifier: bundleID)
        where app.deletingLastPathComponent().lastPathComponent == "Applications" {
            try? FileManager.default.trashItem(at: app, resultingItemURL: nil)
        }
    }

    /// Returns once it is gone: until then it could still write to the files about to be moved.
    private static func quit() {
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
        func wait(_ seconds: Double) {
            let end = Date(timeIntervalSinceNow: seconds)
            while Date() < end, running.contains(where: { kill($0.processIdentifier, 0) == 0 }) { usleep(20_000) }
        }
        running.forEach { $0.terminate() }
        wait(3)
        running.forEach { $0.forceTerminate() }
        wait(1)
    }

    private static func moveSettings() {
        let defaults = UserDefaults.standard
        guard let old = defaults.persistentDomain(forName: bundleID), !old.isEmpty else { return }
        let new = Bundle.main.bundleIdentifier.flatMap(defaults.persistentDomain) ?? [:]
        for (key, value) in settings(from: old, keeping: new) { defaults.set(value, forKey: key) }
        defaults.removePersistentDomain(forName: bundleID)
    }

    /// Not that the welcome screen is done: macOS wants the permissions again for the new name, and it asks for them.
    static func settings(from old: [String: Any], keeping new: [String: Any]) -> [String: Any] {
        old.filter { $0.key != OnboardingView.completedKey }.merging(new) { _, new in new }
    }

    static func moveFiles(from old: URL, to new: URL) {
        let files = FileManager.default
        for name in (try? files.contentsOfDirectory(atPath: old.path)) ?? [] {
            // Fails if it already exists there, which keeps the newer one.
            try? files.moveItem(at: old.appendingPathComponent(name), to: new.appendingPathComponent(name))
        }
        rmdir(old.path) // only succeeds when it is empty
        let engine = new.appendingPathComponent("engine")
        try? files.moveItem(at: engine.appendingPathComponent(".puhe-setup-version"),
                            to: engine.appendingPathComponent(SpeechModel.markerURL.lastPathComponent))
    }
}
