import AppKit
import Combine
import Sparkle

/// Sparkle updates from the appcast attached to the latest GitHub release (SUFeedURL in Info.plist).
@MainActor
final class UpdaterService: NSObject, ObservableObject, SPUStandardUserDriverDelegate {
    static let shared = UpdaterService()

    @Published var automaticallyChecks = false {
        didSet {
            if updater.automaticallyChecksForUpdates != automaticallyChecks {
                updater.automaticallyChecksForUpdates = automaticallyChecks
            }
        }
    }
    /// Set when a scheduled check found an update but held back its window so it wouldn't steal focus.
    @Published private(set) var pendingVersion: String?

    private var controller: SPUStandardUpdaterController!
    private var updater: SPUUpdater { controller.updater }
    private var observation: NSKeyValueObservation?

    private override init() {
        super.init()
        controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: self)
        automaticallyChecks = updater.automaticallyChecksForUpdates
        // Sparkle's one-time "check automatically?" prompt changes the setting behind our back.
        observation = updater.observe(\.automaticallyChecksForUpdates) { [weak self] updater, _ in
            let value = updater.automaticallyChecksForUpdates
            Task { @MainActor in self?.automaticallyChecks = value }
        }
    }

    func checkForUpdates() {
        NSApp.activate(ignoringOtherApps: true)
        controller.checkForUpdates(nil)
    }

    // MARK: SPUStandardUserDriverDelegate

    nonisolated var supportsGentleScheduledUpdateReminders: Bool { true }

    nonisolated func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool) -> Bool {
        immediateFocus
    }

    nonisolated func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        let version = update.displayVersionString
        MainActor.assumeIsolated {
            if handleShowingUpdate {
                NSApp.activate(ignoringOtherApps: true)
            } else {
                pendingVersion = version
            }
        }
    }

    nonisolated func standardUserDriverWillFinishUpdateSession() {
        MainActor.assumeIsolated { pendingVersion = nil }
    }
}
