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
        XCTAssertEqual(fresh.scrollSpeed, 1)
        XCTAssertFalse(fresh.reverseScroll)
        XCTAssertEqual(fresh.scrollInGames, .ignore)
        XCTAssertEqual(fresh.keyHintsOpacity, 0.55, accuracy: 0.001)

        let old = try JSONDecoder().decode(MirrorSettings.self, from: Data(#"{"audioEnabled":true}"#.utf8))
        XCTAssertEqual(old.scrollSpeed, 1)
        XCTAssertEqual(old.scrollInGames, .ignore)

        let wild = try JSONDecoder().decode(MirrorSettings.self, from: Data(#"{"scrollSpeed":99,"keyHintsOpacity":-4,"scrollInGames":"nonsense"}"#.utf8))
        XCTAssertEqual(wild.scrollSpeed, MirrorSettings.scrollSpeedRange.upperBound)
        XCTAssertEqual(wild.keyHintsOpacity, 0)
        XCTAssertEqual(wild.scrollInGames, .ignore)
    }

    func testSettingsSurviveASaveAndLoad() throws {
        var settings = MirrorSettings()
        settings.scrollSpeed = 2
        settings.reverseScroll = true
        settings.scrollInGames = .zoom
        settings.keyHintsOpacity = 0.25
        let again = try JSONDecoder().decode(MirrorSettings.self, from: JSONEncoder().encode(settings))
        XCTAssertEqual(again, settings)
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
