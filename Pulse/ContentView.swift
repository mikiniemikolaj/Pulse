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
    @Bindable var hotKey: HotKey
    let updater: Updater
    @State private var openSection: Section? = .cpu
    @State private var loginItem = LoginItem()

    var body: some View {
        VStack(spacing: 8) {
            if let release = updater.available {
                UpdateBanner(updater: updater, release: release)
                    .entrance(0, isShown: panel.isShown)
                    .transition(.opacity)
            }
            ForEach(monitor.leaks.prefix(2)) { leak in
                LeakBanner(leak: leak) { monitor.hide(leak) }
                    .entrance(0, isShown: panel.isShown)
                    .transition(.opacity)
            }
            card(
                .cpu, tr("Procesor", "Processor"), icon: "cpu", color: .blue, value: Format.percent(monitor.cpu?.total),
                valueColor: .load(monitor.cpu?.total ?? 0, normal: .primary)
            ) {
                LineChart(
                    points: monitor.cpuHistory, maximum: 100, color: .load(monitor.cpu?.total ?? 0, normal: .blue),
                    format: { Format.percent($0) }
                )
                .frame(height: 52)
                if let cores = monitor.cpu?.cores {
                    CoreBars(loads: cores)
                        .frame(height: 32)
                }
                DetailRow(label: tr("Aplikacje", "Apps"), value: Format.percent(monitor.cpu?.user))
                DetailRow(label: "System", value: Format.percent(monitor.cpu?.system))
                Divider()
                processList(monitor.processes) { DetailRow(label: $0.name, value: Format.number($0.cpu) + "%") }
            }
            card(
                .memory, tr("Pamięć RAM", "Memory"), icon: "memorychip", color: .purple, value: Format.memory(monitor.memory?.used),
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
                DetailRow(label: tr("Aplikacje", "Apps"), value: Format.memory(monitor.memory?.app), color: .purple)
                DetailRow(label: tr("Rezydentna", "Wired"), value: Format.memory(monitor.memory?.wired), color: .pink)
                DetailRow(label: tr("Skompresowana", "Compressed"), value: Format.memory(monitor.memory?.compressed), color: .orange)
                DetailRow(label: tr("Pozostała, głównie dla sprzętu", "Other, mostly for hardware"), value: Format.memory(monitor.memory?.other), color: .gray)
                DetailRow(label: tr("Pliki w cache", "Cached files"), value: Format.memory(monitor.memory?.cached))
                DetailRow(label: tr("Obciążenie pamięci", "Memory pressure"), value: pressure.name)
                DetailRow(label: tr("Razem w Macu", "Total in this Mac"), value: Format.memory(monitor.memory?.total))
                Divider()
                processList(monitor.memoryProcesses) { DetailRow(label: $0.name, value: Format.processMemory($0.bytes)) }
            }
            card(
                .disk, tr("Dysk", "Disk"), icon: "internaldrive", color: .teal, value: tr("\(Format.disk(monitor.disk?.available)) wolne", "\(Format.disk(monitor.disk?.available)) free"),
                valueColor: diskIsFull ? .red : .primary
            ) {
                if let disk = monitor.disk {
                    SegmentBar(parts: [part(disk.used, of: disk.total, diskIsFull ? .red : .teal)])
                }
                DetailRow(label: tr("Zajęte", "Used"), value: Format.disk(monitor.disk?.used), color: diskIsFull ? .red : .teal)
                DetailRow(label: tr("Fizycznie wolne", "Physically free"), value: Format.disk(monitor.disk?.free))
                DetailRow(label: tr("Pojemność", "Capacity"), value: Format.disk(monitor.disk?.total))
            }
            card(.network, tr("Sieć", "Network"), icon: "network", color: .green, value: "↓ \(Format.speed(monitor.network?.download))") {
                DetailRow(label: tr("Pobieranie", "Download"), value: Format.speed(monitor.network?.download), color: .green)
                LineChart(points: monitor.downloadHistory, color: .green, format: { Format.speed($0) })
                    .frame(height: 38)
                DetailRow(label: tr("Wysyłanie", "Upload"), value: Format.speed(monitor.network?.upload), color: .indigo)
                LineChart(points: monitor.uploadHistory, color: .indigo, format: { Format.speed($0) })
                    .frame(height: 38)
            }
            if let battery = monitor.battery {
                let isLow = battery.percent <= 20 && !battery.isPluggedIn
                card(
                    .battery, tr("Bateria", "Battery"), icon: battery.isPluggedIn ? "bolt.fill" : "battery.75percent",
                    color: isLow ? .red : .orange, value: "\(battery.percent)%", valueColor: isLow ? .red : .primary
                ) {
                    SegmentBar(parts: [.init(fraction: Double(battery.percent) / 100, color: isLow ? .red : .orange)])
                    DetailRow(label: tr("Stan", "Status"), value: battery.isCharging ? tr("ładowanie", "charging") : battery.isPluggedIn ? tr("zasilacz", "power adapter") : tr("na baterii", "on battery"))
                    if let minutes = battery.minutesLeft {
                        DetailRow(label: battery.isCharging ? tr("Do pełna", "Until full") : tr("Pozostało", "Remaining"), value: "\(minutes / 60) h \(minutes % 60) min")
                    }
                    DetailRow(label: tr("Maksymalna pojemność", "Maximum capacity"), value: monitor.batteryCapacity ?? "—")
                    DetailRow(label: tr("Cykle", "Cycles"), value: battery.cycles.map(String.init) ?? "—")
                    Divider()
                    Text(tr("Pożeracze baterii dzisiaj", "Battery hogs today"))
                        .font(.system(size: 12, weight: .medium))
                    if monitor.batteryApps.isEmpty {
                        Text(tr("Lista pojawi się po chwili pracy na baterii", "The list appears after some time on battery"))
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    } else {
                        processList(monitor.batteryApps) { DetailRow(label: $0.name, value: Format.percent($0.share)) }
                            .help(tr("Udział w energii, którą procesor zużył na Twoje aplikacje podczas pracy na baterii", "Share of the processor energy used by your apps while on battery"))
                    }
                }
            }
            settingsCard
            footer
                .entrance(6, isShown: panel.isShown)
        }
        .animation(.spring(duration: 0.42, bounce: 0.22), value: updater.available)
        .animation(.spring(duration: 0.42, bounce: 0.22), value: monitor.leaks.map(\.key))
        .padding(12)
        .frame(width: 340)
        .background(PanelBackground())
        .clipShape(.rect(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(.primary.opacity(0.12)))
        .shadow(color: .black.opacity(0.25), radius: 12, y: 5)
        .panelTransition(isShown: panel.isShown)
        .task(id: openSection) {
            switch openSection {
            case .cpu: await monitor.watchProcesses()
            case .memory: await monitor.watchMemoryProcesses()
            default: break
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 6)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private var settingsCard: some View {
        card(
            .settings, tr("Ustawienia", "Settings"), icon: "gearshape.fill", color: .gray,
            value: needsAttention ? tr("Wymaga uwagi", "Needs attention") : "", valueColor: .orange
        ) {
            Text(tr("W pasku menu", "In the menu bar")).foregroundStyle(.secondary)
            LazyVGrid(columns: Array(repeating: GridItem(spacing: 6), count: 3), spacing: 6) {
                ForEach(MenuBarItem.allCases) { item in
                    Chip(title: item.name, isOn: settings.menuBarItems.contains(item)) { settings.show(item, $0) }
                }
            }
            HStack {
                Text(tr("Odświeżanie co", "Refresh every")).foregroundStyle(.secondary)
                Spacer()
                Picker(tr("Odświeżanie co", "Refresh every"), selection: $settings.interval) {
                    ForEach(Settings.intervals, id: \.self) { Text("\($0) s") }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            HStack {
                Text(tr("Język", "Language")).foregroundStyle(.secondary)
                Spacer()
                Picker(tr("Język", "Language"), selection: $settings.language) {
                    ForEach(Language.allCases) { Text($0.name) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            Divider()
            switchRow(tr("Alerty o obciążeniu, wyciekach, dysku i baterii", "Load, leak, disk and battery alerts"), isOn: $alerts.isEnabled)
            if alerts.isEnabled, alerts.isBlocked {
                warning(tr("Powiadomienia są wyłączone. Otwórz ustawienia", "Notifications are off. Open settings"), action: alerts.openSettings)
            }
            switchRow(tr("Skrót \(HotKey.label) otwiera panel", "\(HotKey.label) opens the panel"), isOn: $hotKey.isEnabled)
            if hotKey.isUnavailable {
                Text(tr("Ten skrót zajęła inna aplikacja", "Another app is using this shortcut")).foregroundStyle(.orange)
            }
            switchRow(tr("Uruchamiaj przy logowaniu", "Open at login"), isOn: Binding(get: { loginItem.isEnabled }, set: loginItem.set))
            if loginItem.needsApproval {
                warning(tr("macOS czeka na zgodę. Otwórz ustawienia", "macOS needs your approval. Open settings")) { SMAppService.openSystemSettingsLoginItems() }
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
            Button(tr("Zakończ", "Quit")) { NSApp.terminate(nil) }
                .buttonStyle(.plain)
        }
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 6)
        .padding(.top, 2)
    }

    private var pressure: (name: String, color: Color) {
        switch monitor.memory?.pressure {
        case .normal: (tr("w normie", "normal"), .primary)
        case .warning: (tr("podwyższone", "elevated"), .orange)
        case .critical: (tr("krytyczne", "critical"), .red)
        case nil: ("—", .primary)
        }
    }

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
            Text(tr("Mierzę procesy…", "Measuring processes…"))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
    }

    private func card(
        _ section: Section, _ title: String, icon: String, color: Color, value: String, valueColor: Color = .primary,
        @ViewBuilder details: @escaping () -> some View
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
    let settings = Settings.shared
    return ContentView(monitor: Monitor(settings: settings), panel: panel, alerts: Alerts(), settings: settings, hotKey: HotKey(), updater: Updater())
}
