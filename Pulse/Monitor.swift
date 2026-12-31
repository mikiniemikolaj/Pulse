import Foundation
import Observation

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
    private(set) var batteryApps: [AppEnergy] = []
    private(set) var leaks: [MemoryLeak] = []

    private(set) var cpuHistory: [ChartPoint] = []
    private(set) var downloadHistory: [ChartPoint] = []
    private(set) var uploadHistory: [ChartPoint] = []

    @ObservationIgnored var onUpdate: (() -> Void)?
    @ObservationIgnored var onLeak: ((MemoryLeak) -> Void)?
    @ObservationIgnored private var reportedLeaks: Set<ProcessKey> = []
    @ObservationIgnored private var hiddenLeaks: Set<ProcessKey> = []

    @ObservationIgnored private let cpuReader = CPUReader()
    @ObservationIgnored private let networkReader = NetworkReader()
    @ObservationIgnored private let tracker = AppTracker()
    @ObservationIgnored private let settings: Settings
    @ObservationIgnored private var panelOpen = false
    @ObservationIgnored var screenIsAsleep = false {
        didSet { if screenIsAsleep != oldValue { start(panelOpen: panelOpen) } }
    }
    @ObservationIgnored private var tasks: [Task<Void, Never>] = []

    init(settings: Settings) {
        self.settings = settings
        settings.onIntervalChange = { [weak self] in
            guard let self else { return }
            start(panelOpen: panelOpen)
        }
    }

    func start(panelOpen: Bool) {
        self.panelOpen = panelOpen
        let interval = Double(screenIsAsleep ? max(settings.interval, 10) : settings.interval)
        tasks.forEach { $0.cancel() }
        tasks = [
            every(interval) { $0.readBasics() },
            every(panelOpen ? 10 : 60) { $0.disk = await DiskReader.current() },
            every(panelOpen ? 10 : 60) { await $0.trackApps() },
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

    func watchProcesses() async {
        processes = nil
        let reader = ProcessReader()
        _ = await reader.top(5)
        var pause = 1
        while true {
            try? await Task.sleep(for: .seconds(pause))
            guard !Task.isCancelled else { return }
            if let top = await reader.top(5), !Task.isCancelled { processes = top }
            pause = max(2, settings.interval)
        }
    }

    func watchMemoryProcesses() async {
        let reader = ProcessReader()
        while !Task.isCancelled {
            if let top = await reader.topMemory(5), !Task.isCancelled { memoryProcesses = top }
            try? await Task.sleep(for: .seconds(5))
        }
    }

    private func trackApps() async {
        let onBattery = BatteryReader.read().map { !$0.isPluggedIn } ?? false
        let result = await tracker.update(onBattery: onBattery)
        if result.energy != batteryApps { batteryApps = result.energy }

        let visible = result.leaks.filter { !hiddenLeaks.contains($0.key) }
        if visible != leaks { leaks = visible }
        for leak in visible where reportedLeaks.insert(leak.key).inserted { onLeak?(leak) }
        let current = Set(result.leaks.map(\.key))
        reportedLeaks.formIntersection(current)
        hiddenLeaks.formIntersection(current)
    }

    func hide(_ leak: MemoryLeak) {
        hiddenLeaks.insert(leak.key)
        leaks.removeAll { $0.key == leak.key }
    }

    private func readBasics() {
        if let usage = cpuReader.read() {
            cpu = usage
            add(usage.total, to: &cpuHistory)
        }
        let memory = MemoryReader.read()
        if self.memory != memory { self.memory = memory }
        if let usage = networkReader.read() {
            network = usage
            add(usage.download, to: &downloadHistory)
            add(usage.upload, to: &uploadHistory)
        }
        let battery = BatteryReader.read()
        if self.battery != battery { self.battery = battery }
        onUpdate?()
    }

    private func add(_ value: Double, to history: inout [ChartPoint]) {
        let now = Date.now
        history.append(ChartPoint(time: now, value: value))
        history.removeAll { now.timeIntervalSince($0.time) > LineChart.span + 10 }
    }

    private func every(_ seconds: Double, _ action: @escaping @MainActor (Monitor) async -> Void) -> Task<Void, Never> {
        Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await action(self)
                try? await Task.sleep(for: .seconds(seconds), tolerance: .seconds(seconds * 0.1))
            }
        }
    }
}
