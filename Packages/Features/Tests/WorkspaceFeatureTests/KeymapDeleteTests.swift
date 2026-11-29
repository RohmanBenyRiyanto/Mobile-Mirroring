import DomainModels
import Persistence
import XCTest
@testable import KeymapFeature
@testable import WorkspaceFeature

@MainActor
final class KeymapDeleteTests: XCTestCase {
    private var root: URL!
    private let victim = "test.delete.\(UUID().uuidString.lowercased())"

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
        let trash = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash")
        for url in (try? FileManager.default.contentsOfDirectory(at: trash, includingPropertiesForKeys: nil)) ?? [] where url.lastPathComponent.hasPrefix(victim) {
            try? FileManager.default.removeItem(at: url)
        }
    }

    private func makeModel(answer: Bool) throws -> (AppModel, ProfileStore<Keymap>) {
        let store = try ProfileStore<Keymap>(kind: "keymap", root: root)
        _ = try store.save(Profile(id: victim, name: "Delete Me", payload: Keymap(elements: [])))
        _ = try store.save(Profile(id: "test.keep.me", name: "Keep Me", payload: Keymap(elements: [])))
        let model = AppModel(keymapRoot: root, defaults: isolatedDefaults())
        model.refreshKeymaps()
        model.confirmDeleteKeymap = { _ in answer }
        return (model, store)
    }

    func testDecliningTheConfirmationDeletesNothing() throws {
        let (model, store) = try makeModel(answer: false)
        model.deleteKeymapProfile(id: victim)
        XCTAssertTrue(store.contains(id: victim))
        XCTAssertTrue(model.keymapProfiles.contains { $0.id == victim })
    }

    func testConfirmingMovesOnlyThatProfileToTheTrashAndRefreshesTheList() throws {
        let (model, store) = try makeModel(answer: true)
        model.deleteKeymapProfile(id: victim)
        XCTAssertFalse(store.contains(id: victim))
        XCTAssertTrue(store.contains(id: "test.keep.me"))
        XCTAssertFalse(model.keymapProfiles.contains { $0.id == victim })
        XCTAssertTrue(model.keymapProfiles.contains { $0.id == "test.keep.me" })
        XCTAssertEqual(model.notice, "Moved “Delete Me” to the Trash")
    }

    func testAskedNameIsTheProfilesName() throws {
        let (model, _) = try makeModel(answer: false)
        var asked: String?
        model.confirmDeleteKeymap = { asked = $0; return false }
        model.deleteKeymapProfile(id: "test.keep.me")
        XCTAssertEqual(asked, "Keep Me")
    }

    func testUnknownProfileIsIgnoredWithoutAsking() throws {
        let (model, _) = try makeModel(answer: true)
        var asked = false
        model.confirmDeleteKeymap = { _ in asked = true; return true }
        model.deleteKeymapProfile(id: "no.such.profile")
        XCTAssertFalse(asked)
    }
}
