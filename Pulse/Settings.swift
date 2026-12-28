import Foundation
import Observation

/// Elementy, które można pokazać w pasku menu, w kolejności wyświetlania.
enum MenuBarItem: String, CaseIterable, Identifiable {
    case icon, cpu, memory, disk, network, battery

    var id: Self { self }

    @MainActor var name: String {
        switch self {
        case .icon: tr("Ikona", "Icon")
        case .cpu: tr("Procesor", "CPU")
        case .memory: "RAM"
        case .disk: tr("Dysk", "Disk")
        case .network: tr("Sieć", "Network")
        case .battery: tr("Bateria", "Battery")
        }
    }
}

/// Wybory użytkownika, zapamiętywane między uruchomieniami.
@MainActor @Observable
final class Settings {
    static let shared = Settings()
    static let intervals = [1, 2, 5, 10]

    private static let menuBarKey = "menuBarItems"
    private static let intervalKey = "refreshInterval"
    private static let languageKey = "language"

    private(set) var menuBarItems: Set<MenuBarItem>
    /// Co ile sekund odświeżać odczyty.
    var interval: Int {
        didSet {
            guard interval != oldValue else { return }
            UserDefaults.standard.set(interval, forKey: Self.intervalKey)
            onIntervalChange?()
        }
    }
    var language: Language {
        didSet {
            UserDefaults.standard.set(language.rawValue, forKey: Self.languageKey)
            onMenuBarChange?()
        }
    }

    /// Zmienił się tekst w pasku menu, bo zmieniły się jego elementy albo język.
    @ObservationIgnored var onMenuBarChange: (() -> Void)?
    @ObservationIgnored var onIntervalChange: (() -> Void)?

    private init() {
        let saved = UserDefaults.standard.stringArray(forKey: Self.menuBarKey)?.compactMap(MenuBarItem.init)
        menuBarItems = Set(saved ?? [.icon, .cpu, .memory])
        let interval = UserDefaults.standard.integer(forKey: Self.intervalKey)
        self.interval = Self.intervals.contains(interval) ? interval : 2
        language = UserDefaults.standard.string(forKey: Self.languageKey).flatMap(Language.init) ?? .polish
    }

    func show(_ item: MenuBarItem, _ isShown: Bool) {
        if isShown { menuBarItems.insert(item) } else { menuBarItems.remove(item) }
        UserDefaults.standard.set(menuBarItems.map(\.rawValue).sorted(), forKey: Self.menuBarKey)
        onMenuBarChange?()
    }
}
