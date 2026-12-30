import Foundation

struct Release: Equatable {
    let version: String
    let file: URL
    let checksum: String

    init?(json: Data) {
        guard let answer = try? JSONDecoder().decode(Answer.self, from: json),
              let asset = answer.assets.first(where: { $0.name.hasSuffix(".dmg") }),
              asset.browser_download_url.scheme == "https",
              let digest = asset.digest, digest.hasPrefix("sha256:")
        else { return nil }
        version = answer.tag_name.hasPrefix("v") ? String(answer.tag_name.dropFirst()) : answer.tag_name
        guard Self.numbers(version) != nil else { return nil }
        file = asset.browser_download_url
        checksum = String(digest.dropFirst("sha256:".count))
    }

    func isNewer(than other: String) -> Bool {
        guard var new = Self.numbers(version), var old = Self.numbers(other) else { return false }
        while new.count < old.count { new.append(0) }
        while old.count < new.count { old.append(0) }
        return old.lexicographicallyPrecedes(new)
    }

    private static func numbers(_ version: String) -> [Int]? {
        let parts = version.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
        return parts.contains(nil) ? nil : parts.compactMap { $0 }
    }

    private struct Answer: Decodable {
        let tag_name: String
        let assets: [Asset]
    }

    private struct Asset: Decodable {
        let name: String
        let digest: String?
        let browser_download_url: URL
    }
}
