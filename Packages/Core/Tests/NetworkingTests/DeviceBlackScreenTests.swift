import XCTest
@testable import Networking
@testable import Media
@testable import DomainModels

final class DeviceBlackScreenTests: XCTestCase {
    private final class Readings: @unchecked Sendable {
        private let lock = NSLock()
        private var values: [(seconds: Double, black: Bool)] = []
        let start = Date()
        func add(_ black: Bool) { lock.withLock { values.append((Date().timeIntervalSince(start), black)) } }
        var all: [(seconds: Double, black: Bool)] { lock.withLock { values } }
    }

    private final class Summaries: @unchecked Sendable {
        private let lock = NSLock()
        private var lines: [String] = []
        func add(_ line: String) { lock.withLock { lines.append(line) } }
        var all: [String] { lock.withLock { lines } }
    }

    func testTheLiveScreenIsReadAsBlackOrNot() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let serial = env["BENZMIRROR_TEST_SERIAL"] else { throw XCTSkip("Set BENZMIRROR_TEST_SERIAL to run against a real phone") }
        var settings = MirrorSettings()
        settings.audioEnabled = false
        settings.showTouches = false
        settings.stayAwake = false
        let session = ScrcpySession(adb: try XCTUnwrap(ADB.locate()), serial: serial, settings: settings)
        let readings = Readings()
        session.decoder.setBlackFrameHandler { readings.add($0) }
        let summaries = Summaries()
        let probe = BlackFrameProbe()
        session.decoder.setFrameTap { sample, isKey in
            guard isKey, let summary = probe.lumaSummary(sample) else { return }
            summaries.add(String(format: "%.1fs:min%d/max%d/avg%.0f/bright%.1f%%", Date().timeIntervalSince(readings.start), summary.lowest, summary.highest, summary.average, summary.brightShare * 100))
        }
        try await Task.detached { try session.start() }.value
        defer { session.stop() }
        try await Task.sleep(for: .seconds(Double(env["BENZMIRROR_TEST_SECONDS"] ?? "") ?? 10))

        let all = readings.all
        let line = all.map { String(format: "%.1fs:%@", $0.seconds, $0.black ? "BLACK" : "picture") }.joined(separator: " ")
        print("DEVICE>> key frames (luma over the grid): \(summaries.all.joined(separator: " "))")
        print("DEVICE>> black readings (\(all.count)): \(line)")
        XCTAssertFalse(all.isEmpty, "the phone sent no key frame to read")
        if let expected = env["BENZMIRROR_EXPECT_BLACK"] {
            XCTAssertTrue(all.suffix(3).allSatisfy { $0.black == (expected == "1") }, "the last readings should all be \(expected == "1" ? "black" : "a picture"): \(line)")
        }
    }
}
