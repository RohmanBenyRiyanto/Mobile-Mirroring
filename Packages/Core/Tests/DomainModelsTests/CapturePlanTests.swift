import XCTest
@testable import DomainModels

final class CapturePlanTests: XCTestCase {
    private struct Boom: Error {}

    private func run(kind: PhoneCapturePlan.Kind = .screenshot,
                     pushFails: Set<String> = [],
                     listedIn: Set<String> = [],
                     log: inout [String]) -> PhoneCapturePlan.Outcome {
        var events: [String] = []
        let outcome = PhoneCapturePlan.save(
            name: "a.png", kind: kind, pollAttempts: 3,
            makeFolder: { events.append("mkdir \($0)") },
            push: { folder in
                events.append("push \(folder)")
                if pushFails.contains(folder) { throw Boom() }
            },
            scan: { events.append("scan \($0)") },
            isListed: { listedIn.contains($0) },
            remove: { events.append("remove \($0)") },
            pause: { events.append("pause") })
        log = events
        return outcome
    }

    func testDestinationFlags() {
        XCTAssertTrue(CaptureDestination.mac.savesToMac)
        XCTAssertFalse(CaptureDestination.mac.savesToPhone)
        XCTAssertTrue(CaptureDestination.phone.savesToPhone)
        XCTAssertFalse(CaptureDestination.phone.savesToMac)
        XCTAssertTrue(CaptureDestination.both.savesToMac && CaptureDestination.both.savesToPhone)
    }

    func testSavesInThePrimaryFolderWhenTheSystemListsIt() {
        var log: [String] = []
        let outcome = run(listedIn: [PhoneCapturePlan.screenshotFolder], log: &log)
        XCTAssertEqual(outcome, .saved(folder: "/sdcard/Pictures/Benz Mirror"))
        XCTAssertFalse(log.contains { $0.contains("Download") })
    }

    func testRecordingsUseMovies() {
        var log: [String] = []
        let outcome = run(kind: .recording, listedIn: [PhoneCapturePlan.recordingFolder], log: &log)
        XCTAssertEqual(outcome, .saved(folder: "/sdcard/Movies/Benz Mirror"))
    }

    func testFallsBackToDownloadWhenThePushFails() {
        var log: [String] = []
        let outcome = run(pushFails: [PhoneCapturePlan.screenshotFolder], listedIn: [PhoneCapturePlan.fallbackFolder], log: &log)
        XCTAssertEqual(outcome, .savedInFallback(folder: "/sdcard/Download/Benz Mirror"))
    }

    func testFallsBackAndCleansUpWhenThePrimaryFileIsNeverListed() {
        var log: [String] = []
        let outcome = run(listedIn: [PhoneCapturePlan.fallbackFolder], log: &log)
        XCTAssertEqual(outcome, .savedInFallback(folder: "/sdcard/Download/Benz Mirror"))
        XCTAssertTrue(log.contains("remove /sdcard/Pictures/Benz Mirror/a.png"))
        XCTAssertEqual(log.filter { $0 == "pause" }.count, 2)
    }

    func testFallbackCountsAsSavedEvenIfNotListed() {
        var log: [String] = []
        let outcome = run(listedIn: [], log: &log)
        XCTAssertEqual(outcome, .savedInFallback(folder: "/sdcard/Download/Benz Mirror"))
    }

    func testFailsOnlyWhenBothPushesFail() {
        var log: [String] = []
        let outcome = run(pushFails: [PhoneCapturePlan.screenshotFolder, PhoneCapturePlan.fallbackFolder], log: &log)
        XCTAssertEqual(outcome, .failed)
        XCTAssertFalse(log.contains { $0.hasPrefix("remove") })
    }

    func testListingQueryIsQuotedAndPathsAreRelative() {
        let command = PhoneCapturePlan.listedCommand(folder: PhoneCapturePlan.screenshotFolder, name: "it's.png")
        XCTAssertTrue(command.contains("content://media/external/file"))
        XCTAssertTrue(command.contains("Pictures/Benz Mirror/"))
        XCTAssertFalse(command.contains("/sdcard/"))
        XCTAssertTrue(command.contains(PhoneTransfer.shellQuoted("_display_name='it''s.png'").dropFirst().dropLast()))
        XCTAssertEqual(PhoneCapturePlan.relativePath(ofFolder: PhoneCapturePlan.fallbackFolder), "Download/Benz Mirror/")
    }

    func testListedParsing() {
        XCTAssertTrue(PhoneCapturePlan.isListed(queryOutput: "Row: 0 _id=1000037150\n"))
        XCTAssertFalse(PhoneCapturePlan.isListed(queryOutput: "No result found.\n"))
        XCTAssertFalse(PhoneCapturePlan.isListed(queryOutput: ""))
    }

    func testFileNamesAreSanitized() {
        XCTAssertEqual(PhoneCapturePlan.sanitizedFileName("Screen/..shot*.png"), "Screen_..shot_.png")
        XCTAssertEqual(PhoneCapturePlan.sanitizedFileName("..."), "capture")
    }

    func testSettingsMigrateAndClamp() throws {
        let old = try JSONDecoder().decode(MirrorSettings.self, from: Data("{}".utf8))
        XCTAssertEqual(old.captureDestination, .mac)
        XCTAssertEqual(old.screenshotFormat, .png)
        XCTAssertTrue(old.previewScreenshots)
        XCTAssertEqual(old.screenshotClipboard, .none)
        let odd = try JSONDecoder().decode(MirrorSettings.self, from: Data(#"{"captureDestination":"nope","screenshotJPEGQuality":9}"#.utf8))
        XCTAssertEqual(odd.captureDestination, .mac)
        XCTAssertEqual(odd.screenshotJPEGQuality, 1)
        var set = MirrorSettings()
        set.captureDestination = .both
        set.screenshotFormat = .jpeg
        let again = try JSONDecoder().decode(MirrorSettings.self, from: JSONEncoder().encode(set))
        XCTAssertEqual(again.captureDestination, .both)
        XCTAssertEqual(again.screenshotFormat, .jpeg)
    }

    func testCopyButtonCopiesToMacAndPhoneByDefault() throws {
        XCTAssertEqual(MirrorSettings().copyTarget, .both)
        let old = try JSONDecoder().decode(MirrorSettings.self, from: Data("{}".utf8))
        XCTAssertEqual(old.copyTarget, .both)
        XCTAssertTrue(CopyTarget.both.copiesToMac && CopyTarget.both.copiesToPhone)
        XCTAssertTrue(CopyTarget.mac.copiesToMac && !CopyTarget.mac.copiesToPhone)
        XCTAssertTrue(!CopyTarget.phone.copiesToMac && CopyTarget.phone.copiesToPhone)
        var set = MirrorSettings()
        set.copyTarget = .phone
        XCTAssertEqual(try JSONDecoder().decode(MirrorSettings.self, from: JSONEncoder().encode(set)).copyTarget, .phone)
    }
}
