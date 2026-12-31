import Foundation

struct AppEnergy: Equatable, Identifiable {
    let name: String
    let share: Double

    var id: String { name }
}

struct EnergyLedger: Codable {
    private(set) var day = Date.distantPast
    private(set) var joules: [String: Double] = [:]

    mutating func add(_ used: [String: Double], on day: Date) {
        if day != self.day {
            self.day = day
            joules = [:]
        }
        for (name, value) in used where value > 0 { joules[name, default: 0] += value }
    }

    func top(_ limit: Int) -> [AppEnergy] {
        let total = joules.values.reduce(0, +)
        guard total > 0 else { return [] }
        return joules
            .map { AppEnergy(name: $0.key, share: $0.value / total * 100) }
            .filter { $0.share >= 1 }
            .sorted { $0.share == $1.share ? $0.name < $1.name : $0.share > $1.share }
            .prefix(limit)
            .map { $0 }
    }

    static func growth(from old: [ProcessKey: Double], to new: [ProcessKey: Double], since time: UInt64) -> [ProcessKey: Double] {
        var result: [ProcessKey: Double] = [:]
        for (key, joules) in new {
            if let before = old[key] {
                if joules > before { result[key] = joules - before }
            } else if key.started >= time {
                result[key] = joules
            }
        }
        return result
    }
}
