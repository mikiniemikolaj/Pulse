import AppKit
import Observation
import UserNotifications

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
    private(set) var isBlocked = false

    @ObservationIgnored private var rules = AlertRules()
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

    func report(_ leak: MemoryLeak) {
        guard isEnabled else { return }
        let content = UNMutableNotificationContent()
        let grown = Format.processMemory(leak.grown), time = Format.duration(leak.minutes)
        content.title = tr("\(leak.app.name): możliwy wyciek pamięci", "\(leak.app.name): possible memory leak")
        content.body = tr(
            "Zajmuje coraz więcej pamięci: +\(grown) w \(time). Otwórz Pulse, żeby zobaczyć szczegóły.",
            "It keeps using more memory: +\(grown) in \(time). Open Pulse to see the details."
        )
        content.sound = .default
        let request = UNNotificationRequest(identifier: "leak-\(leak.key.pid)", content: content, trigger: nil)
        Task { try? await UNUserNotificationCenter.current().add(request) }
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
            content.title = tr("Procesor mocno obciążony", "High processor load")
            content.body = tr("Użycie od co najmniej 30 sekund przekracza 90%.", "Usage has been above 90% for at least 30 seconds.")
            if let process = await busiestProcess() {
                content.body += tr(
                    " Najwięcej zużywa \(process.name): \(Format.number(process.cpu))% jednego rdzenia.",
                    " The busiest process is \(process.name): \(Format.number(process.cpu))% of one core."
                )
            }
        case .memory:
            content.title = tr("Kończy się pamięć RAM", "Running out of memory")
            content.body = tr("macOS zgłasza krytyczne obciążenie pamięci. Zamknij aplikacje, których nie używasz.", "macOS reports critical memory pressure. Close apps you are not using.")
        case .disk:
            content.title = tr("Mało miejsca na dysku", "Low disk space")
            let available = Format.disk(monitor.disk?.available), total = Format.disk(monitor.disk?.total)
            content.body = tr("Zostało \(available) z \(total).", "\(available) of \(total) left.")
        case .battery:
            content.title = tr("Słaba bateria", "Low battery")
            let percent = monitor.battery?.percent ?? 0
            content.body = tr("Zostało \(percent)%. Podłącz zasilacz.", "\(percent)% left. Connect the power adapter.")
        }
        content.sound = .default
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: kind.rawValue, content: content, trigger: nil))
    }

    private func busiestProcess() async -> ProcessUsage? {
        let reader = ProcessReader()
        _ = await reader.top(1)
        try? await Task.sleep(for: .seconds(1))
        return await reader.top(1)?.first
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }
}
