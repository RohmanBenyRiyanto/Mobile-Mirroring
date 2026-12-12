import DomainModels
import XCTest
@testable import Networking

final class AppUpdateTests: XCTestCase {
    private let digestText = String(repeating: "a", count: 64)

    private func entry(_ tag: String, prerelease: Bool = true, draft: Bool = false, url: String? = nil, digest: String? = nil) -> String {
        let link = url ?? AppRelease.downloadPrefix + "\(tag)/Benz.dmg"
        return #"{"tag_name":"\#(tag)","draft":\#(draft),"prerelease":\#(prerelease),"assets":[{"name":"Benz.dmg","browser_download_url":"\#(link)","digest":"\#(digest ?? "sha256:" + digestText)"}]}"#
    }

    private func newest(_ entries: [String], channel: String? = "beta 2", build: String = "2") throws -> String? {
        let current = try XCTUnwrap(ReleaseVersion(short: "0.1.0", channel: channel, build: build))
        return try AppRelease.newest(in: Data("[\(entries.joined(separator: ","))]".utf8), than: current)?.version.title
    }

    func testPicksTheHighestNewerRelease() throws {
        XCTAssertEqual(try newest([entry("v0.1.0-beta.3"), entry("v0.1.0-beta.10"), entry("v0.1.0-beta.2")]), "0.1.0 beta 10")
        XCTAssertEqual(try newest([entry("v0.1.0-beta.3"), entry("v0.1.0", prerelease: false)]), "0.1.0")
        XCTAssertNil(try newest([entry("v0.1.0-beta.2"), entry("v0.1.0-beta.1")]))
    }

    func testABuildNumberInTheTagCounts() throws {
        XCTAssertEqual(try newest([entry("v0.1.0-beta.2.3")]), "0.1.0 beta 2 (3)")
        XCTAssertNil(try newest([entry("v0.1.0-beta.2.2")]))
    }

    func testAStableAppIsNotOfferedABeta() throws {
        XCTAssertNil(try newest([entry("v0.2.0-beta.1")], channel: nil))
        XCTAssertEqual(try newest([entry("v0.2.0", prerelease: false)], channel: nil), "0.2.0")
    }

    func testDraftsForeignLinksAndMissingChecksumsAreSkipped() throws {
        XCTAssertNil(try newest([entry("v0.1.0-beta.3", draft: true)]))
        XCTAssertNil(try newest([entry("v0.1.0-beta.3", url: "https://example.com/Benz.dmg")]))
        XCTAssertNil(try newest([entry("v0.1.0-beta.3", digest: "md5:abc")]))
        XCTAssertNil(try newest([entry("nightly")]))
    }

    func testAFileWithTheWrongChecksumIsDeletedAndAGoodOneIsQuarantined() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = try XCTUnwrap(URL(string: AppRelease.downloadPrefix + "v1/Benz.dmg"))
        var release = AppRelease(version: ReleaseVersion(numbers: [1]), fileName: "Benz.dmg", downloadURL: url, sha256: digestText)

        let bad = folder.appendingPathComponent("bad")
        try Data("abc".utf8).write(to: bad)
        XCTAssertThrowsError(try UpdateClient.keep(bad, as: release, in: folder)) { XCTAssertEqual($0 as? UpdateError, .checksumMismatch) }
        XCTAssertFalse(FileManager.default.fileExists(atPath: bad.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appendingPathComponent("Benz.dmg").path))

        release.sha256 = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        for expected in ["Benz.dmg", "Benz-2.dmg"] {
            let good = folder.appendingPathComponent("good")
            try Data("abc".utf8).write(to: good)
            let saved = try UpdateClient.keep(good, as: release, in: folder)
            XCTAssertEqual(saved.lastPathComponent, expected)
            XCTAssertNotNil(try saved.resourceValues(forKeys: [.quarantinePropertiesKey]).quarantineProperties)
        }
    }
}
