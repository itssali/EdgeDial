import AppKit
import Sparkle

/// Software updates, done by the Sparkle framework.
///
/// Sparkle downloads the list of releases (`appcast.xml` in this repository,
/// the address is `SUFeedURL` in Info.plist). When a release is newer than
/// the running copy it shows the release notes, downloads the zip, checks the
/// zip's signature against `SUPublicEDKey` in Info.plist, replaces the app
/// and relaunches it. That request to GitHub is the app's only network use.
final class Updates: NSObject, SPUStandardUserDriverDelegate {
    static let shared = Updates()

    private var controller: SPUStandardUpdaterController!

    /// True while an update found by a background check is waiting for an
    /// answer. The menu shows "Update Available…" while this is set.
    private(set) var updateWaiting = false

    private override init() {
        super.init()
        // Starting the updater also schedules the daily background check.
        controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: self)
    }

    /// The "Check for updates automatically" switch. Sparkle stores the choice.
    var checksAutomatically: Bool {
        get { controller.updater.automaticallyChecksForUpdates }
        set { controller.updater.automaticallyChecksForUpdates = newValue }
    }

    /// Checks now and shows the result, also when there is nothing new.
    func check() {
        // A menu bar app is never frontmost, so bring Sparkle's window forward.
        NSApp.activate(ignoringOtherApps: true)
        controller.checkForUpdates(nil)
    }

    // MARK: - SPUStandardUserDriverDelegate

    // A menu bar app has no Dock icon, so Sparkle may open the "new version"
    // window behind other apps. These three calls let the menu point at it.

    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        if !state.userInitiated { updateWaiting = true }
    }

    func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) {
        updateWaiting = false
    }

    func standardUserDriverWillFinishUpdateSession() {
        updateWaiting = false
    }
}
