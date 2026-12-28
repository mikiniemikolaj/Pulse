import SwiftUI

struct ContentView: View {
    @State private var cpuReader = CPUReader()
    @State private var cpu: CPUUsage?
    @State private var memory: MemoryUsage?
    @State private var disk: DiskUsage?

    var body: some View {
        VStack(spacing: 28) {
            StatView(
                title: "Procesor", icon: "cpu",
                value: percent(cpu?.total),
                details: "aplikacje \(percent(cpu?.user)) · system \(percent(cpu?.system))"
            )
            StatView(
                title: "Pamięć RAM", icon: "memorychip",
                value: gigabytes(memory?.used),
                details: "aplikacje \(gigabytes(memory?.app)) · rezydentna \(gigabytes(memory?.wired)) · skompresowana \(gigabytes(memory?.compressed))"
            )
            StatView(
                title: "Dysk", icon: "internaldrive",
                value: diskSize(disk?.available),
                details: "dostępne z \(diskSize(disk?.total)) · zajęte \(diskSize(disk?.used)) · fizycznie wolne \(diskSize(disk?.free))"
            )
        }
        .padding(30)
        .frame(minWidth: 440)
        .task {
            while !Task.isCancelled {
                cpu = cpuReader.read()
                memory = MemoryReader.read()
                try? await Task.sleep(for: .seconds(2))
            }
        }
        .task {
            // Miejsce na dysku zmienia się wolno, więc wystarczy rzadszy odczyt.
            while !Task.isCancelled {
                disk = DiskReader.read()
                try? await Task.sleep(for: .seconds(10))
            }
        }
    }

    private func percent(_ value: Double?) -> String {
        value.map { "\(Int($0.rounded()))%" } ?? "—"
    }

    private func gigabytes(_ bytes: UInt64?) -> String {
        guard let bytes else { return "—" }
        return (Double(bytes) / 1_073_741_824).formatted(.number.precision(.fractionLength(2))) + " GB"
    }

    /// Dyski liczy się w GB po miliard bajtów, tak jak robi to Finder.
    private func diskSize(_ bytes: UInt64?) -> String {
        guard let bytes else { return "—" }
        return (Double(bytes) / 1_000_000_000).formatted(.number.precision(.fractionLength(1))) + " GB"
    }
}

private struct StatView: View {
    let title: String
    let icon: String
    let value: String
    let details: String

    var body: some View {
        VStack(spacing: 6) {
            Label(title, systemImage: icon)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 44, weight: .semibold, design: .rounded))
            Text(details)
                .foregroundStyle(.secondary)
        }
        .monospacedDigit()
    }
}

#Preview {
    ContentView()
}
