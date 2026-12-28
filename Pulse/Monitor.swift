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

    /// Wywoływane po każdym odczycie procesora i pamięci.
    @ObservationIgnored var onUpdate: (() -> Void)?

    @ObservationIgnored private let cpuReader = CPUReader()
    @ObservationIgnored private let networkReader = NetworkReader()
    @ObservationIgnored private var tasks: [Task<Void, Never>] = []

    /// Przy zamkniętym panelu czytamy tylko to, co widać w pasku menu, żeby Pulse sam nie obciążał Maca.
    func start(panelOpen: Bool) {
        tasks.forEach { $0.cancel() }
        tasks = [every(panelOpen ? 2 : 3) { $0.readBasics() }]
        guard panelOpen else { return }

        processes = nil
        let processReader = ProcessReader()
        tasks.append(every(10) { $0.disk = DiskReader.read() })
        tasks.append(every(2) { monitor in
            guard let top = await processReader.top(5), !Task.isCancelled else { return }
            monitor.processes = top
        })
        if batteryCapacity == nil {
            tasks.append(Task { [weak self] in
                let capacity = await BatteryReader.maximumCapacity()
                self?.batteryCapacity = capacity
            })
        }
    }

    private func readBasics() {
        // Przy zmianie trybu dwa odczyty mogą wypaść tuż po sobie; wtedy zostaje poprzednia wartość.
        if let usage = cpuReader.read() { cpu = usage }
        memory = MemoryReader.read()
        if let usage = networkReader.read() { network = usage }
        battery = BatteryReader.read()
        onUpdate?()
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
