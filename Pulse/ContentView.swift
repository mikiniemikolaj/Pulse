import SwiftUI

struct ContentView: View {
    let monitor: Monitor

    var body: some View {
        VStack(spacing: 8) {
            StatRow(
                title: "Procesor", icon: "cpu",
                value: Format.percent(monitor.cpu?.total),
                details: "aplikacje \(Format.percent(monitor.cpu?.user)) · system \(Format.percent(monitor.cpu?.system))"
            )
            StatRow(
                title: "Pamięć RAM", icon: "memorychip",
                value: Format.memory(monitor.memory?.used),
                details: "aplikacje \(Format.memory(monitor.memory?.app)) · rezydentna \(Format.memory(monitor.memory?.wired)) · skompresowana \(Format.memory(monitor.memory?.compressed))"
            )
            StatRow(
                title: "Dysk", icon: "internaldrive",
                value: Format.disk(monitor.disk?.available),
                details: "dostępne z \(Format.disk(monitor.disk?.total)) · zajęte \(Format.disk(monitor.disk?.used)) · fizycznie wolne \(Format.disk(monitor.disk?.free))"
            )
            StatRow(
                title: "Sieć", icon: "network",
                value: "↓ \(Format.speed(monitor.network?.download))",
                details: "wysyłanie ↑ \(Format.speed(monitor.network?.upload))"
            )
            if let battery = monitor.battery {
                StatRow(
                    title: "Bateria", icon: battery.isPluggedIn ? "bolt.fill" : "battery.75percent",
                    value: "\(battery.percent)%",
                    details: "\(batteryState(battery)) · pojemność \(monitor.batteryCapacity ?? "—") · cykle \(battery.cycles.map(String.init) ?? "—")"
                )
            }
            ProcessList(processes: monitor.processes)
            Button("Zakończ Pulse") { NSApp.terminate(nil) }
                .buttonStyle(.plain)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(12)
        .frame(width: 340)
        .background(PanelBackground())
        .clipShape(.rect(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(.primary.opacity(0.12)))
        .shadow(color: .black.opacity(0.25), radius: 12, y: 5)
        .padding(.horizontal, 24)
        .padding(.top, 6)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func batteryState(_ battery: BatteryStatus) -> String {
        let state = battery.isCharging ? "ładowanie" : battery.isPluggedIn ? "zasilacz" : "na baterii"
        guard let minutes = battery.minutesLeft else { return state }
        return "\(state), jeszcze \(minutes / 60) h \(minutes % 60) min"
    }
}

private struct StatRow: View {
    let title: String
    let icon: String
    let value: String
    let details: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Label(title, systemImage: icon)
                Spacer()
                Text(value).font(.system(size: 15, weight: .semibold, design: .rounded))
            }
            Text(details)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .monospacedDigit()
        .card()
    }
}

private struct ProcessList: View {
    let processes: [ProcessUsage]?

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Label("Najbardziej obciążają procesor", systemImage: "list.number")
            if let processes {
                ForEach(processes) { process in
                    HStack {
                        Text(process.name)
                        Spacer()
                        Text(Format.number(process.cpu) + "%").monospacedDigit()
                    }
                    .font(.callout)
                    .foregroundStyle(.secondary)
                }
            } else {
                Text("Mierzę…").font(.callout).foregroundStyle(.secondary)
            }
        }
        .card()
    }
}

private extension View {
    func card() -> some View {
        padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.primary.opacity(0.06), in: .rect(cornerRadius: 12))
    }
}

/// Rozmyte tło takie jak w systemowych menu.
private struct PanelBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .popover
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

#Preview {
    ContentView(monitor: Monitor())
}
