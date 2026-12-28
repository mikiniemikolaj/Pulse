import Darwin
import Foundation

struct MemoryUsage: Equatable {
    /// Poziom obciążenia pamięci według macOS, ten sam, od którego zależy kolor wykresu w Monitorze aktywności.
    enum Pressure: Int32 {
        case normal = 1, warning = 2, critical = 4
    }

    let total: UInt64
    /// Pamięć zajęta przez aplikacje.
    let app: UInt64
    /// Pamięć rezydentna: system trzyma ją w RAM na stałe.
    let wired: UInt64
    /// Miejsce zajęte przez pamięć skompresowaną.
    let compressed: UInt64
    let pressure: Pressure?

    var used: UInt64 { app + wired + compressed }
    var percent: Double { Double(used) / Double(total) * 100 }
}

/// Czyta statystyki pamięci z jądra macOS i dzieli je tak jak Monitor aktywności.
enum MemoryReader {
    static func read() -> MemoryUsage? {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }

        let page = UInt64(getpagesize())
        // Część pamięci aplikacji system może odzyskać w każdej chwili, więc nie liczymy jej jako użytej.
        let anonymous = UInt64(stats.internal_page_count)
        let reclaimable = min(UInt64(stats.purgeable_count), anonymous)
        return MemoryUsage(
            total: ProcessInfo.processInfo.physicalMemory,
            app: (anonymous - reclaimable) * page,
            wired: UInt64(stats.wire_count) * page,
            compressed: UInt64(stats.compressor_page_count) * page,
            pressure: pressure()
        )
    }

    private static func pressure() -> MemoryUsage.Pressure? {
        var level: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 else { return nil }
        return .init(rawValue: level)
    }
}
