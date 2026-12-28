import Darwin
import Foundation

struct ProcessUsage: Equatable, Identifiable {
    let id: Int32
    let name: String
    /// 100% to jeden w pełni zajęty rdzeń, tak jak w Monitorze aktywności.
    let cpu: Double
}

struct ProcessMemory: Equatable, Identifiable {
    let id: Int32
    let name: String
    /// Ta sama wartość co w kolumnie „Pamięć” Monitora aktywności.
    let bytes: UInt64
}

/// Kolumna %CPU z `ps` to średnia z ostatniej minuty, więc pokazywałaby nieaktualne wartości.
/// Zamiast niej liczymy, ile czasu procesora przybyło procesowi między dwoma odczytami.
/// To actor, żeby uruchamianie `ps` nie blokowało okna.
actor ProcessReader {
    private struct Entry {
        let name: String
        let seconds: Double
    }

    private var previous: [Int32: Entry] = [:]
    private var previousTime: ContinuousClock.Instant?

    /// Pierwszy odczyt zwraca nil, bo nie ma jeszcze z czym porównać.
    func top(_ limit: Int) -> [ProcessUsage]? {
        guard let current = entries() else { return nil }
        let now = ContinuousClock.now
        defer {
            previous = current
            previousTime = now
        }
        guard let previousTime else { return nil }
        let elapsed = (now - previousTime) / .seconds(1)
        guard elapsed > 0 else { return nil }

        let usage = current.compactMap { pid, new -> ProcessUsage? in
            guard let old = previous[pid], old.name == new.name, new.seconds >= old.seconds else { return nil }
            return ProcessUsage(id: pid, name: new.name, cpu: (new.seconds - old.seconds) / elapsed * 100)
        }
        return Array(usage.sorted { $0.cpu > $1.cpu }.prefix(limit))
    }

    /// `ps` widzi też procesy systemowe, których zwykła aplikacja nie może sama odczytać.
    private func entries() -> [Int32: Entry]? {
        guard let output = run("/bin/ps", ["-Aceo", "pid=,time=,comm="]) else { return nil }
        var result: [Int32: Entry] = [:]
        for line in output.split(separator: "\n") {
            let parts = line.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true)
            guard parts.count == 3, let pid = Int32(parts[0]), let seconds = Self.seconds(parts[1]) else { continue }
            result[pid] = Entry(name: parts[2].trimmingCharacters(in: .whitespaces), seconds: seconds)
        }
        return result
    }

    /// `ps` podaje inną miarę pamięci niż Monitor aktywności, więc wartości bierzemy z `top`.
    /// `top` ucina nazwy do 16 znaków, dlatego pełne dobieramy z `ps`.
    func topMemory(_ limit: Int) -> [ProcessMemory]? {
        guard let output = run("/usr/bin/top", ["-l", "1", "-o", "mem", "-n", "\(limit)", "-stats", "pid,mem,command"])
        else { return nil }
        let rows = output.split(separator: "\n").drop { !$0.hasPrefix("PID") }.dropFirst()
        let usage = rows.compactMap { line -> ProcessMemory? in
            let parts = line.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true)
            guard parts.count == 3, let pid = Int32(parts[0]), let bytes = Self.bytes(parts[1]) else { return nil }
            return ProcessMemory(id: pid, name: parts[2].trimmingCharacters(in: .whitespaces), bytes: bytes)
        }
        guard !usage.isEmpty else { return nil }

        var names: [Int32: String] = [:]
        let pids = usage.map { String($0.id) }.joined(separator: ",")
        for line in (run("/bin/ps", ["-co", "pid=,comm=", "-p", pids]) ?? "").split(separator: "\n") {
            let parts = line.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
            guard parts.count == 2, let pid = Int32(parts[0]) else { continue }
            names[pid] = parts[1].trimmingCharacters(in: .whitespaces)
        }
        return usage.map { ProcessMemory(id: $0.id, name: names[$0.id] ?? $0.name, bytes: $0.bytes) }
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

    /// Zamienia zapis `top`, na przykład „533M”, na bajty.
    private static func bytes(_ text: Substring) -> UInt64? {
        let units: [Character: Double] = ["B": 1, "K": 1_024, "M": 1_048_576, "G": 1_073_741_824, "T": 1_099_511_627_776]
        // Przy zmianie wartości `top` potrafi dopisać na końcu plus albo minus.
        let text = text.trimmingCharacters(in: CharacterSet(charactersIn: "+-"))
        guard let unit = text.last.flatMap({ units[$0] }), let value = Double(text.dropLast()) else { return nil }
        return UInt64(value * unit)
    }

    /// Zamienia zapis „[dni-][godziny:]minuty:sekundy.setne” na sekundy.
    private static func seconds(_ text: Substring) -> Double? {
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
