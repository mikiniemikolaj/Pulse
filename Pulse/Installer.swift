import CryptoKit
import Foundation
import Security

enum InstallError: Error {
    case download, damaged, unsupported, replace
}

enum Installer {
    static func install(_ release: Release, over app: URL) async throws {
        let files = FileManager.default
        let folder = files.temporaryDirectory.appending(path: "Pulse-\(UUID().uuidString)")
        let volume = folder.appending(path: "volume")
        try files.createDirectory(at: volume, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: folder) }

        let image = folder.appending(path: "Pulse.dmg")
        try await download(release, to: image)

        guard run("/usr/bin/hdiutil", ["attach", image.path, "-nobrowse", "-readonly", "-noautoopen", "-mountpoint", volume.path])
        else { throw InstallError.damaged }
        defer { _ = run("/usr/bin/hdiutil", ["detach", volume.path, "-force"]) }

        let source = volume.appending(path: "Pulse.app")
        try verify(source, version: release.version, identifier: Bundle(url: app)?.bundleIdentifier)

        do {
            let staging = try files.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: app, create: true)
            defer { try? files.removeItem(at: staging) }
            let copy = staging.appending(path: app.lastPathComponent)
            try files.copyItem(at: source, to: copy)
            _ = try files.replaceItemAt(app, withItemAt: copy)
        } catch {
            throw InstallError.replace
        }
    }

    private static func download(_ release: Release, to image: URL) async throws {
        guard let (file, response) = try? await URLSession.shared.download(from: release.file),
              (response as? HTTPURLResponse)?.statusCode == 200
        else { throw InstallError.download }
        try FileManager.default.moveItem(at: file, to: image)
        guard checksum(of: try Data(contentsOf: image)) == release.checksum else { throw InstallError.damaged }
    }

    static func checksum(of data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func verify(_ app: URL, version: String, identifier: String?) throws {
        guard let bundle = Bundle(url: app), let identifier, bundle.bundleIdentifier == identifier,
              bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String == version
        else { throw InstallError.damaged }

        var code: SecStaticCode?
        let flags = SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSStrictValidate | kSecCSCheckNestedCode)
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code,
              SecStaticCodeCheckValidity(code, flags, nil) == errSecSuccess
        else { throw InstallError.damaged }

        let minimum = (bundle.object(forInfoDictionaryKey: "LSMinimumSystemVersion") as? String ?? "").split(separator: ".").map { Int($0) ?? 0 }
        let system = OperatingSystemVersion(
            majorVersion: minimum.first ?? 0, minorVersion: minimum.dropFirst().first ?? 0, patchVersion: minimum.dropFirst(2).first ?? 0
        )
        guard ProcessInfo.processInfo.isOperatingSystemAtLeast(system) else { throw InstallError.unsupported }
    }

    private static func run(_ path: String, _ arguments: [String]) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return false }
        process.waitUntilExit()
        return process.terminationStatus == 0
    }
}
