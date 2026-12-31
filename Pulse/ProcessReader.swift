import Darwin
import Foundation

struct ProcessUsage: Equatable, Identifiable {
    let id: Int32
    let name: String
    let cpu: Double
}

struct ProcessMemory: Equatable, Identifiable {
    let id: Int32
    let name: String
    let bytes: UInt64
}

actor ProcessReader {
    private var previous: [Int32: Double] = [:]
    private var previousTime: ContinuousClock.Instant?
    private var system: [Int32: UInt64] = [:]
    private var systemTime: ContinuousClock.Instant?

    func top(_ limit: Int) -> [ProcessUsage]? {
        guard let output = run("/bin/ps", ["-Aco", "pid=,time="]) else { return nil }
        let current = Self.times(output)
        let now = ContinuousClock.now
        defer {
            previous = current
            previousTime = now
        }
        guard let previousTime else { return nil }
        let elapsed = (now - previousTime) / .seconds(1)
        guard elapsed > 0 else { return nil }

        return Self.largest(limit, of: Self.growth(from: previous, to: current)).map { pid, seconds in
            ProcessUsage(id: pid, name: name(of: pid) ?? "PID \(pid)", cpu: seconds / elapsed * 100)
        }
    }

    func topMemory(_ limit: Int) -> [ProcessMemory]? {
        let own = ownMemory()
        if systemTime.map({ ContinuousClock.now - $0 > .seconds(30) }) ?? true,
           let output = run("/usr/bin/top", ["-l", "1", "-o", "mem", "-n", "\(limit * 2)", "-stats", "pid,mem"]) {
            system = Self.memory(output)
            systemTime = .now
        }
        let all = own.merging(system.filter { name(of: $0.key) != nil }) { own, _ in own }
        guard !all.isEmpty else { return nil }
        return Self.largest(limit, of: all).map { pid, bytes in
            ProcessMemory(id: pid, name: name(of: pid) ?? "PID \(pid)", bytes: bytes)
        }
    }

    private func ownMemory() -> [Int32: UInt64] {
        var result: [Int32: UInt64] = [:]
        for pid in Self.pids() {
            var info = rusage_info_v0()
            let status = withUnsafeMutablePointer(to: &info) {
                $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V0, $0) }
            }
            if status == 0 { result[pid] = info.ri_phys_footprint }
        }
        return result
    }

    private func name(of pid: Int32) -> String? {
        Self.path(of: pid)?.split(separator: "/").last.map(String.init)
    }

    static func pids() -> [Int32] {
        var pids = [Int32](repeating: 0, count: Int(proc_listallpids(nil, 0)) + 64)
        let count = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<Int32>.size))
        return pids.prefix(Int(max(count, 0))).filter { $0 > 0 }
    }

    static func path(of pid: Int32) -> String? {
        var path = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        guard proc_pidpath(pid, &path, UInt32(path.count)) > 0 else { return nil }
        return String(cString: path)
    }

    static func growth(from old: [Int32: Double], to new: [Int32: Double]) -> [Int32: Double] {
        var result: [Int32: Double] = [:]
        for (pid, seconds) in new {
            if let before = old[pid], seconds >= before { result[pid] = seconds - before }
        }
        return result
    }

    static func largest<Value: Comparable>(_ limit: Int, of values: [Int32: Value]) -> [(key: Int32, value: Value)] {
        Array(values.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }.prefix(limit))
    }

    static func times(_ output: String) -> [Int32: Double] {
        var result: [Int32: Double] = [:]
        for line in output.split(separator: "\n") {
            let parts = line.split(separator: " ")
            guard parts.count == 2, let pid = Int32(parts[0]), let seconds = seconds(parts[1]) else { continue }
            result[pid] = seconds
        }
        return result
    }

    static func memory(_ output: String) -> [Int32: UInt64] {
        var result: [Int32: UInt64] = [:]
        for line in output.split(separator: "\n").drop(while: { !$0.hasPrefix("PID") }).dropFirst() {
            let parts = line.split(separator: " ")
            guard parts.count == 2, let pid = Int32(parts[0]), let bytes = bytes(parts[1]) else { continue }
            result[pid] = bytes
        }
        return result
    }

    private func run(_ path: String, _ arguments: [String]) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.environment = ["LC_ALL": "C"]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return nil }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return process.terminationStatus == 0 ? String(decoding: data, as: UTF8.self) : nil
    }

    static func bytes(_ text: Substring) -> UInt64? {
        let units: [Character: Double] = ["B": 1, "K": 1_024, "M": 1_048_576, "G": 1_073_741_824, "T": 1_099_511_627_776]
        let text = text.trimmingCharacters(in: CharacterSet(charactersIn: "+-"))
        guard let unit = text.last.flatMap({ units[$0] }), let value = Double(text.dropLast()) else { return nil }
        return UInt64(value * unit)
    }

    static func seconds(_ text: Substring) -> Double? {
        let parts = text.split(separator: "-")
        guard let clock = parts.last else { return nil }
        var total = 0.0
        for part in clock.split(separator: ":") {
            guard let value = Double(part) else { return nil }
            total = total * 60 + value
        }
        if parts.count == 2 {
            guard let days = Double(parts[0]) else { return nil }
            total += days * 86_400
        }
        return total
    }
}
