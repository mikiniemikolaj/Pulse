import ServiceManagement
import SwiftUI

struct ContentView: View {
    private enum Section: Int {
        case cpu, memory, disk, network, battery, settings
    }

    let monitor: Monitor
    let panel: PanelState
    @Bindable var alerts: Alerts
    @Bindable var settings: Settings
    /// Otwarta jest najwyżej jedna karta, żeby panel zawsze mieścił się na ekranie.
    @State private var openSection: Section? = .cpu
    @State private var loginItem = LoginItem()

    var body: some View {
        VStack(spacing: 8) {
            card(
                .cpu, "Procesor", icon: "cpu", color: .blue, value: Format.percent(monitor.cpu?.total),
                valueColor: .load(monitor.cpu?.total ?? 0, normal: .primary)
            ) {
                LineChart(points: monitor.cpuHistory, maximum: 100, color: .load(monitor.cpu?.total ?? 0, normal: .blue))
                    .frame(height: 52)
                if let cores = monitor.cpu?.cores {
                    CoreBars(loads: cores)
                        .frame(height: 32)
                }
                DetailRow(label: "Aplikacje", value: Format.percent(monitor.cpu?.user))
                DetailRow(label: "System", value: Format.percent(monitor.cpu?.system))
                Divider()
                processList(monitor.processes) { DetailRow(label: $0.name, value: Format.number($0.cpu) + "%") }
            }
            card(
                .memory, "Pamięć RAM", icon: "memorychip", color: .purple, value: Format.memory(monitor.memory?.used),
                valueColor: pressure.color
            ) {
                if let memory = monitor.memory {
                    SegmentBar(parts: [
                        part(memory.app, of: memory.total, .purple),
                        part(memory.wired, of: memory.total, .pink),
                        part(memory.compressed, of: memory.total, .orange),
                        part(memory.other, of: memory.total, .gray),
                    ])
                }
                DetailRow(label: "Aplikacje", value: Format.memory(monitor.memory?.app), color: .purple)
                DetailRow(label: "Rezydentna", value: Format.memory(monitor.memory?.wired), color: .pink)
                DetailRow(label: "Skompresowana", value: Format.memory(monitor.memory?.compressed), color: .orange)
                DetailRow(label: "Pozostała, głównie dla sprzętu", value: Format.memory(monitor.memory?.other), color: .gray)
                DetailRow(label: "Pliki w cache", value: Format.memory(monitor.memory?.cached))
                DetailRow(label: "Obciążenie pamięci", value: pressure.name)
                DetailRow(label: "Razem w Macu", value: Format.memory(monitor.memory?.total))
                Divider()
                processList(monitor.memoryProcesses) { DetailRow(label: $0.name, value: Format.processMemory($0.bytes)) }
            }
            card(
                .disk, "Dysk", icon: "internaldrive", color: .teal, value: "\(Format.disk(monitor.disk?.available)) wolne",
                valueColor: diskIsFull ? .red : .primary
            ) {
                if let disk = monitor.disk {
                    SegmentBar(parts: [part(disk.used, of: disk.total, diskIsFull ? .red : .teal)])
                }
                DetailRow(label: "Zajęte", value: Format.disk(monitor.disk?.used), color: diskIsFull ? .red : .teal)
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
                let isLow = battery.percent <= 20 && !battery.isPluggedIn
                card(
                    .battery, "Bateria", icon: battery.isPluggedIn ? "bolt.fill" : "battery.75percent",
                    color: isLow ? .red : .orange, value: "\(battery.percent)%", valueColor: isLow ? .red : .primary
                ) {
                    SegmentBar(parts: [.init(fraction: Double(battery.percent) / 100, color: isLow ? .red : .orange)])
                    DetailRow(label: "Stan", value: battery.isCharging ? "ładowanie" : battery.isPluggedIn ? "zasilacz" : "na baterii")
                    if let minutes = battery.minutesLeft {
                        DetailRow(label: battery.isCharging ? "Do pełna" : "Pozostało", value: "\(minutes / 60) h \(minutes % 60) min")
                    }
                    DetailRow(label: "Maksymalna pojemność", value: monitor.batteryCapacity ?? "—")
                    DetailRow(label: "Cykle", value: battery.cycles.map(String.init) ?? "—")
                }
            }
            settingsCard
            footer
                .entrance(6, isShown: panel.isShown)
        }
        .padding(12)
        .frame(width: 340)
        .background(PanelBackground())
        .clipShape(.rect(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(.primary.opacity(0.12)))
        .shadow(color: .black.opacity(0.25), radius: 12, y: 5)
        .panelTransition(isShown: panel.isShown)
        .task(id: openSection) {
            if openSection == .memory { await monitor.watchMemoryProcesses() }
        }
        .padding(.horizontal, 24)
        .padding(.top, 6)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private var settingsCard: some View {
        card(
            .settings, "Ustawienia", icon: "gearshape.fill", color: .gray,
            value: needsAttention ? "Wymaga uwagi" : "", valueColor: .orange
        ) {
            Text("W pasku menu").foregroundStyle(.secondary)
            LazyVGrid(columns: Array(repeating: GridItem(spacing: 6), count: 3), spacing: 6) {
                ForEach(MenuBarItem.allCases) { item in
                    Chip(title: item.name, isOn: settings.menuBarItems.contains(item)) { settings.show(item, $0) }
                }
            }
            HStack {
                Text("Odświeżanie co").foregroundStyle(.secondary)
                Spacer()
                Picker("Odświeżanie co", selection: $settings.interval) {
                    ForEach(Settings.intervals, id: \.self) { Text("\($0) s") }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            Divider()
            switchRow("Alerty o obciążeniu, dysku i baterii", isOn: $alerts.isEnabled)
            if alerts.isEnabled, alerts.isBlocked {
                warning("Powiadomienia są wyłączone. Otwórz ustawienia", action: alerts.openSettings)
            }
            switchRow("Uruchamiaj przy logowaniu", isOn: Binding(get: { loginItem.isEnabled }, set: loginItem.set))
            if loginItem.needsApproval {
                warning("macOS czeka na zgodę. Otwórz ustawienia") { SMAppService.openSystemSettingsLoginItems() }
            } else if let error = loginItem.error {
                Text(error).foregroundStyle(.orange)
            }
        }
        .font(.system(size: 12))
        .onAppear(perform: alerts.refreshPermission)
    }

    private var needsAttention: Bool {
        (alerts.isEnabled && alerts.isBlocked) || loginItem.needsApproval || loginItem.error != nil
    }

    private func switchRow(_ title: String, isOn: Binding<Bool>) -> some View {
        HStack {
            Text(title).foregroundStyle(.secondary)
            Spacer()
            Toggle(title, isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
        }
    }

    private func warning(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(.plain)
            .foregroundStyle(.orange)
    }

    private var footer: some View {
        HStack {
            Spacer()
            Button("Zakończ") { NSApp.terminate(nil) }
                .buttonStyle(.plain)
        }
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 6)
        .padding(.top, 2)
    }

    private var pressure: (name: String, color: Color) {
        switch monitor.memory?.pressure {
        case .normal: ("w normie", .primary)
        case .warning: ("podwyższone", .orange)
        case .critical: ("krytyczne", .red)
        case nil: ("—", .primary)
        }
    }

    /// Mniej niż 10% dostępnego miejsca.
    private var diskIsFull: Bool {
        guard let disk = monitor.disk else { return false }
        return Double(disk.available) < Double(disk.total) * 0.1
    }

    private func part(_ value: UInt64, of total: UInt64, _ color: Color) -> SegmentBar.Part {
        .init(fraction: Double(value) / Double(total), color: color)
    }

    @ViewBuilder
    private func processList<Item: Identifiable>(_ items: [Item]?, row: @escaping (Item) -> DetailRow) -> some View {
        if let items {
            VStack(spacing: 7) {
                ForEach(items, content: row)
            }
            .animation(.spring(duration: 0.4, bounce: 0.15), value: items.map(\.id))
        } else {
            Text("Mierzę procesy…")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
    }

    private func card(
        _ section: Section, _ title: String, icon: String, color: Color, value: String, valueColor: Color = .primary,
        @ViewBuilder details: () -> some View
    ) -> some View {
        ExpandableCard(
            title: title, icon: icon, color: color, value: value, valueColor: valueColor,
            isOpen: openSection == section,
            toggle: { openSection = openSection == section ? nil : section }
        ) {
            VStack(alignment: .leading, spacing: 7, content: details)
        }
        .entrance(section.rawValue, isShown: panel.isShown)
    }
}

/// Mały przycisk, który włącza i wyłącza jeden element.
private struct Chip: View {
    let title: String
    let isOn: Bool
    let set: (Bool) -> Void

    var body: some View {
        Button { withAnimation(.easeOut(duration: 0.15)) { set(!isOn) } } label: {
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 5)
                .foregroundStyle(isOn ? .white : .secondary)
                .background(isOn ? AnyShapeStyle(.blue) : AnyShapeStyle(.primary.opacity(0.08)), in: .rect(cornerRadius: 7))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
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
    let settings = Settings()
    return ContentView(monitor: Monitor(settings: settings), panel: panel, alerts: Alerts(), settings: settings)
}
