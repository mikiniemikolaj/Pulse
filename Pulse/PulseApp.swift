import AppKit
import SwiftUI

@main
@MainActor
final class PulseApp: NSObject, NSApplicationDelegate {
    private let settings = Settings.shared
    private lazy var monitor = Monitor(settings: settings)
    private let state = PanelState()
    private let alerts = Alerts()
    private let hotKey = HotKey()
    private var closing: Task<Void, Never>?
    private var statusItem: NSStatusItem!
    private lazy var panel = makePanel()
    private var outsideClicks: Any?
    private let icon = NSImage(systemSymbolName: "waveform.path.ecg", accessibilityDescription: "Pulse")

    static func main() {
        let app = NSApplication.shared
        let delegate = PulseApp()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.imagePosition = .imageLeading
            button.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
            button.toolTip = "Pulse"
            button.target = self
            button.action = #selector(togglePanel)
            button.sendAction(on: .leftMouseDown)
        }
        updateTitle()
        settings.onMenuBarChange = { [weak self] in self?.updateTitle() }
        monitor.onUpdate = { [weak self] in
            guard let self else { return }
            updateTitle()
            alerts.check(monitor)
        }
        alerts.start()
        hotKey.start { [weak self] in self?.togglePanel() }
        monitor.start(panelOpen: false)
    }

    /// Ponowne otwarcie Pulse z Findera albo Spotlight pokazuje panel.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        openPanel()
        return false
    }

    private func updateTitle() {
        guard let button = statusItem.button else { return }
        let items = settings.menuBarItems
        let title = MenuBarItem.allCases.filter(items.contains).compactMap(text).joined(separator: "  ")
        // Bez żadnego wybranego elementu zostaje ikona, bo inaczej nie byłoby w co kliknąć.
        let showsIcon = items.contains(.icon) || title.isEmpty
        if (button.image != nil) != showsIcon { button.image = showsIcon ? icon : nil }
        let spaced = showsIcon && !title.isEmpty ? " " + title : title
        if button.title != spaced { button.title = spaced }
    }

    private func text(for item: MenuBarItem) -> String? {
        switch item {
        case .icon: nil
        case .cpu: "CPU \(Format.percent(monitor.cpu?.total))"
        case .memory: "RAM \(Format.percent(monitor.memory?.percent))"
        case .disk: "\(tr("Dysk", "Disk")) \(Format.disk(monitor.disk?.available))"
        case .network: "↓ \(Format.speed(monitor.network?.download))"
        case .battery: monitor.battery.map { "Bat. \($0.percent)%" }
        }
    }

    @objc private func togglePanel() {
        state.isShown ? closePanel() : openPanel()
    }

    private func openPanel() {
        guard !state.isShown, let button = statusItem.button, let window = button.window,
              let screen = window.screen ?? .main else { return }
        closing?.cancel()
        let icon = window.convertToScreen(button.convert(button.bounds, to: nil))
        let area = screen.visibleFrame
        let content = NSHostingView(rootView: ContentView(monitor: monitor, panel: state, alerts: alerts, settings: settings, hotKey: hotKey))
        panel.contentView = content

        // Przezroczyste okno sięga od paska menu do dołu ekranu, a treść trzyma się jego góry.
        // Dzięki temu panel może zmieniać wysokość bez zmiany rozmiaru okna.
        let width = content.fittingSize.width
        let x = max(area.minX, min(icon.midX - width / 2, area.maxX - width))
        panel.setFrame(NSRect(x: x, y: area.minY, width: width, height: icon.minY - area.minY), display: true)
        panel.makeKeyAndOrderFront(nil)
        state.isShown = true
        button.highlight(true)
        monitor.start(panelOpen: true)
        outsideClicks = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.closePanel() }
        }
    }

    private func closePanel() {
        guard state.isShown else { return }
        state.isShown = false
        if let outsideClicks { NSEvent.removeMonitor(outsideClicks) }
        outsideClicks = nil
        statusItem.button?.highlight(false)
        closing = Task { [weak self] in
            try? await Task.sleep(for: .seconds(PanelState.closingTime + 0.05))
            guard !Task.isCancelled, let self else { return }
            panel.orderOut(nil)
            // Bez widoku zamknięty panel niczego nie rysuje.
            panel.contentView = nil
            monitor.start(panelOpen: false)
        }
    }

    private func makePanel() -> NSPanel {
        let panel = MenuPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.onEscape = { [weak self] in self?.closePanel() }
        return panel
    }
}

private final class MenuPanel: NSPanel {
    var onEscape: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { onEscape?() }
}
