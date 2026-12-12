import DomainModels
import XCTest
@testable import WorkspaceFeature

@MainActor
final class AppUpdaterTests: XCTestCase {
    private struct Offline: Error {}

    private func updater(releases: String?) -> AppUpdater {
        AppUpdater(current: ReleaseVersion(numbers: [0, 1, 0], beta: 2, build: 2),
                   fetch: {
                       guard let releases else { throw Offline() }
                       return Data(releases.utf8)
                   },
                   save: { _ in throw Offline() })
    }

    private var newer: String {
        #"[{"tag_name":"v0.1.0-beta.3","draft":false,"prerelease":true,"assets":[{"name":"Benz.dmg","browser_download_url":"\#(AppRelease.downloadPrefix)v0.1.0-beta.3/Benz.dmg","digest":"sha256:\#(String(repeating: "a", count: 64))"}]}]"#
    }

    func testTheLaunchCheckAnnouncesAnUpdateOnlyOnce() async {
        let updater = updater(releases: newer)
        var found: [String] = []
        updater.onFound = { found.append($0.version.title) }
        await updater.checkOnLaunch()
        await updater.checkOnLaunch()
        XCTAssertEqual(found, ["0.1.0 beta 3"])
    }

    func testBeingOfflineIsSilentOnLaunchAndReportedWhenAsked() async {
        let updater = updater(releases: nil)
        await updater.checkOnLaunch()
        XCTAssertEqual(updater.state, .idle)
        await updater.check()
        guard case .failed(_, nil) = updater.state else { return XCTFail("\(updater.state)") }
    }

    func testAFailedDownloadKeepsTheReleaseSoItCanBeRetried() async throws {
        let updater = updater(releases: newer)
        await updater.check()
        guard case let .available(release) = updater.state else { return XCTFail("\(updater.state)") }
        await updater.download(release)
        guard case .failed(_, release?) = updater.state else { return XCTFail("\(updater.state)") }
    }
}
