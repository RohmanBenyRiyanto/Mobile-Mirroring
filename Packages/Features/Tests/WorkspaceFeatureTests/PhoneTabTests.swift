import DomainModels
import Networking
import Persistence
import TestSupport
import XCTest
@testable import WorkspaceFeature

final class PhoneTabTests: XCTestCase {
    func testMirroredPhonesFirstThenOfflineOnes() {
        let tabs = PhoneTab.tabs(
            mirrored: [("A", "Pixel", true), ("B", "", false)],
            devices: [AndroidDevice(serial: "A", state: .device, model: nil), AndroidDevice(serial: "C", state: .offline, model: "Galaxy_S"),
                      AndroidDevice(serial: "D", state: .device, model: "Other")],
            activeSerial: "B")
        XCTAssertEqual(tabs.map(\.id), ["A", "B", "C"])
        XCTAssertEqual(tabs[1].title, "B")
        XCTAssertTrue(tabs[1].isActive)
        XCTAssertTrue(tabs[0].isRecording)
        XCTAssertTrue(tabs[2].isOffline)
        XCTAssertEqual(tabs[2].title, "Galaxy S")
    }
}

final class ExampleKeymapTests: XCTestCase {
    func testEveryShippedKeymapLoadsAndValidates() throws {
        let folder = projectFile("Resources/DefaultKeymaps/.")
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).filter { $0.pathExtension == KeymapFile.fileExtension }
        XCTAssertFalse(files.isEmpty)
        let store = try ProfileStore<Keymap>(kind: "keymap", root: FileManager.default.temporaryDirectory.appendingPathComponent("examples-\(UUID().uuidString)"))
        for file in files {
            let profile = try store.inspect(Data(contentsOf: file))
            XCTAssertNoThrow(try profile.payload.validated(), file.lastPathComponent)
            XCTAssertFalse(profile.payload.elements.isEmpty)
        }
    }

    func testMagicChessKeysDoNotCollide() throws {
        let store = try ProfileStore<Keymap>(kind: "keymap", root: FileManager.default.temporaryDirectory.appendingPathComponent("mc-\(UUID().uuidString)"))
        let profile = try store.inspect(Data(contentsOf: projectFile("Resources/DefaultKeymaps/magic-chess-gogo.benzkeymap")))
        XCTAssertEqual(profile.payload.package, "com.mobilechess.gp")
        let keys: [UInt16] = profile.payload.elements.flatMap { $0.keys }
        XCTAssertEqual(keys.count, Set(keys).count)
        XCTAssertEqual(profile.payload.elements.count, 18)
        XCTAssertEqual(profile.payload.key(for: .buttonA), 23, "the controller buys the fifth card with A")
    }
}

final class DraftGameKeymapTests: XCTestCase {
    private static let ids = ["mobile-legends", "honor-of-kings", "pubg-mobile", "free-fire", "free-fire-max", "cod-mobile", "efootball", "genshin-impact"]

    func testEveryDraftHasAGamePackageUniqueKeysAndSaysItIsADraft() throws {
        let store = try ProfileStore<Keymap>(kind: "keymap", root: FileManager.default.temporaryDirectory.appendingPathComponent("drafts-\(UUID().uuidString)"))
        var packages = Set<String>()
        for id in Self.ids {
            let profile = try store.inspect(Data(contentsOf: projectFile("Resources/DefaultKeymaps/\(id).benzkeymap")))
            let keymap = try profile.payload.validated()
            let package = try XCTUnwrap(keymap.package, id)
            XCTAssertTrue(packages.insert(package).inserted, "\(id) shares a package with another keymap")
            XCTAssertTrue(profile.name.hasSuffix("(draft)"), "\(id) must say it is not measured")
            let keys = keymap.elements.flatMap { $0.keys }
            XCTAssertEqual(keys.count, Set(keys).count, "\(id) uses a key twice")
            XCTAssertTrue(keymap.elements.allSatisfy { (0...1).contains($0.position.x) && (0...1).contains($0.position.y) }, id)
        }
    }

    func testMobasMoveWithWASDAndAimSkillsWithTheMouse() throws {
        let store = try ProfileStore<Keymap>(kind: "keymap", root: FileManager.default.temporaryDirectory.appendingPathComponent("moba-\(UUID().uuidString)"))
        for id in ["mobile-legends", "honor-of-kings"] {
            let keymap = try store.inspect(Data(contentsOf: projectFile("Resources/DefaultKeymaps/\(id).benzkeymap"))).payload
            XCTAssertEqual(keymap.elements.filter { if case .joystick = $0.action { return true } else { return false } }.count, 1, id)
            XCTAssertEqual(keymap.elements.filter { if case .skillShot = $0.action { return true } else { return false } }.count, 3, id)
        }
    }
}

@MainActor
final class BundledKeymapSeedTests: XCTestCase {
    func testSeededOnceAndNeverRestoredAfterDeletion() throws {
        let store = try ProfileStore<Keymap>(kind: "keymap", root: FileManager.default.temporaryDirectory.appendingPathComponent("seed-\(UUID().uuidString)"))
        let folder = projectFile("Resources/DefaultKeymaps/.")
        let defaults = isolatedDefaults()
        AppModel.seedBundledKeymaps(into: store, defaults: defaults, folder: folder)
        XCTAssertTrue(store.contains(id: "magic-chess-gogo"))

        try store.delete(id: "magic-chess-gogo")
        AppModel.seedBundledKeymaps(into: store, defaults: defaults, folder: folder)
        XCTAssertFalse(store.contains(id: "magic-chess-gogo"), "a deleted keymap stays deleted")
    }
}
