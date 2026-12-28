import Darwin
import Foundation

struct ProcessUsage: Equatable, Identifiable {
    let id: Int32
    let name: String
    /// 100% to jeden w pełni zajęty rdzeń, tak jak w Monitorze aktywności.
    let cpu: Double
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
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/ps")
        process.arguments = ["-Aceo", "pid=,time=,comm="]
        process.environment = ["LC_ALL": "C"]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return nil }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return nil }

        var result: [Int32: Entry] = [:]
        for line in String(decoding: data, as: UTF8.self).split(separator: "\n") {
            let parts = line.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true)
            guard parts.count == 3, let pid = Int32(parts[0]), let seconds = Self.seconds(parts[1]) else { continue }
            result[pid] = Entry(name: parts[2].trimmingCharacters(in: .whitespaces), seconds: seconds)
        }
        return result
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
