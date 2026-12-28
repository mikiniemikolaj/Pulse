import Foundation

struct DiskUsage: Equatable {
    let total: UInt64
    /// Dostępne miejsce razem z plikami, które macOS sam usunie, gdy zabraknie miejsca. Tyle pokazuje Finder.
    let available: UInt64
    /// Miejsce wolne fizycznie w tej chwili.
    let free: UInt64

    var used: UInt64 { total - min(available, total) }
}

enum DiskReader {
    static func read() -> DiskUsage? {
        // Nowy URL przy każdym odczycie, bo URL zapamiętuje raz pobrane wartości.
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
