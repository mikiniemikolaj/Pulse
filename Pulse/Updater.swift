import AppKit
import Observation

@MainActor @Observable
final class Updater {
    static let page = URL(string: "https://github.com/mikiniemikolaj/Pulse/releases/latest")!
    private static let source = URL(string: "https://api.github.com/repos/mikiniemikolaj/Pulse/releases/latest")!

    let current = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    private(set) var available: Release?
    private(set) var isInstalling = false
    private(set) var failure: InstallError?

    @ObservationIgnored private var lastCheck: ContinuousClock.Instant?

    func start() {
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            while let self {
                let succeeded = await check()
                try? await Task.sleep(for: succeeded ? .seconds(6 * 3_600) : .seconds(900), tolerance: .seconds(60))
            }
        }
    }

    func checkIfStale() {
        if let lastCheck, ContinuousClock.now - lastCheck < .seconds(900) { return }
        Task { await check() }
    }

    @discardableResult
    private func check() async -> Bool {
        guard !isInstalling else { return true }
        lastCheck = .now
        var request = URLRequest(url: Self.source, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200, !isInstalling
        else { return false }
        let release = Release(json: data).flatMap { $0.isNewer(than: current) ? $0 : nil }
        if release != available {
            available = release
            failure = nil
        }
        return true
    }

    func install() {
        guard let release = available, !isInstalling else { return }
        isInstalling = true
        failure = nil
        Task {
            do {
                try await Installer.install(release, over: Bundle.main.bundleURL)
                try relaunch()
            } catch {
                failure = error as? InstallError ?? .replace
                isInstalling = false
            }
        }
    }

    private func relaunch() throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = [
            "-c", "while kill -0 \"$0\" 2>/dev/null; do sleep 0.2; done; exec /usr/bin/open \"$1\"",
            String(ProcessInfo.processInfo.processIdentifier), Bundle.main.bundlePath,
        ]
        try process.run()
        NSApp.terminate(nil)
    }
}
