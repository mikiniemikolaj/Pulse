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
    private let updater = Updater()
    private var closing: Task<Void, Never>?
    private var statusItem: NSStatusItem!
    private lazy var panel = makePanel()
    private var outsideClicks: Any?
    private var shownText: String?
    private var showedIcon = false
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
            button.imagePosition = .imageOnly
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
        monitor.onLeak = { [weak self] in self?.alerts.report($0) }
        alerts.start()
        updater.start()
        hotKey.start { [weak self] in self?.togglePanel() }
        monitor.start(panelOpen: false)
        watchScreen(NSWorkspace.screensDidSleepNotification, isAsleep: true)
        watchScreen(NSWorkspace.screensDidWakeNotification, isAsleep: false)
    }

    private func watchScreen(_ name: Notification.Name, isAsleep: Bool) {
        NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.monitor.screenIsAsleep = isAsleep }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        openPanel()
        return false
    }

    private func updateTitle() {
        guard let button = statusItem.button else { return }
        let items = settings.menuBarItems
        let text = MenuBarItem.allCases.filter(items.contains).compactMap(text).joined(separator: "  ")
        let showsIcon = items.contains(.icon) || text.isEmpty
        guard text != shownText || showsIcon != showedIcon else { return }
        shownText = text
        showedIcon = showsIcon
        button.image = menuBarImage(text, icon: showsIcon ? icon : nil)
        button.setAccessibilityLabel(text.isEmpty ? "Pulse" : "Pulse, \(text)")
    }

    private func menuBarImage(_ text: String, icon: NSImage?) -> NSImage {
        let label = NSAttributedString(string: text, attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)])
        let labelSize = label.size()
        let iconSize = icon?.size ?? .zero
        let gap: CGFloat = icon == nil || text.isEmpty ? 0 : 5
        let size = NSSize(width: ceil(iconSize.width + gap + labelSize.width), height: 18)
        let image = NSImage(size: size, flipped: false) { area in
            icon?.draw(in: NSRect(x: 0, y: (area.height - iconSize.height) / 2, width: iconSize.width, height: iconSize.height))
            label.draw(at: NSPoint(x: iconSize.width + gap, y: (area.height - labelSize.height) / 2))
            return true
        }
        image.isTemplate = true
        return image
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
        let content = NSHostingView(rootView: ContentView(monitor: monitor, panel: state, alerts: alerts, settings: settings, hotKey: hotKey, updater: updater))
        panel.contentView = content

        let width = content.fittingSize.width
        let x = max(area.minX, min(icon.midX - width / 2, area.maxX - width))
        panel.setFrame(NSRect(x: x, y: area.minY, width: width, height: icon.minY - area.minY), display: true)
        panel.makeKeyAndOrderFront(nil)
        state.isShown = true
        button.highlight(true)
        monitor.start(panelOpen: true)
        updater.checkIfStale()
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
