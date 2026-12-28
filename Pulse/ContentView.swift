import SwiftUI

struct ContentView: View {
    @State private var cpuReader = CPUReader()
    @State private var cpu: CPUUsage?
    @State private var memory: MemoryUsage?
    @State private var disk: DiskUsage?
    @State private var networkReader = NetworkReader()
    @State private var network: NetworkUsage?
    @State private var battery: BatteryStatus?
    @State private var batteryCapacity: String?
    @State private var processReader = ProcessReader()
    @State private var processes: [ProcessUsage]?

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
            StatView(
                title: "Sieć", icon: "network",
                value: "↓ \(speed(network?.download))",
                details: "wysyłanie ↑ \(speed(network?.upload))"
            )
            if let battery {
                StatView(
                    title: "Bateria", icon: battery.isPluggedIn ? "bolt.fill" : "battery.75percent",
                    value: "\(battery.percent)%",
                    details: "\(batteryState(battery)) · pojemność \(batteryCapacity ?? "—") · cykle \(battery.cycles.map(String.init) ?? "—")"
                )
            }
            ProcessList(processes: processes)
        }
        .padding(30)
        .frame(minWidth: 440)
        .task {
            while !Task.isCancelled {
                cpu = cpuReader.read()
                memory = MemoryReader.read()
                network = networkReader.read()
                battery = BatteryReader.read()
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
        .task {
            while !Task.isCancelled {
                if let top = await processReader.top(5) { processes = top }
                try? await Task.sleep(for: .seconds(3))
            }
        }
        .task {
            batteryCapacity = await BatteryReader.maximumCapacity()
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

    private func batteryState(_ battery: BatteryStatus) -> String {
        let state = battery.isCharging ? "ładowanie" : battery.isPluggedIn ? "zasilacz" : "na baterii"
        guard let minutes = battery.minutesLeft else { return state }
        return "\(state), jeszcze \(minutes / 60) h \(minutes % 60) min"
    }

    private func speed(_ bytesPerSecond: Double?) -> String {
        guard let bytesPerSecond else { return "—" }
        let megabytes = bytesPerSecond >= 1_000_000
        let value = bytesPerSecond / (megabytes ? 1_000_000 : 1_000)
        return value.formatted(.number.precision(.fractionLength(1))) + (megabytes ? " MB/s" : " KB/s")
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

private struct ProcessList: View {
    let processes: [ProcessUsage]?

    var body: some View {
        VStack(spacing: 6) {
            Label("Najbardziej obciążają procesor", systemImage: "list.number")
                .foregroundStyle(.secondary)
            if let processes {
                ForEach(processes) { process in
                    HStack {
                        Text(process.name)
                        Spacer()
                        Text(process.cpu.formatted(.number.precision(.fractionLength(1))) + "%")
                            .monospacedDigit()
                    }
                }
            } else {
                Text("Mierzę…")
            }
        }
        .frame(maxWidth: 300)
    }
}

#Preview {
    ContentView()
}
