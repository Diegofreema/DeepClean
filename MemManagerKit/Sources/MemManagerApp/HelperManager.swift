import Foundation
import ServiceManagement
import HelperShared

/// Manages the privileged helper's lifecycle from inside the app: registers the
/// SMAppService daemon, tracks its approval state, and routes the user to System
/// Settings when macOS requires manual approval.
@MainActor
final class HelperManager: ObservableObject {
    enum State: Equatable {
        case notRegistered
        case requiresApproval
        case enabled
        case unavailable(String)

        var isEnabled: Bool { self == .enabled }
    }

    @Published private(set) var state: State = .notRegistered

    private let service = SMAppService.daemon(plistName: HelperConstants.daemonPlistName)

    init() { refresh() }

    func refresh() {
        switch service.status {
        case .notRegistered: state = .notRegistered
        case .enabled: state = .enabled
        case .requiresApproval: state = .requiresApproval
        case .notFound: state = .unavailable("Helper missing from app bundle")
        @unknown default: state = .unavailable("Unknown status")
        }
    }

    /// Register the daemon. macOS throws on the requiresApproval path, which is not
    /// a real error — we re-read status and, if approval is pending, open Settings.
    func install() {
        do {
            try service.register()
        } catch {
            // fall through — status below tells us what actually happened
        }
        refresh()
        if state == .requiresApproval {
            openSettings()
        }
    }

    func openSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    /// A short human-readable status line for the UI.
    var summary: String {
        switch state {
        case .notRegistered: return "Not installed"
        case .requiresApproval: return "Waiting for approval in System Settings"
        case .enabled: return "Installed and ready"
        case .unavailable(let why): return why
        }
    }
}
