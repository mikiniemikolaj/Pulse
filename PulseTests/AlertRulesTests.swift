import Foundation
import Testing

struct AlertRulesTests {
    private typealias Reading = AlertRules.Reading

    /// Podaje regułom odczyty i zwraca wysłane alerty jako „rodzaj@sekunda”.
    private func alerts(_ steps: [(second: Int, reading: Reading)]) -> [String] {
        var rules = AlertRules()
        return steps.flatMap { step in
            rules.check(step.reading, at: Date(timeIntervalSince1970: Double(step.second))).map { "\($0.rawValue)@\(step.second)" }
        }
    }

    private func every3(_ seconds: ClosedRange<Int>, _ reading: Reading) -> [(second: Int, reading: Reading)] {
        stride(from: seconds.lowerBound, through: seconds.upperBound, by: 3).map { ($0, reading) }
    }

    @Test func procesorPo30SekundachIRazNa10Minut() {
        #expect(alerts(every3(0...700, Reading(cpu: 95))) == ["cpu@30", "cpu@630"])
    }

    @Test func krótkiSkokProcesoraNieWysyłaAlertu() {
        #expect(alerts(every3(0...27, Reading(cpu: 95)) + every3(30...60, Reading(cpu: 20))).isEmpty)
    }

    @Test func spadekZaczynaOdliczanieOdNowa() {
        let steps = every3(0...27, Reading(cpu: 95)) + [(30, Reading(cpu: 50))] + every3(33...60, Reading(cpu: 95))
        #expect(alerts(steps).isEmpty)
    }

    @Test func uśpienieZaczynaOdliczanieOdNowa() {
        #expect(alerts(every3(0...27, Reading(cpu: 95)) + every3(3600...3627, Reading(cpu: 95))).isEmpty)
    }

    @Test func krytycznaPamięćPo10Sekundach() {
        #expect(alerts(every3(0...60, Reading(memoryIsCritical: true))) == ["memory@12"])
    }

    @Test func dyskWracaDopieroPoZwolnieniuMiejsca() {
        let available: [UInt64] = [30, 24, 25, 24, 31, 20]
        let steps = available.enumerated().map { (second: $0.offset, reading: Reading(disk: ($0.element, 245))) }
        #expect(alerts(steps) == ["disk@1", "disk@5"])
    }

    @Test func bateriaRazNaRozładowanie() {
        let states: [(Int, Bool)] = [(21, false), (20, false), (19, false), (19, true), (19, false)]
        let steps = states.enumerated().map { (second: $0.offset, reading: Reading(battery: ($0.element.0, $0.element.1))) }
        #expect(alerts(steps) == ["battery@1", "battery@4"])
    }

    @Test func bateriaNaZasilaczuNieWysyłaAlertu() {
        #expect(alerts([(0, Reading(battery: (10, true)))]).isEmpty)
    }
}
