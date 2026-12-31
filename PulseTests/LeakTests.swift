import Foundation
import Testing

struct LeakTests {
    private let mb: UInt64 = 1_048_576
    private let key = ProcessKey(pid: 1, started: 1)

    private func isLeak(_ megabytes: [UInt64]) -> Bool {
        LeakDetector.isLeak(megabytes.map { $0 * mb })
    }

    @Test func wykrywaStałyWzrost() {
        #expect(isLeak((0..<13).map { 500 + $0 * 40 }))
        #expect(isLeak([500, 540, 580, 575, 620, 660, 700, 740, 735, 780, 820, 860, 900]))
    }

    @Test func pomijaZwykłeZachowanie() {
        #expect(!isLeak((0..<13).map { 500 + $0 * 10 }))
        #expect(!isLeak((0..<13).map { 4_000 + $0 * 40 }))
        #expect(!isLeak([200, 900] + Array(repeating: 900, count: 11)))
        #expect(!isLeak([200, 300, 400, 500, 600, 700, 800, 801, 802, 803, 804, 805, 806]))
        #expect(!isLeak([300, 600, 900, 400, 700, 1_000, 500, 800, 1_100, 600, 900, 1_200, 900]))
        #expect(!isLeak((0..<12).map { 500 + $0 * 40 }))
    }

    @Test func zgłaszaPoDwóchGodzinachIZapominaPoZwolnieniuPamięci() {
        var detector = LeakDetector()
        var first: Int?
        for minute in 0...180 {
            let leaks = detector.add([key: (500 + UInt64(minute) * 4) * mb], at: Double(minute) * 60)
            if first == nil, let leak = leaks[key] {
                first = minute
                #expect(leak.minutes == 130)
                #expect(leak.grown == 520 * mb)
            }
        }
        #expect(first == 130)
        #expect(detector.add([key: 510 * mb], at: 181 * 60).isEmpty)
        #expect(detector.add([:], at: 182 * 60).isEmpty)
    }

    @Test func krótkiSkokNieZmieniaWyniku() {
        var detector = LeakDetector()
        var found = false
        for minute in 0...300 {
            let megabytes: UInt64 = minute % 10 == 5 ? 5_000 : 500
            if !detector.add([key: megabytes * mb], at: Double(minute) * 60).isEmpty { found = true }
        }
        #expect(!found)
    }
}
