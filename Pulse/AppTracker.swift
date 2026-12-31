import Darwin
import Foundation

struct ProcessKey: Hashable {
    let pid: Int32
    let started: UInt64
}

struct ProcessSample {
    let key: ProcessKey
    let joules: Double
    let bytes: UInt64
}

struct TrackedApp: Equatable {
    let pid: Int32
    let name: String
}

actor AppTracker {
    private typealias ResponsiblePid = @convention(c) (pid_t) -> pid_t
    private static let ledgerKey = "energyLedger"
    private static let responsiblePid = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid")
        .map { unsafeBitCast($0, to: ResponsiblePid.self) }

    private var ledger = UserDefaults.standard.data(forKey: ledgerKey)
        .flatMap { try? JSONDecoder().decode(EnergyLedger.self, from: $0) } ?? EnergyLedger()
    private var apps: [ProcessKey: TrackedApp] = [:]
    private var previous: [ProcessKey: Double] = [:]
    private var previousTime: UInt64?
    private var wasOnBattery = false
    private var detector = LeakDetector()

    func update(onBattery: Bool) -> (energy: [AppEnergy], leaks: [MemoryLeak]) {
        let samples = Self.scan()
        let now = mach_absolute_time()
        for sample in samples where apps[sample.key] == nil { apps[sample.key] = Self.app(of: sample.key.pid) }

        let current = Dictionary(samples.map { ($0.key, $0.joules) }, uniquingKeysWith: { first, _ in first })
        var used: [String: Double] = [:]
        if onBattery, wasOnBattery, let previousTime {
            for (key, joules) in EnergyLedger.growth(from: previous, to: current, since: previousTime) {
                if let app = apps[key] { used[app.name, default: 0] += joules }
            }
        }
        ledger.add(used, on: Calendar.current.startOfDay(for: .now))
        if !used.isEmpty, let data = try? JSONEncoder().encode(ledger) { UserDefaults.standard.set(data, forKey: Self.ledgerKey) }

        let bytes = Dictionary(samples.map { ($0.key, $0.bytes) }, uniquingKeysWith: { first, _ in first })
        let leaks = detector.add(bytes, at: ProcessInfo.processInfo.systemUptime).compactMap { key, leak -> MemoryLeak? in
            guard let app = apps[key], let now = bytes[key] else { return nil }
            return MemoryLeak(key: key, app: app, grown: leak.grown, bytes: now, minutes: leak.minutes)
        }

        previous = current
        previousTime = now
        wasOnBattery = onBattery
        apps = apps.filter { current[$0.key] != nil }
        return (ledger.top(5), leaks.sorted { $0.grown > $1.grown })
    }

    private static func scan() -> [ProcessSample] {
        ProcessReader.pids().compactMap { pid in
            var info = rusage_info_v6()
            let status = withUnsafeMutablePointer(to: &info) {
                $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V6, $0) }
            }
            guard status == 0 else { return nil }
            #if arch(arm64)
            let joules = Double(info.ri_energy_nj) / 1_000_000_000
            #else
            let joules = Double(info.ri_user_time + info.ri_system_time) / 1_000_000_000
            #endif
            return ProcessSample(key: ProcessKey(pid: pid, started: info.ri_proc_start_abstime), joules: joules, bytes: info.ri_phys_footprint)
        }
    }

    private static func app(of pid: Int32) -> TrackedApp? {
        let owner = responsiblePid.map { $0(pid) } ?? pid
        for candidate in [owner, pid] where candidate > 0 {
            if let path = ProcessReader.path(of: candidate) { return TrackedApp(pid: candidate, name: appName(path: path)) }
        }
        return nil
    }

    static func appName(path: String) -> String {
        let parts = path.split(separator: "/")
        if let bundle = parts.first(where: { $0.hasSuffix(".app") }) { return String(bundle.dropLast(4)) }
        return parts.last.map(String.init) ?? path
    }
}
