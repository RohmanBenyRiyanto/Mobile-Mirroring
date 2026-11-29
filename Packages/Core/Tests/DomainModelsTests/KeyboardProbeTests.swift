import XCTest
@testable import DomainModels

final class KeyboardProbeTests: XCTestCase {
    func testKeyboardShown() {
        XCTAssertEqual(KeyboardProbe.isShown("      mInputShown=true\n"), true)
    }

    func testKeyboardHidden() {
        XCTAssertEqual(KeyboardProbe.isShown("      mInputShown=false\n"), false)
    }

    func testUnknownOutputIsNotAGuess() {
        XCTAssertNil(KeyboardProbe.isShown(""))
        XCTAssertNil(KeyboardProbe.isShown("Can't find service: input_method"))
        XCTAssertNil(KeyboardProbe.isShown("mInputShown=maybe"))
    }

    func testSettingDefaultsOnAndSurvivesARoundTrip() throws {
        var settings = MirrorSettings()
        XCTAssertTrue(settings.pauseKeymapForKeyboard)
        settings.pauseKeymapForKeyboard = false
        let decoded = try JSONDecoder().decode(MirrorSettings.self, from: JSONEncoder().encode(settings))
        XCTAssertFalse(decoded.pauseKeymapForKeyboard)
        let old = try JSONDecoder().decode(MirrorSettings.self, from: Data("{}".utf8))
        XCTAssertTrue(old.pauseKeymapForKeyboard)
    }
}
