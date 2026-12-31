import Darwin
import Foundation
import Testing

struct CPUTests {
    @Test func liczyUżycieZRóżnicyTaktów() throws {
        let usage = try #require(CPUUsage(from: [[100, 100, 100, 0], [0, 0, 0, 0]], to: [[130, 110, 150, 10], [0, 0, 100, 0]]))
        #expect(usage.user == 20)
        #expect(usage.system == 5)
        #expect(usage.total == 25)
        #expect(usage.cores == [50, 0])
    }

    @Test func przepełnionyLicznikNiePsujeWyniku() throws {
        let usage = try #require(CPUUsage(from: [[.max - 9, 0, 0, 0]], to: [[40, 0, 50, 0]]))
        #expect(usage.user == 50)
    }

    @Test func bezPoprzedniegoOdczytuNieMaWyniku() {
        #expect(CPUUsage(from: [], to: [[1, 1, 1, 1]]) == nil)
        #expect(CPUUsage(from: [[1, 1, 1, 1]], to: [[1, 1, 1, 1]]) == nil)
    }
}

struct MemoryTests {
    private func stats() -> vm_statistics64 {
        var stats = vm_statistics64()
        stats.free_count = 100
        stats.speculative_count = 20
        stats.external_page_count = 200
        stats.internal_page_count = 400
        stats.purgeable_count = 50
        stats.wire_count = 150
        stats.compressor_page_count = 100
        return stats
    }

    @Test func dzieliPamięćJakMonitorAktywności() {
        let memory = MemoryUsage(stats: stats(), page: 10, total: 10_000, pressure: .normal)
        #expect(memory.used == 7_200)
        #expect(memory.app == 3_500)
        #expect(memory.wired == 1_500)
        #expect(memory.compressed == 1_000)
        #expect(memory.cached == 2_500)
        #expect(memory.other == 1_200)
        #expect(memory.percent == 72)
    }

    @Test func niespójneLicznikiNieSchodząPoniżejZera() {
        var stats = stats()
        stats.speculative_count = 500
        stats.purgeable_count = 900
        let memory = MemoryUsage(stats: stats, page: 10, total: 1_000, pressure: nil)
        #expect(memory.used == 0)
        #expect(memory.app == 0)
        #expect(memory.other == 0)
    }
}

struct NetworkTests {
    @Test func liczyPrędkośćZeWszystkichInterfejsów() {
        let usage = NetworkUsage(
            from: ["en0": .init(received: 1_000, sent: 100), "en1": .init(received: 0, sent: 0)],
            to: ["en0": .init(received: 5_000, sent: 300), "en1": .init(received: 2_000, sent: 0)],
            seconds: 2
        )
        #expect(usage == NetworkUsage(download: 3_000, upload: 100))
    }

    @Test func pomijaNowyInterfejsIWyzerowanyLicznik() {
        let usage = NetworkUsage(
            from: ["en0": .init(received: 9_000, sent: 9_000)],
            to: ["en0": .init(received: 10, sent: 10), "en5": .init(received: 7_000, sent: 7_000)],
            seconds: 1
        )
        #expect(usage == NetworkUsage(download: 0, upload: 0))
    }
}

struct EnergyTests {
    private let day = Date(timeIntervalSince1970: 0)

    @Test func dzieliEnergięMiędzyAplikacje() {
        var ledger = EnergyLedger()
        ledger.add(["Safari": 30, "Xcode": 40], on: day)
        ledger.add(["Safari": 30, "Notatki": 0.5], on: day)
        let top = ledger.top(5)
        #expect(top.map(\.name) == ["Safari", "Xcode"])
        #expect(top[0].share.rounded() == 60)
    }

    @Test func nowyDzieńZaczynaOdZera() {
        var ledger = EnergyLedger()
        ledger.add(["Safari": 30], on: day)
        ledger.add([:], on: day.addingTimeInterval(86_400))
        #expect(ledger.top(5).isEmpty)
    }

    @Test func liczyTylkoZnaneINoweProcesy() {
        let a = ProcessKey(pid: 1, started: 10), b = ProcessKey(pid: 2, started: 10), c = ProcessKey(pid: 3, started: 90)
        let growth = EnergyLedger.growth(from: [a: 5], to: [a: 7, b: 100, c: 1], since: 50)
        #expect(growth == [a: 2, c: 1])
    }

    @Test(arguments: [
        ("/Applications/Google Chrome.app/Contents/Frameworks/Helper.app/Contents/MacOS/Helper", "Google Chrome"),
        ("/usr/local/mysql/bin/mysqld", "mysqld"),
    ])
    func łączyProcesyWAplikację(path: String, name: String) {
        #expect(AppTracker.appName(path: path) == name)
    }
}

struct DiskTests {
    @Test func zajęteToWszystkoPozaDostępnym() {
        #expect(DiskUsage(total: 245, available: 35, free: 20).used == 210)
        #expect(DiskUsage(total: 10, available: 12, free: 10).used == 0)
    }
}

struct ProcessTests {
    @Test(arguments: [("0:01.50", 1.5), ("12:34.00", 754), ("1:02:03.25", 3_723.25), ("2-01:00:00", 176_400)])
    func czytaCzasZPs(text: String, seconds: Double) {
        #expect(ProcessReader.seconds(text[...]) == seconds)
    }

    @Test(arguments: [("0B", 0), ("912K", 933_888), ("533M", 558_891_008), ("533M+", 558_891_008), ("2G-", 2_147_483_648)])
    func czytaPamięćZTop(text: String, bytes: UInt64) {
        #expect(ProcessReader.bytes(text[...]) == bytes)
    }

    @Test func czytaListęZPs() {
        #expect(ProcessReader.times("    1   0:02.50\n 3344 1:00:00.00\nbłąd\n") == [1: 2.5, 3344: 3_600])
    }

    @Test func czytaListęZTop() {
        let output = "Processes: 900 total\nPhysMem: 15G used\n\nPID    MEM  \n608    677M+\n61509* 1G   \n99     2G   \n"
        #expect(ProcessReader.memory(output) == [608: 709_885_952, 99: 2_147_483_648])
    }

    @Test func liczyPrzyrostTylkoZnanychProcesów() {
        #expect(ProcessReader.growth(from: [1: 2, 2: 5, 3: 1], to: [1: 3.5, 2: 0.5, 4: 9]) == [1: 1.5])
    }

    @Test func wybieraNajwiększe() {
        #expect(ProcessReader.largest(2, of: [7: 1, 3: 9, 5: 9, 1: 0]).map(\.key) == [3, 5])
    }

    @Test func odrzucaNieznanyZapis() {
        #expect(ProcessReader.seconds("abc") == nil)
        #expect(ProcessReader.bytes("N/A") == nil)
        #expect(ProcessReader.bytes("") == nil)
    }
}
