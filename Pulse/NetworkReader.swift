import Darwin

struct NetworkUsage: Equatable {
    /// Bajty na sekundę.
    let download: Double
    let upload: Double
}

struct NetworkCounters {
    let received: UInt64
    let sent: UInt64
}

extension NetworkUsage {
    /// Liczy prędkość z liczników każdego interfejsu w dwóch chwilach.
    init(from previous: [String: NetworkCounters], to current: [String: NetworkCounters], seconds: Double) {
        var received: UInt64 = 0
        var sent: UInt64 = 0
        for (name, new) in current {
            // Nowy interfejs albo wyzerowany licznik liczymy dopiero od następnego odczytu.
            guard let old = previous[name], new.received >= old.received, new.sent >= old.sent else { continue }
            received += new.received - old.received
            sent += new.sent - old.sent
        }
        self.init(download: Double(received) / seconds, upload: Double(sent) / seconds)
    }
}

/// Liczy prędkość z liczników bajtów, które jądro prowadzi dla każdego interfejsu.
/// Bierze tylko interfejsy fizyczne (Wi-Fi, Ethernet, telefon po USB), bo ruch VPN i tak przez nie przechodzi.
final class NetworkReader {
    private var previous: [String: NetworkCounters] = [:]
    private var previousTime: ContinuousClock.Instant?

    /// Pierwszy odczyt zwraca nil, bo prędkość to różnica między dwoma odczytami.
    func read() -> NetworkUsage? {
        guard let current = counters() else { return nil }
        let now = ContinuousClock.now
        defer {
            previous = current
            previousTime = now
        }
        guard let previousTime else { return nil }
        let seconds = (now - previousTime) / .seconds(1)
        guard seconds > 0 else { return nil }
        return NetworkUsage(from: previous, to: current, seconds: seconds)
    }

    private func counters() -> [String: NetworkCounters]? {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return nil }
        defer { freeifaddrs(list) }

        var result: [String: NetworkCounters] = [:]
        var cursor = list
        while let entry = cursor?.pointee {
            cursor = entry.ifa_next
            guard entry.ifa_addr?.pointee.sa_family == UInt8(AF_LINK) else { continue }
            let name = String(cString: entry.ifa_name)
            guard name.hasPrefix("en") else { continue }

            // getifaddrs podaje liczniki 32-bitowe, które szybko się przepełniają. Te z sysctl są 64-bitowe.
            var mib: [Int32] = [CTL_NET, PF_LINK, NETLINK_GENERIC, IFMIB_IFDATA, Int32(if_nametoindex(name)), IFDATA_GENERAL]
            var data = ifmibdata()
            var size = MemoryLayout<ifmibdata>.size
            guard sysctl(&mib, u_int(mib.count), &data, &size, nil, 0) == 0 else { continue }
            result[name] = NetworkCounters(received: data.ifmd_data.ifi_ibytes, sent: data.ifmd_data.ifi_obytes)
        }
        return result
    }
}
