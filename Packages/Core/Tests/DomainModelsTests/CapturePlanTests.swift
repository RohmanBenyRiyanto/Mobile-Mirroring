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

final class StreamBenchmarkTests: XCTestCase {
    private func sample(_ index: Int, arrivalMillis: Double, captureMillis: Double, bytes: Int = 10_000, key: Bool = false, config: Bool = false) -> VideoPacketSample {
        VideoPacketSample(headerArrivedNanos: UInt64(arrivalMillis * 1e6), completeNanos: UInt64(arrivalMillis * 1e6),
                          presentationMicros: Int64(captureMillis * 1000), bytes: bytes, isKeyFrame: key, isConfig: config)
    }

    func testSteadyStreamReportsItsFrameRateAndNoExcessDelay() throws {
        let samples = (0..<600).map { sample($0, arrivalMillis: Double($0) * 10 + 5, captureMillis: Double($0) * 10) }
        let summary = try XCTUnwrap(StreamBenchmark.summarize(samples, warmupSeconds: 1))
        XCTAssertEqual(summary.framesPerSecond, 100, accuracy: 0.5)
        XCTAssertEqual(summary.arrivalGapMillis.median, 10, accuracy: 0.001)
        XCTAssertEqual(summary.excessDelayMillis.max, 0, accuracy: 0.001)
        XCTAssertEqual(summary.slowFrames, 0)
        XCTAssertEqual(summary.megabitsPerSecond, 8, accuracy: 0.1)
    }

    func testAStallShowsAsALateFrameAndAsSlowGaps() throws {
        var samples = (0..<400).map { sample($0, arrivalMillis: Double($0) * 10, captureMillis: Double($0) * 10) }
        samples += (400..<600).map { sample($0, arrivalMillis: Double($0) * 10 + 80, captureMillis: Double($0) * 10) }
        let summary = try XCTUnwrap(StreamBenchmark.summarize(samples, warmupSeconds: 1))
        XCTAssertEqual(summary.excessDelayMillis.max, 80, accuracy: 0.001)
        XCTAssertEqual(summary.arrivalGapMillis.max, 90, accuracy: 0.001)
        XCTAssertEqual(summary.slowFrames, 1)
    }

    func testConfigPacketsAndTheWarmupAreIgnoredAndTooFewFramesGiveNothing() {
        let config = sample(0, arrivalMillis: 0, captureMillis: 0, bytes: 40, config: true)
        let frames = (1..<50).map { sample($0, arrivalMillis: Double($0) * 10, captureMillis: Double($0) * 10) }
        XCTAssertNil(StreamBenchmark.summarize([config] + frames, warmupSeconds: 5))
        XCTAssertNil(StreamBenchmark.summarize([config], warmupSeconds: 0))
    }

    func testPercentilesInterpolate() {
        XCTAssertEqual(StreamBenchmark.percentile([1, 2, 3, 4, 5], 0.5), 3)
        XCTAssertEqual(StreamBenchmark.percentile([0, 10], 0.95), 9.5, accuracy: 0.0001)
        XCTAssertEqual(StreamBenchmark.percentile([], 0.5), 0)
    }

    func testOnlyPlainEncoderOptionsReachTheServer() {
        var settings = MirrorSettings()
        settings.encoderOptions = ["priority:int=0", "vendor.qti-ext-enc-low-latency.enable:int=1", "bad option;rm -rf /", "x=$(id)", "=1", "k:weird=1"]
        let options = settings.serverArguments(scid: 1).first { $0.hasPrefix("video_codec_options=") } ?? ""
        XCTAssertTrue(options.contains("priority:int=0"))
        XCTAssertTrue(options.contains("vendor.qti-ext-enc-low-latency.enable:int=1"))
        XCTAssertFalse(options.contains("rm"))
        XCTAssertFalse(options.contains("$("))
        XCTAssertFalse(options.contains("weird"))
        XCTAssertEqual(MirrorSettings().serverArguments(scid: 1).first { $0.hasPrefix("video_codec_options=") }, "video_codec_options=i-frame-interval:int=10")
    }
}
