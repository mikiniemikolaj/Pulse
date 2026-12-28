import Foundation

/// Liczby zapisane tak, jak przyjęło się w wybranym języku.
@MainActor
enum Format {
    static func percent(_ value: Double?) -> String {
        value.map { "\(Int($0.rounded()))%" } ?? "—"
    }

    static func memory(_ bytes: UInt64?) -> String {
        guard let bytes else { return "—" }
        // Dwa miejsca po przecinku, tak jak w Monitorze aktywności.
        return number(Double(bytes) / 1_073_741_824, decimals: 2) + " GB"
    }

    /// Poniżej 1 GB pokazuje MB.
    static func processMemory(_ bytes: UInt64) -> String {
        bytes < 1_073_741_824 ? number(Double(bytes) / 1_048_576, decimals: 0) + " MB" : memory(bytes)
    }

    /// Dyski liczy się w GB po miliard bajtów, tak jak robi to Finder.
    static func disk(_ bytes: UInt64?) -> String {
        guard let bytes else { return "—" }
        return number(Double(bytes) / 1_000_000_000) + " GB"
    }

    static func speed(_ bytesPerSecond: Double?) -> String {
        guard let value = bytesPerSecond else { return "—" }
        return value >= 1_000_000 ? number(value / 1_000_000) + " MB/s" : number(value / 1_000) + " KB/s"
    }

    static func number(_ value: Double, decimals: Int = 1) -> String {
        value.formatted(.number.precision(.fractionLength(decimals)).locale(Settings.shared.language.locale))
    }
}
