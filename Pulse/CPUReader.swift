import Darwin

struct CPUUsage: Equatable {
    /// Procent czasu zajęty przez aplikacje i przez system, liczony ze wszystkich rdzeni.
    let user: Double
    let system: Double
    /// Zajętość każdego rdzenia, 0–100.
    let cores: [Double]
    var total: Double { user + system }
}

extension CPUUsage {
    /// Liczy użycie z taktów każdego rdzenia w dwóch chwilach; nil, gdy nie ma czego porównać.
    init?(from previous: [[UInt32]], to current: [[UInt32]]) {
        guard current.count == previous.count else { return nil }

        var user = 0.0, system = 0.0, all = 0.0
        var cores: [Double] = []
        for (new, old) in zip(current, previous) {
            // Liczniki są 32-bitowe i co jakiś czas zaczynają od zera; &- liczy wtedy poprawną różnicę.
            let delta = zip(new, old).map { Double($0 &- $1) }
            let coreAll = delta.reduce(0, +)
            let coreIdle = delta[Int(CPU_STATE_IDLE)]
            cores.append(coreAll > 0 ? (coreAll - coreIdle) / coreAll * 100 : 0)
            user += delta[Int(CPU_STATE_USER)] + delta[Int(CPU_STATE_NICE)]
            system += delta[Int(CPU_STATE_SYSTEM)]
            all += coreAll
        }
        guard all > 0 else { return nil }
        self.init(user: user / all * 100, system: system / all * 100, cores: cores)
    }
}

/// Czyta liczniki taktów każdego rdzenia prosto z jądra macOS.
/// Liczniki tylko rosną, więc użycie to różnica między dwoma odczytami.
/// Dlatego pierwszy odczyt zwraca nil zamiast zmyślonego zera.
final class CPUReader {
    private var previous: [[UInt32]] = []

    func read() -> CPUUsage? {
        guard let current = ticks() else { return nil }
        defer { previous = current }
        return CPUUsage(from: previous, to: current)
    }

    private func ticks() -> [[UInt32]]? {
        var coreCount: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        guard host_processor_info(host, PROCESSOR_CPU_LOAD_INFO, &coreCount, &info, &infoCount) == KERN_SUCCESS,
              let info else { return nil }
        defer {
            let size = vm_size_t(infoCount) * vm_size_t(MemoryLayout<integer_t>.stride)
            vm_deallocate(mach_task_self_, vm_address_t(UInt(bitPattern: info)), size)
        }
        let states = Int(CPU_STATE_MAX)
        return (0..<Int(coreCount)).map { core in
            (0..<states).map { UInt32(bitPattern: info[core * states + $0]) }
        }
    }
}
