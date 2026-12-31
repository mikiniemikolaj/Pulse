import Foundation

struct MemoryLeak: Equatable, Identifiable {
    let key: ProcessKey
    let app: TrackedApp
    let grown: UInt64
    let bytes: UInt64
    let minutes: Int

    var id: ProcessKey { key }
}

struct LeakDetector {
    static let slot: TimeInterval = 600
    static let slots = 13
    static let minimumGrowth: UInt64 = 300 * 1_048_576
    static let minimumRatio = 1.3

    private struct Track {
        var floors: [UInt64] = []
        var slot: Int
        var floor: UInt64
        var leakStart: (floor: UInt64, slot: Int)?
    }

    private var tracks: [ProcessKey: Track] = [:]

    mutating func add(_ bytes: [ProcessKey: UInt64], at uptime: TimeInterval) -> [ProcessKey: (grown: UInt64, minutes: Int)] {
        let slot = Int(uptime / Self.slot)
        tracks = tracks.filter { bytes[$0.key] != nil }
        var leaks: [ProcessKey: (grown: UInt64, minutes: Int)] = [:]

        for (key, value) in bytes {
            var track = tracks[key] ?? Track(slot: slot, floor: value)
            if slot != track.slot {
                track.floors = (track.floors + [track.floor]).suffix(Self.slots)
                track.slot = slot
                track.floor = value
                if track.leakStart == nil, Self.isLeak(track.floors) {
                    track.leakStart = (track.floors[0], slot - track.floors.count)
                }
            } else {
                track.floor = min(track.floor, value)
            }
            if let start = track.leakStart {
                if value > start.floor, value - start.floor >= Self.minimumGrowth / 2 {
                    leaks[key] = (value - start.floor, Int(Double(slot - start.slot) * Self.slot / 60))
                } else {
                    track.leakStart = nil
                    track.floors = []
                }
            }
            tracks[key] = track
        }
        return leaks
    }

    static func isLeak(_ floors: [UInt64]) -> Bool {
        guard floors.count >= slots, let first = floors.first, let last = floors.last, last > first else { return false }
        let growth = last - first
        guard growth >= minimumGrowth, Double(last) >= Double(first) * minimumRatio else { return false }

        let steps = zip(floors, floors.dropFirst())
        let rising = steps.filter { $1 > $0 }.count
        let largestDrop = steps.map { $0 > $1 ? $0 - $1 : 0 }.max() ?? 0
        let largestStep = steps.map { $1 > $0 ? $1 - $0 : 0 }.max() ?? 0
        let middle = floors[floors.count / 2]
        return rising * 4 >= (floors.count - 1) * 3
            && largestDrop * 10 <= growth
            && largestStep * 2 <= growth
            && last > middle && (last - middle) * 4 >= growth
    }
}
