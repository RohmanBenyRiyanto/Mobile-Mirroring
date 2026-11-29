import XCTest
import DomainModels
import FeatureTestSupport
import KeymapFeature
@testable import WorkspaceFeature

@MainActor
final class GameModeTests: XCTestCase {
    private func controller() -> KeymapController {
        KeymapController(send: { _ in }, cursor: FakeCursorCapture())
    }

    private func loadedController() throws -> KeymapController {
        let controller = controller()
        let keymap = try Keymap(elements: [KeymapElement(label: "", position: NormalizedPoint(x: 0.5, y: 0.5), action: .button(key: 12, mode: .tap))]).validated()
        controller.load(keymap, profile: nil)
        return controller
    }

    func testEditingTurnsTheKeymapOffAndBackOnWhenItWasOn() throws {
        let controller = try loadedController()
        controller.isEnabled = true
        controller.isEditing = true
        XCTAssertFalse(controller.isEnabled)
        controller.isEditing = false
        XCTAssertTrue(controller.isEnabled, "playing continues right after the editor closes")
    }

    func testEditingDoesNotTurnAKeymapOnThatWasOff() throws {
        let controller = try loadedController()
        controller.isEditing = true
        controller.isEditing = false
        XCTAssertFalse(controller.isEnabled)
    }

    func testEditingTwiceInARowKeepsTheOriginalState() throws {
        let controller = try loadedController()
        controller.isEnabled = true
        controller.isEditing = true
        controller.isEditing = true
        controller.isEditing = false
        XCTAssertTrue(controller.isEnabled)
    }

    func testScrollAndKeyLabelSettingsHaveSafeDefaultsAndAreClamped() throws {
        let fresh = MirrorSettings()
        XCTAssertEqual(fresh.normalScroll, .normal)
        XCTAssertEqual(fresh.developerScroll, .developer)
        XCTAssertEqual(fresh.gamingScroll, .gaming)
        XCTAssertEqual(fresh.scrollInGames, .ignore)
        XCTAssertEqual(fresh.keyHintsOpacity, 0.55, accuracy: 0.001)

        let old = try JSONDecoder().decode(MirrorSettings.self, from: Data(#"{"audioEnabled":true}"#.utf8))
        XCTAssertEqual(old.normalScroll, .normal)
        XCTAssertEqual(old.scrollInGames, .ignore)

        let wild = try JSONDecoder().decode(MirrorSettings.self, from: Data(#"{"scrollSpeed":99,"keyHintsOpacity":-4,"scrollInGames":"nonsense"}"#.utf8))
        XCTAssertEqual(wild.normalScroll.speed, ScrollProfile.speedRange.upperBound)
        XCTAssertEqual(wild.developerScroll.speed, ScrollProfile.speedRange.upperBound)
        XCTAssertEqual(wild.gamingScroll, ScrollProfile(speed: 99, acceleration: 0))
        XCTAssertEqual(wild.keyHintsOpacity, 0)
        XCTAssertEqual(wild.scrollInGames, .ignore)
    }

    func testSettingsSurviveASaveAndLoad() throws {
        var settings = MirrorSettings()
        settings.normalScroll = ScrollProfile(speed: 2, acceleration: 0.3, reversed: true)
        settings.developerScroll.speed = 2.5
        settings.scrollInGames = .zoom
        settings.keyHintsOpacity = 0.25
        let again = try JSONDecoder().decode(MirrorSettings.self, from: JSONEncoder().encode(settings))
        XCTAssertEqual(again, settings)
    }

    func testAnOldSingleScrollSettingCarriesOverButDefaultsGetTheNewProfiles() throws {
        let custom = try JSONDecoder().decode(MirrorSettings.self, from: Data(#"{"scrollSpeed":2,"reverseScroll":true}"#.utf8))
        XCTAssertEqual(custom.normalScroll.speed, 2)
        XCTAssertTrue(custom.developerScroll.reversed)
        XCTAssertEqual(custom.gamingScroll, ScrollProfile(speed: 2, acceleration: 0, reversed: true))
        let untouched = try JSONDecoder().decode(MirrorSettings.self, from: Data(#"{"scrollSpeed":1}"#.utf8))
        XCTAssertEqual(untouched.normalScroll, .normal)
        XCTAssertEqual(untouched.gamingScroll, .gaming)
    }

    func testScrollProfilesSavedWithTheFirstDefaultsMoveToTheFasterOnes() throws {
        let saved = try JSONDecoder().decode(MirrorSettings.self, from: Data(#"{"normalScroll":{"speed":1.6,"acceleration":0.5,"reversed":false},"developerScroll":{"speed":1.8,"acceleration":0.6,"reversed":false}}"#.utf8))
        XCTAssertEqual(saved.normalScroll, .normal)
        XCTAssertEqual(saved.developerScroll, .developer)
        let tuned = try JSONDecoder().decode(MirrorSettings.self, from: Data(#"{"normalScroll":{"speed":1.2,"acceleration":0.1,"reversed":false}}"#.utf8))
        XCTAssertEqual(tuned.normalScroll.speed, 1.2)
    }

    func testTheWindowIsPutBackWhereItWasAfterAPhoneWindow() {
        let visible = CGRect(x: 0, y: 0, width: 1600, height: 1000)
        let old = CGRect(x: 600, y: 400, width: 300, height: 600)
        let grown = WindowPlacement.resizedAroundCenter(old, to: CGSize(width: 900, height: 450), in: visible)
        XCTAssertEqual(grown.midX, old.midX, accuracy: 1)
        XCTAssertTrue(visible.contains(grown))
    }

    func testSavedMirrorFramesComeBackPerOrientation() {
        let defaults = UserDefaults(suiteName: "game-mode-tests-\(UUID().uuidString)")!
        XCTAssertNil(WindowFrameStore.mirror(landscape: true, defaults: defaults))
        WindowFrameStore.saveMirror(CGRect(x: 10, y: 20, width: 900, height: 500), landscape: true, defaults: defaults)
        XCTAssertEqual(WindowFrameStore.mirror(landscape: true, defaults: defaults)?.width, 900)
        XCTAssertNil(WindowFrameStore.mirror(landscape: false, defaults: defaults))
        WindowFrameStore.saveMirror(CGRect(x: 0, y: 0, width: 5, height: 5), landscape: false, defaults: defaults)
        XCTAssertNil(WindowFrameStore.mirror(landscape: false, defaults: defaults), "a tiny frame is ignored")
    }
}
