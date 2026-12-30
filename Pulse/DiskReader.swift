import Foundation

struct DiskUsage: Equatable {
    let total: UInt64
    let available: UInt64
    let free: UInt64

    var used: UInt64 { total - min(available, total) }
}

enum DiskReader {
    static func current() async -> DiskUsage? { read() }

    static func read() -> DiskUsage? {
        let url = URL(fileURLWithPath: "/System/Volumes/Data")
        guard let values = try? url.resourceValues(forKeys: [
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey,
        ]),
            let total = values.volumeTotalCapacity,
            let free = values.volumeAvailableCapacity,
            let available = values.volumeAvailableCapacityForImportantUsage
        else { return nil }
        return DiskUsage(total: UInt64(total), available: UInt64(max(available, Int64(free))), free: UInt64(free))
    }
}
