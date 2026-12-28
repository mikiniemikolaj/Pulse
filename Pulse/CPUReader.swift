import Darwin

struct CPUUsage: Equatable {
    /// Procent czasu zajęty przez aplikacje i przez system, liczony ze wszystkich rdzeni.
    let user: Double
    let system: Double
    var total: Double { user + system }
}

/// Czyta liczniki taktów procesora prosto z jądra macOS.
/// Liczniki tylko rosną, więc użycie to różnica między dwoma odczytami.
/// Dlatego pierwszy odczyt zwraca nil zamiast zmyślonego zera.
final class CPUReader {
    private var previous: [UInt32]?

    func read() -> CPUUsage? {
        guard let current = ticks() else { return nil }
        defer { previous = current }
        guard let previous else { return nil }

        // Liczniki są 32-bitowe i co jakiś czas zaczynają od zera; &- liczy wtedy poprawną różnicę.
        let delta = zip(current, previous).map { Double($0 &- $1) }
        let all = delta.reduce(0, +)
        guard all > 0 else { return nil }
        let user = delta[Int(CPU_STATE_USER)] + delta[Int(CPU_STATE_NICE)]
        let system = delta[Int(CPU_STATE_SYSTEM)]
        return CPUUsage(user: user / all * 100, system: system / all * 100)
    }

    private func ticks() -> [UInt32]? {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.stride / MemoryLayout<integer_t>.stride)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        let t = info.cpu_ticks
        return [t.0, t.1, t.2, t.3]
    }
}
