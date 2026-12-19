import Observation
import ServiceManagement

@MainActor
@Observable
final class LoginItem {
    private(set) var status = SMAppService.mainApp.status
    private(set) var errorMessage: String?
    @ObservationIgnored var onChange: (() -> Void)?

    var isRequested: Bool {
        status == .enabled || status == .requiresApproval
    }

    func setEnabled(_ enabled: Bool) {
        let service = SMAppService.mainApp
        do {
            if enabled {
                try service.register()
            } else {
                try service.unregister()
            }
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
        refresh()
    }

    func refresh() {
        let next = SMAppService.mainApp.status
        guard next != status else { return }
        status = next
        onChange?()
    }

    func openSystemSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}
