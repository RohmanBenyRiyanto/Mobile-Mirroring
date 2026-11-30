import AppKit
import Combine
import XCTest
@testable import WorkspaceFeature

@MainActor
final class CommandsRefresherTests: XCTestCase {
    private func makeModel() -> AppModel {
        AppModel(keymapRoot: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), defaults: isolatedDefaults())
    }

    func testMenuStaysStillWhileItIsOpenAndRefreshesOnceAfterwards() {
        let model = makeModel()
        let refresher = CommandsRefresher(model: model)
        var refreshes = 0
        let subscription = refresher.objectWillChange.sink { refreshes += 1 }
        defer { subscription.cancel() }

        model.objectWillChange.send()
        XCTAssertEqual(refreshes, 1, "a change outside a menu refreshes the commands")

        NotificationCenter.default.post(name: NSMenu.didBeginTrackingNotification, object: nil)
        model.objectWillChange.send()
        model.objectWillChange.send()
        XCTAssertEqual(refreshes, 1, "rebuilding an open menu would close its submenu")

        NotificationCenter.default.post(name: NSMenu.didEndTrackingNotification, object: nil)
        XCTAssertEqual(refreshes, 2, "the changes made while the menu was open show up once it closes")

        NotificationCenter.default.post(name: NSMenu.didEndTrackingNotification, object: nil)
        XCTAssertEqual(refreshes, 2)
    }
}
