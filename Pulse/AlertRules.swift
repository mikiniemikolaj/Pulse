import Foundation

enum AlertKind: String {
    case cpu, memory, disk, battery
}

/// Decyduje, kiedy wysłać alert. Nie zna powiadomień ani zegara, więc łatwo sprawdzić samą logikę.
struct AlertRules {
    struct Reading {
        var cpu: Double?
        var memoryIsCritical = false
        var disk: (available: UInt64, total: UInt64)?
        var battery: (percent: Int, isPluggedIn: Bool)?
    }

    static let cpuLimit = 90.0
    static let cpuDuration: TimeInterval = 30
    static let memoryDuration: TimeInterval = 10
    static let batteryLimit = 20
    /// Ten sam alert o procesorze lub pamięci najwyżej raz na 10 minut.
    static let pause: TimeInterval = 600

    private var highSince: [AlertKind: Date] = [:]
    private var lastSent: [AlertKind: Date] = [:]
    private var diskReported = false
    private var batteryReported = false
    private var lastReading: Date?

    mutating func check(_ reading: Reading, at now: Date) -> [AlertKind] {
        // Po uśpieniu Maca odliczanie zaczyna się od nowa.
        if let lastReading, now.timeIntervalSince(lastReading) > 15 { highSince = [:] }
        lastReading = now

        var alerts: [AlertKind] = []
        if lasts(.cpu, (reading.cpu ?? 0) >= Self.cpuLimit, for: Self.cpuDuration, now) { alerts.append(.cpu) }
        if lasts(.memory, reading.memoryIsCritical, for: Self.memoryDuration, now) { alerts.append(.memory) }

        if let disk = reading.disk, disk.total > 0 {
            let share = Double(disk.available) / Double(disk.total)
            if share < 0.10, !diskReported {
                diskReported = true
                alerts.append(.disk)
            } else if share > 0.12 {
                // Zapas, żeby alert nie wracał przy wahaniach wokół granicy.
                diskReported = false
            }
        }
        if let battery = reading.battery {
            if battery.isPluggedIn || battery.percent > Self.batteryLimit + 5 {
                batteryReported = false
            } else if battery.percent <= Self.batteryLimit, !batteryReported {
                batteryReported = true
                alerts.append(.battery)
            }
        }
        return alerts
    }

    private mutating func lasts(_ kind: AlertKind, _ isHigh: Bool, for duration: TimeInterval, _ now: Date) -> Bool {
        guard isHigh else {
            highSince[kind] = nil
            return false
        }
        let since = highSince[kind] ?? now
        highSince[kind] = since
        guard now.timeIntervalSince(since) >= duration else { return false }
        if let sent = lastSent[kind], now.timeIntervalSince(sent) < Self.pause { return false }
        lastSent[kind] = now
        return true
    }
}
