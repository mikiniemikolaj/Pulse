import SwiftUI

struct ContentView: View {
    private enum Section: Int {
        case cpu, memory, disk, network, battery
    }

    let monitor: Monitor
    let panel: PanelState
    /// Otwarta jest najwyżej jedna karta, żeby panel zawsze mieścił się na ekranie.
    @State private var openSection: Section? = .cpu

    var body: some View {
        VStack(spacing: 8) {
            card(.cpu, "Procesor", icon: "cpu", color: .blue, value: Format.percent(monitor.cpu?.total)) {
                LineChart(points: monitor.cpuHistory, maximum: 100, color: .blue)
                    .frame(height: 52)
                DetailRow(label: "Aplikacje", value: Format.percent(monitor.cpu?.user))
                DetailRow(label: "System", value: Format.percent(monitor.cpu?.system))
                Divider()
                if let processes = monitor.processes {
                    VStack(spacing: 7) {
                        ForEach(processes) { process in
                            DetailRow(label: process.name, value: Format.number(process.cpu) + "%")
                        }
                    }
                    .animation(.spring(duration: 0.4, bounce: 0.15), value: processes.map(\.id))
                } else {
                    Text("Mierzę procesy…")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
            }
            card(.memory, "Pamięć RAM", icon: "memorychip", color: .purple, value: Format.memory(monitor.memory?.used)) {
                if let memory = monitor.memory {
                    SegmentBar(parts: [
                        part(memory.app, of: memory.total, .purple),
                        part(memory.wired, of: memory.total, .pink),
                        part(memory.compressed, of: memory.total, .orange),
                    ])
                }
                DetailRow(label: "Aplikacje", value: Format.memory(monitor.memory?.app), color: .purple)
                DetailRow(label: "Rezydentna", value: Format.memory(monitor.memory?.wired), color: .pink)
                DetailRow(label: "Skompresowana", value: Format.memory(monitor.memory?.compressed), color: .orange)
                DetailRow(label: "Razem w Macu", value: Format.memory(monitor.memory?.total))
            }
            card(.disk, "Dysk", icon: "internaldrive", color: .teal, value: "\(Format.disk(monitor.disk?.available)) wolne") {
                if let disk = monitor.disk {
                    SegmentBar(parts: [part(disk.used, of: disk.total, .teal)])
                }
                DetailRow(label: "Zajęte", value: Format.disk(monitor.disk?.used), color: .teal)
                DetailRow(label: "Fizycznie wolne", value: Format.disk(monitor.disk?.free))
                DetailRow(label: "Pojemność", value: Format.disk(monitor.disk?.total))
            }
            card(.network, "Sieć", icon: "network", color: .green, value: "↓ \(Format.speed(monitor.network?.download))") {
                DetailRow(label: "Pobieranie", value: Format.speed(monitor.network?.download), color: .green)
                LineChart(points: monitor.downloadHistory, color: .green)
                    .frame(height: 38)
                DetailRow(label: "Wysyłanie", value: Format.speed(monitor.network?.upload), color: .indigo)
                LineChart(points: monitor.uploadHistory, color: .indigo)
                    .frame(height: 38)
            }
            if let battery = monitor.battery {
                card(.battery, "Bateria", icon: battery.isPluggedIn ? "bolt.fill" : "battery.75percent", color: .orange, value: "\(battery.percent)%") {
                    SegmentBar(parts: [.init(fraction: Double(battery.percent) / 100, color: .orange)])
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
                .entrance(5, isShown: panel.isShown)
        }
        .padding(12)
        .frame(width: 340)
        .background(PanelBackground())
        .clipShape(.rect(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(.primary.opacity(0.12)))
        .shadow(color: .black.opacity(0.25), radius: 12, y: 5)
        .panelTransition(isShown: panel.isShown)
        .padding(.horizontal, 24)
        .padding(.top, 6)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func part(_ value: UInt64, of total: UInt64, _ color: Color) -> SegmentBar.Part {
        .init(fraction: Double(value) / Double(total), color: color)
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
        .entrance(section.rawValue, isShown: panel.isShown)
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
    let panel = PanelState()
    panel.isShown = true
    return ContentView(monitor: Monitor(), panel: panel)
}
