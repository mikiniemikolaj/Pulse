import SwiftUI

struct ContentView: View {
    private enum Section {
        case cpu, memory, disk, network, battery
    }

    let monitor: Monitor
    /// Otwarta jest najwyżej jedna karta, żeby panel zawsze mieścił się na ekranie.
    @State private var openSection: Section? = .cpu

    var body: some View {
        VStack(spacing: 8) {
            card(.cpu, "Procesor", icon: "cpu", color: .blue, value: Format.percent(monitor.cpu?.total)) {
                DetailRow(label: "Aplikacje", value: Format.percent(monitor.cpu?.user))
                DetailRow(label: "System", value: Format.percent(monitor.cpu?.system))
                Divider()
                if let processes = monitor.processes {
                    ForEach(processes) { process in
                        DetailRow(label: process.name, value: Format.number(process.cpu) + "%")
                    }
                } else {
                    Text("Mierzę procesy…")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
            }
            card(.memory, "Pamięć RAM", icon: "memorychip", color: .purple, value: Format.memory(monitor.memory?.used)) {
                DetailRow(label: "Aplikacje", value: Format.memory(monitor.memory?.app))
                DetailRow(label: "Rezydentna", value: Format.memory(monitor.memory?.wired))
                DetailRow(label: "Skompresowana", value: Format.memory(monitor.memory?.compressed))
                DetailRow(label: "Razem w Macu", value: Format.memory(monitor.memory?.total))
            }
            card(.disk, "Dysk", icon: "internaldrive", color: .teal, value: "\(Format.disk(monitor.disk?.available)) wolne") {
                DetailRow(label: "Zajęte", value: Format.disk(monitor.disk?.used))
                DetailRow(label: "Fizycznie wolne", value: Format.disk(monitor.disk?.free))
                DetailRow(label: "Pojemność", value: Format.disk(monitor.disk?.total))
            }
            card(.network, "Sieć", icon: "network", color: .green, value: "↓ \(Format.speed(monitor.network?.download))") {
                DetailRow(label: "Pobieranie", value: Format.speed(monitor.network?.download))
                DetailRow(label: "Wysyłanie", value: Format.speed(monitor.network?.upload))
            }
            if let battery = monitor.battery {
                card(.battery, "Bateria", icon: battery.isPluggedIn ? "bolt.fill" : "battery.75percent", color: .orange, value: "\(battery.percent)%") {
                    DetailRow(label: "Stan", value: battery.isCharging ? "ładowanie" : battery.isPluggedIn ? "zasilacz" : "na baterii")
                    if let minutes = battery.minutesLeft {
                        DetailRow(label: battery.isCharging ? "Do pełna" : "Pozostało", value: "\(minutes / 60) h \(minutes % 60) min")
                    }
                    DetailRow(label: "Maksymalna pojemność", value: monitor.batteryCapacity ?? "—")
                    DetailRow(label: "Cykle", value: battery.cycles.map(String.init) ?? "—")
                }
            }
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

    private func card(
        _ section: Section, _ title: String, icon: String, color: Color, value: String,
        @ViewBuilder details: () -> some View
    ) -> some View {
        ExpandableCard(
            title: title, icon: icon, color: color, value: value,
            isOpen: openSection == section,
            toggle: { openSection = openSection == section ? nil : section }
        ) {
            VStack(alignment: .leading, spacing: 7, content: details)
        }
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
