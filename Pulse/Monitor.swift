import Foundation
import Observation

/// Zbiera wszystkie odczyty w jednym miejscu, żeby pasek menu i panel pokazywały te same dane.
@MainActor @Observable
final class Monitor {
    private(set) var cpu: CPUUsage?
    private(set) var memory: MemoryUsage?
    private(set) var disk: DiskUsage?
    private(set) var network: NetworkUsage?
    private(set) var battery: BatteryStatus?
    private(set) var batteryCapacity: String?
    private(set) var processes: [ProcessUsage]?
    private(set) var memoryProcesses: [ProcessMemory]?

    private(set) var cpuHistory: [ChartPoint] = []
    private(set) var downloadHistory: [ChartPoint] = []
    private(set) var uploadHistory: [ChartPoint] = []

    /// Wywoływane po każdym odczycie procesora i pamięci.
    @ObservationIgnored var onUpdate: (() -> Void)?

    @ObservationIgnored private let cpuReader = CPUReader()
    @ObservationIgnored private let networkReader = NetworkReader()
    @ObservationIgnored private let settings: Settings
    @ObservationIgnored private var panelOpen = false
    @ObservationIgnored private var tasks: [Task<Void, Never>] = []

    init(settings: Settings) {
        self.settings = settings
        settings.onIntervalChange = { [weak self] in
            guard let self else { return }
            start(panelOpen: panelOpen)
        }
    }

    /// Przy zamkniętym panelu nie czytamy procesów, żeby Pulse sam nie obciążał Maca.
    func start(panelOpen: Bool) {
        self.panelOpen = panelOpen
        let interval = Double(settings.interval)
        tasks.forEach { $0.cancel() }
        // Dysk czytamy też przy zamkniętym panelu, tylko rzadko, bo potrzebują go alerty.
        tasks = [
            every(interval) { $0.readBasics() },
            every(panelOpen ? 10 : 60) { $0.disk = DiskReader.read() },
        ]
        guard panelOpen else { return }

        memoryProcesses = nil
        if batteryCapacity == nil {
            tasks.append(Task { [weak self] in
                let capacity = await BatteryReader.maximumCapacity()
                self?.batteryCapacity = capacity
            })
        }
    }

    /// Działa tylko przy rozwiniętej karcie procesora, bo gdzie indziej tej listy nie widać.
    func watchProcesses() async {
        processes = nil
        let reader = ProcessReader()
        _ = await reader.top(5)
        // Pierwszy wynik zawsze po 2 sekundach, żeby przy rzadkim odświeżaniu lista nie kazała na siebie czekać.
        var pause = 2
        while true {
            try? await Task.sleep(for: .seconds(pause))
            guard !Task.isCancelled else { return }
            if let top = await reader.top(5), !Task.isCancelled { processes = top }
            pause = max(2, settings.interval)
        }
    }

    /// Działa tylko przy rozwiniętej karcie pamięci, bo `top` kosztuje więcej niż pozostałe odczyty.
    func watchMemoryProcesses() async {
        let reader = ProcessReader()
        while !Task.isCancelled {
            if let top = await reader.topMemory(5), !Task.isCancelled { memoryProcesses = top }
            try? await Task.sleep(for: .seconds(5))
        }
    }

    private func readBasics() {
        // Przy zmianie trybu dwa odczyty mogą wypaść tuż po sobie; wtedy zostaje poprzednia wartość.
        if let usage = cpuReader.read() {
            cpu = usage
            add(usage.total, to: &cpuHistory)
        }
        memory = MemoryReader.read()
        if let usage = networkReader.read() {
            network = usage
            add(usage.download, to: &downloadHistory)
            add(usage.upload, to: &uploadHistory)
        }
        battery = BatteryReader.read()
        onUpdate?()
    }

    private func add(_ value: Double, to history: inout [ChartPoint]) {
        let now = Date.now
        history.append(ChartPoint(time: now, value: value))
        // Trochę ponad zakres wykresu, żeby linia zawsze sięgała lewej krawędzi.
        history.removeAll { now.timeIntervalSince($0.time) > LineChart.span + 10 }
    }

    private func every(_ seconds: Double, _ action: @escaping @MainActor (Monitor) async -> Void) -> Task<Void, Never> {
        Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await action(self)
                try? await Task.sleep(for: .seconds(seconds))
            }
        }
    }
}
