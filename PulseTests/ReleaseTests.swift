import Foundation
import Testing

struct ReleaseTests {
    private func release(tag: String = "v1.0.2", file: String = "Pulse-1.0.2.dmg", digest: String = "\"sha256:abc\"") -> Release? {
        Release(json: Data("""
        {"tag_name": "\(tag)", "assets": [
            {"name": "notatki.txt", "digest": null, "browser_download_url": "https://github.com/notatki.txt"},
            {"name": "\(file)", "digest": \(digest), "browser_download_url": "https://github.com/\(file)"}
        ]}
        """.utf8))
    }

    @Test func czytaWydanieZGitHuba() throws {
        let release = try #require(release())
        #expect(release.version == "1.0.2")
        #expect(release.checksum == "abc")
        #expect(release.file.absoluteString == "https://github.com/Pulse-1.0.2.dmg")
    }

    @Test func pomijaWydanieBezPlikuLubSumy() {
        #expect(release(file: "Pulse.zip") == nil)
        #expect(release(digest: "null") == nil)
        #expect(release(tag: "beta") == nil)
        #expect(Release(json: Data("{}".utf8)) == nil)
    }

    @Test(arguments: [
        ("1.0.1", true), ("1.0", true), ("0.9.9", true), ("1.0.2", false), ("1.0.2.0", false),
        ("1.0.10", false), ("1.1", false), ("2.0", false), ("", false),
    ])
    func porównujeWersje(installed: String, isNewer: Bool) throws {
        #expect(try #require(release()).isNewer(than: installed) == isNewer)
    }

    @Test func liczySumęKontrolną() {
        #expect(Installer.checksum(of: Data("abc".utf8)) == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    }
}
