import Testing

@MainActor @Suite(.serialized)
struct FormatTests {
    /// Ustawia język na czas testu.
    private func with(_ language: Language, _ test: () -> Void) {
        let previous = Settings.shared.language
        Settings.shared.language = language
        test()
        Settings.shared.language = previous
    }

    @Test func liczbyPoPolsku() {
        with(.polish) {
            #expect(Format.memory(12_884_901_888) == "12,00 GB")
            #expect(Format.disk(35_400_000_000) == "35,4 GB")
            #expect(Format.speed(1_900) == "1,9 KB/s")
            #expect(Format.speed(2_300_000) == "2,3 MB/s")
        }
    }

    @Test func liczbyPoAngielsku() {
        with(.english) {
            #expect(Format.memory(12_884_901_888) == "12.00 GB")
            #expect(tr("Dysk", "Disk") == "Disk")
        }
    }

    @Test func pamięćProcesuPrzechodziNaGB() {
        with(.polish) {
            #expect(Format.processMemory(558_891_008) == "533 MB")
            #expect(Format.processMemory(1_610_612_736) == "1,50 GB")
        }
    }

    @Test func brakOdczytuToKreska() {
        #expect(Format.percent(nil) == "—")
        #expect(Format.memory(nil) == "—")
        #expect(Format.percent(49.6) == "50%")
    }
}
