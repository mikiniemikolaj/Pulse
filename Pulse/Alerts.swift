import AppKit
import Observation
import UserNotifications

/// Wysyła powiadomienia, gdy AlertRules uzna, że coś wymaga uwagi.
@MainActor @Observable
final class Alerts: NSObject, UNUserNotificationCenterDelegate {
    private static let key = "alertsEnabled"

    var isEnabled = UserDefaults.standard.object(forKey: key) as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(isEnabled, forKey: Self.key)
            rules = AlertRules()
            if isEnabled { requestPermission() }
        }
    }
    /// Powiadomienia Pulse są wyłączone w Ustawieniach systemowych.
    private(set) var isBlocked = false

    @ObservationIgnored private var rules = AlertRules()
    /// Dopóki użytkownik nie odpowie na pytanie macOS, system podaje „odmowa”.
    @ObservationIgnored private var isAsking = false

    func start() {
        UNUserNotificationCenter.current().delegate = self
        if isEnabled { requestPermission() }
    }

    func check(_ monitor: Monitor) {
        guard isEnabled else { return }
        let reading = AlertRules.Reading(
            cpu: monitor.cpu?.total,
            memoryIsCritical: monitor.memory?.pressure == .critical,
            disk: monitor.disk.map { ($0.available, $0.total) },
            battery: monitor.battery.map { ($0.percent, $0.isPluggedIn) }
        )
        for kind in rules.check(reading, at: .now) {
            Task { await send(kind, monitor) }
        }
    }

    func refreshPermission() {
        Task {
            let settings = await UNUserNotificationCenter.current().notificationSettings()
            isBlocked = !isAsking && settings.authorizationStatus == .denied
        }
    }

    func openSettings() {
        let id = Bundle.main.bundleIdentifier ?? ""
        if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(id)") {
            NSWorkspace.shared.open(url)
        }
    }

    private func requestPermission() {
        isAsking = true
        Task {
            _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
            isAsking = false
            refreshPermission()
        }
    }

    private func send(_ kind: AlertKind, _ monitor: Monitor) async {
        let content = UNMutableNotificationContent()
        switch kind {
        case .cpu:
            content.title = "Procesor mocno obciążony"
            content.body = "Użycie od co najmniej 30 sekund przekracza 90%."
            if let process = await busiestProcess() {
                content.body += " Najwięcej zużywa \(process.name): \(Format.number(process.cpu))% jednego rdzenia."
            }
        case .memory:
            content.title = "Kończy się pamięć RAM"
            content.body = "macOS zgłasza krytyczne obciążenie pamięci. Zamknij aplikacje, których nie używasz."
        case .disk:
            content.title = "Mało miejsca na dysku"
            content.body = "Zostało \(Format.disk(monitor.disk?.available)) z \(Format.disk(monitor.disk?.total))."
        case .battery:
            content.title = "Słaba bateria"
            content.body = "Zostało \(monitor.battery?.percent ?? 0)%. Podłącz zasilacz."
        }
        content.sound = .default
        // Stały identyfikator: nowy alert zastępuje poprzedni tego samego rodzaju.
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: kind.rawValue, content: content, trigger: nil))
    }

    private func busiestProcess() async -> ProcessUsage? {
        let reader = ProcessReader()
        _ = await reader.top(1)
        try? await Task.sleep(for: .seconds(1))
        return await reader.top(1)?.first
    }

    /// Pokazuje baner także wtedy, gdy panel Pulse jest otwarty.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }
}
