import Observation
import ServiceManagement

/// Uruchamianie przy logowaniu. Stan zawsze bierzemy z macOS, bo można go zmienić także w Ustawieniach systemowych.
@MainActor @Observable
final class LoginItem {
    private(set) var isEnabled = false
    /// macOS czeka na zgodę w Ustawieniach systemowych.
    private(set) var needsApproval = false
    private(set) var error: String?

    init() { refresh() }

    func refresh() {
        let status = SMAppService.mainApp.status
        isEnabled = status == .enabled
        needsApproval = status == .requiresApproval
    }

    func set(_ enabled: Bool) {
        error = nil
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            self.error = error.localizedDescription
        }
        refresh()
        // Przy oczekiwaniu na zgodę rejestracja też zgłasza błąd, ale właściwą podpowiedzią jest wtedy zgoda.
        if needsApproval { error = nil }
    }
}
