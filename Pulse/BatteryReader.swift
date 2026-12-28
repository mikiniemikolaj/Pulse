import Foundation
import IOKit
import IOKit.ps

struct BatteryStatus: Equatable {
    let percent: Int
    let isCharging: Bool
    let isPluggedIn: Bool
    /// Minuty do rozładowania albo do pełna; nil, gdy macOS jeszcze to liczy.
    let minutesLeft: Int?
    let cycles: Int?
}

enum BatteryReader {
    /// Zwraca nil na Macu bez baterii.
    static func read() -> BatteryStatus? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
        else { return nil }

        for source in sources {
            guard let data = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  data[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let current = data[kIOPSCurrentCapacityKey] as? Int,
                  let maximum = data[kIOPSMaxCapacityKey] as? Int, maximum > 0
            else { continue }

            let charging = data[kIOPSIsChargingKey] as? Bool ?? false
            let pluggedIn = data[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
            var minutes: Int?
            if charging {
                minutes = data[kIOPSTimeToFullChargeKey] as? Int
            } else if !pluggedIn {
                minutes = data[kIOPSTimeToEmptyKey] as? Int
            }
            return BatteryStatus(
                percent: Int((Double(current) / Double(maximum) * 100).rounded()),
                isCharging: charging,
                isPluggedIn: pluggedIn,
                minutesLeft: minutes.flatMap { $0 > 0 ? $0 : nil },
                cycles: cycleCount()
            )
        }
        return nil
    }

    private static func cycleCount() -> Int? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        return IORegistryEntryCreateCFProperty(service, "CycleCount" as CFString, nil, 0)?.takeRetainedValue() as? Int
    }

    /// Maksymalna pojemność podana przez macOS, a nie wyliczona przez nas z mAh.
    /// Uruchamia system_profiler, więc trwa chwilę i działa poza głównym wątkiem.
    static func maximumCapacity() async -> String? {
        await Task.detached(priority: .utility) {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
            process.arguments = ["SPPowerDataType", "-json"]
            let output = Pipe()
            process.standardOutput = output
            process.standardError = FileHandle.nullDevice
            guard (try? process.run()) != nil else { return nil }
            let data = output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()

            guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let items = json["SPPowerDataType"] as? [[String: Any]] else { return nil }
            for item in items {
                if let health = item["sppower_battery_health_info"] as? [String: Any],
                   let capacity = health["sppower_battery_health_maximum_capacity"] as? String {
                    return capacity
                }
            }
            return nil
        }.value
    }
}
