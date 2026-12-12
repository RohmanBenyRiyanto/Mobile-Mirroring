import Components
import DomainModels
import SwiftUI
import TestSupport
import Theme
import XCTest
@testable import SettingsFeature
@testable import WorkspaceFeature

final class ShortcutCatalogTests: XCTestCase {
    func testNoTwoMenuItemsShareAShortcut() {
        let clashes = ShortcutCatalog.shared.conflicts()
        XCTAssertTrue(clashes.isEmpty, "shared: \(clashes.map { "\($0.key.display): \($0.value.map(\.title))" })")
    }

    func testShortcutsAreWrittenTheWayMacOSWritesThem() {
        XCTAssertEqual(KeyCombo("H", [.command, .shift]).display, "⇧⌘H")
        XCTAssertEqual(KeyCombo("Y", [.command, .option]).display, "⌥⌘Y")
        XCTAssertEqual(KeyCombo("Tab", [.control, .shift]).display, "⌃⇧Tab")
        XCTAssertEqual(KeyCombo("1", []).display, "1")
        XCTAssertEqual(KeyCombo("↩").display, "⌘↩")
    }

    func testMenuShortcutsMatchTheDesign() throws {
        func combo(_ id: String) throws -> String { try XCTUnwrap(ShortcutCatalog.shared.entries.first { $0.id == id }).combo.display }
        XCTAssertEqual(try combo("Mirror.Screenshot"), "⌘S")
        XCTAssertEqual(try combo("Mirror.Start Recording"), "⇧⌘R")
        XCTAssertEqual(try combo("Device.Home"), "⇧⌘H")
        XCTAssertEqual(try combo("View.Stream Mode"), "⇧⌘B")
        XCTAssertEqual(try combo("View.Statistics"), "⌘I")
        XCTAssertEqual(try combo("Device.Logcat"), "⇧⌘L")
        XCTAssertEqual(try combo("Device.UI Inspector"), "⌥⌘I")
        XCTAssertEqual(try combo("Keymap.Record Macro"), "7")
    }

    func testSearchFindsByNameShortcutAndMenu() {
        let catalog = ShortcutCatalog.shared
        XCTAssertEqual(catalog.filtered(by: "").count, catalog.entries.count)
        XCTAssertTrue(catalog.filtered(by: "screenshot").contains { $0.title == "Screenshot" })
        XCTAssertTrue(catalog.filtered(by: "⇧⌘b").contains { $0.title == "Stream Mode" })
        XCTAssertTrue(catalog.filtered(by: "keymap").allSatisfy { $0.menu == "Keymap" || $0.title.lowercased().contains("keymap") })
        XCTAssertTrue(catalog.filtered(by: "no such thing").isEmpty)
    }

    func testAConflictIsReportedForBothEntries() {
        let a = ShortcutCatalog.Entry(id: "a", title: "A", menu: "M", combo: KeyCombo("I"))
        let b = ShortcutCatalog.Entry(id: "b", title: "B", menu: "M", combo: KeyCombo("I"))
        XCTAssertEqual(ShortcutCatalog(entries: [a, b]).conflicts().first?.value.count, 2)
        XCTAssertEqual(ShortcutCatalog(entries: [a, b]).conflict(of: a), b)
        XCTAssertNil(ShortcutCatalog(entries: [a]).conflict(of: a))
    }

    func testEveryShortcutNameIsTranslated() throws {
        let data = try Data(contentsOf: projectFile("Resources/Localizable.xcstrings"))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let strings = try XCTUnwrap(json["strings"] as? [String: Any])
        for entry in ShortcutCatalog.shared.entries {
            XCTAssertNotNil(strings[entry.title], "\(entry.title) has no entry in the string catalog")
        }
    }
}

final class FolderChoiceTests: XCTestCase {
    func testDefaultFoldersAreShownWithTheHomeFolderAsTilde() {
        XCTAssertEqual(FolderChoice.displayPath(nil, fallback: .picturesDirectory), "~/Pictures/\(AppInfo.name)")
        XCTAssertEqual(FolderChoice.displayPath(nil, fallback: .moviesDirectory), "~/Movies/\(AppInfo.name)")
    }

    func testAChosenFolderIsShownAsChosen() {
        XCTAssertEqual(FolderChoice.displayPath("/Volumes/Disk/Captures", fallback: .picturesDirectory), "/Volumes/Disk/Captures")
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        XCTAssertEqual(FolderChoice.displayPath(home + "/Desktop/Shots", fallback: .picturesDirectory), "~/Desktop/Shots")
    }
}

final class SettingsPersistenceTests: XCTestCase {
    func testNewSettingsLoadFromOldSavedOnes() throws {
        let old = Data(#"{"audioEnabled":false,"obsStreamPort":9000}"#.utf8)
        let settings = try JSONDecoder().decode(MirrorSettings.self, from: old)
        XCTAssertFalse(settings.audioEnabled)
        XCTAssertEqual(settings.obsStreamPort, 9000)
        XCTAssertFalse(settings.mirrorOnConnect)
        XCTAssertNil(settings.screenshotFolder)
        XCTAssertNil(settings.recordingFolder)
    }

    func testFoldersRoundTrip() throws {
        var settings = MirrorSettings()
        settings.mirrorOnConnect = true
        settings.screenshotFolder = "/tmp/shots"
        let copy = try JSONDecoder().decode(MirrorSettings.self, from: try JSONEncoder().encode(settings))
        XCTAssertEqual(copy, settings)
    }

    func testOutputFilesUseTheChosenFolderOnlyWhenItExists() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let chosen = try OutputFiles.newURL(in: .picturesDirectory, prefix: "Shot", pathExtension: "png", custom: folder.path)
        XCTAssertEqual(chosen.deletingLastPathComponent().path, folder.path)
        let missing = try OutputFiles.newURL(in: .picturesDirectory, prefix: "Shot", pathExtension: "png", custom: "/no/such/folder")
        XCTAssertTrue(missing.path.contains("/Pictures/\(AppInfo.name)/"), missing.path)
        let relative = try OutputFiles.newURL(in: .picturesDirectory, prefix: "Shot", pathExtension: "png", custom: "Documents")
        XCTAssertTrue(relative.path.contains("/Pictures/\(AppInfo.name)/"))
    }
}

@MainActor
final class SettingsNavigationTests: XCTestCase {
    func testHistoryGoesBackAndForward() {
        let navigator = SettingsNavigator(page: .general)
        XCTAssertFalse(navigator.canGoBack)
        navigator.select(.input)
        navigator.select(.gaming, highlighting: SettingsEntry.gameScroll.id)
        XCTAssertEqual(navigator.page, .gaming)
        XCTAssertEqual(navigator.highlight, "gameScroll")
        XCTAssertTrue(navigator.canGoBack)
        XCTAssertFalse(navigator.canGoForward)
        navigator.back()
        XCTAssertEqual(navigator.page, .input)
        XCTAssertNil(navigator.highlight)
        XCTAssertTrue(navigator.canGoForward)
        navigator.select(.video)
        XCTAssertFalse(navigator.canGoForward)
        XCTAssertEqual(navigator.history, [.general, .input, .video])
    }

    func testSelectingTheSamePageKeepsHistoryAndMovesTheHighlight() {
        let navigator = SettingsNavigator(page: .input)
        navigator.select(.input, highlighting: "scrollSpeed")
        XCTAssertEqual(navigator.history, [.input])
        XCTAssertEqual(navigator.highlight, "scrollSpeed")
    }

    func testOpeningAResultClearsTheQueryAndSelectsItsPage() {
        let navigator = SettingsNavigator(page: .general)
        navigator.query = "scroll"
        XCTAssertTrue(navigator.isSearching)
        navigator.open(.scrollSpeed)
        XCTAssertFalse(navigator.isSearching)
        XCTAssertEqual(navigator.page, .input)
        XCTAssertEqual(navigator.highlight, "scrollSpeed")
    }

    func testStoredPagesKeepWorkingAndUnknownOnesFallBack() {
        XCTAssertEqual(SettingsPage.from(stored: "rail"), .rail)
        XCTAssertEqual(SettingsPage.from(stored: "about"), .about)
        XCTAssertEqual(SettingsPage.from(stored: "nonsense"), .general)
    }
}

final class SettingsSearchTests: XCTestCase {
    private let english: (LocalizedStringResource) -> String = { $0.key }

    func testSearchMatchesTitlesAndHelpText() {
        let results = SettingsSearch.results(for: "scroll", resolve: english)
        let ids = results.map(\.id)
        XCTAssertTrue(ids.contains("scrollSpeed"))
        XCTAssertTrue(ids.contains("reverseScroll"))
        XCTAssertTrue(ids.contains("wheelSpeed"), "matched through its help text")
        XCTAssertTrue(ids.contains("gameScroll"))
        XCTAssertFalse(ids.contains("codec"))
    }

    func testSearchIgnoresCaseSpacesAndEmptyQueries() {
        XCTAssertTrue(SettingsSearch.results(for: "", resolve: english).isEmpty)
        XCTAssertTrue(SettingsSearch.results(for: "   ", resolve: english).isEmpty)
        XCTAssertEqual(SettingsSearch.results(for: "  CODEC ", resolve: english).map(\.id), ["codec"])
        XCTAssertTrue(SettingsSearch.results(for: "zzzz", resolve: english).isEmpty)
    }

    func testMatchRangeFindsTheTypedText() throws {
        let range = try XCTUnwrap(SettingsSearch.matchRange(of: "SPEED", in: "Scroll speed"))
        XCTAssertEqual("Scroll speed"[range], "speed")
        XCTAssertNil(SettingsSearch.matchRange(of: "x", in: "Scroll"))
    }

    func testEveryEntryHasUniqueIDAndEveryPageHasEntries() {
        let ids = SettingsEntry.all.map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count)
        for page in [SettingsPage.general, .appearance, .confirmations, .video, .audio, .capture, .input, .gaming, .rail, .shortcuts, .advanced] {
            XCTAssertTrue(SettingsEntry.all.contains { $0.page == page }, "\(page)")
        }
    }

    func testEveryPageIsInExactlyOneSidebarGroup() {
        let listed = SettingsPage.Group.allCases.flatMap(\.pages)
        XCTAssertEqual(Set(listed), Set(SettingsPage.allCases))
        XCTAssertEqual(listed.count, SettingsPage.allCases.count)
    }
}

final class SettingsCatalogTests: XCTestCase {
    func testEveryTitleAndHelpIsTranslated() throws {
        var url = URL(fileURLWithPath: #filePath)
        while !FileManager.default.fileExists(atPath: url.appendingPathComponent("Resources/Localizable.xcstrings").path) { url.deleteLastPathComponent() }
        let data = try Data(contentsOf: url.appendingPathComponent("Resources/Localizable.xcstrings"))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let strings = try XCTUnwrap(json["strings"] as? [String: [String: Any]])
        func key(_ resource: LocalizedStringResource) -> String { resource.key }
        var missing: [String] = []
        for page in SettingsPage.allCases {
            for resource in [page.title, page.summary] where strings[key(resource)] == nil { missing.append(key(resource)) }
        }
        for entry in SettingsEntry.all {
            if strings[key(entry.title)] == nil { missing.append(key(entry.title)) }
            if let help = entry.help, strings[key(help)] == nil { missing.append(key(help)) }
        }
        XCTAssertTrue(missing.isEmpty, "Not in Localizable.xcstrings: \(missing)")
    }
}

@MainActor
final class SettingsRenderTests: XCTestCase {
    func testEveryTabRendersInBothAppearances() throws {
        SurfaceStyle.allowsGlass = false
        defer { SurfaceStyle.allowsGlass = true }
        let defaults = isolatedDefaults()
        let appearance = AppearanceStore(defaults: defaults, apply: { _ in })
        let model = AppModel(keymapRoot: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString),
                             defaults: defaults, appearance: appearance)
        let navigator = SettingsNavigator(page: .general)
        let tabs: [(String, AnyView)] = [
            ("general", AnyView(GroupedForm { GeneralPage(model: model) })),
            ("appearance", AnyView(GroupedForm { AppearancePage(appearance: appearance) })),
            ("confirmations", AnyView(GroupedForm { ConfirmationsPage(model: model) })),
            ("video", AnyView(GroupedForm { VideoPage(model: model) })),
            ("audio", AnyView(GroupedForm { AudioPage(model: model) })),
            ("capture", AnyView(GroupedForm { CapturePage(model: model) })),
            ("input", AnyView(GroupedForm { InputPage(model: model).environmentObject(navigator) })),
            ("gaming", AnyView(GroupedForm { GamingPage(model: model) })),
            ("rail", AnyView(GroupedForm { RailTab(model: model) })),
            ("shortcuts", AnyView(GroupedForm { ShortcutsTab(model: model) })),
            ("advanced", AnyView(GroupedForm { AdvancedTab(model: model, appearance: appearance) })),
            ("about", AnyView(GroupedForm { AboutTab(updater: model.updater) })),
        ]
        for (name, view) in tabs {
            for appearanceName in [NSAppearance.Name.aqua, .darkAqua] {
                let image = try renderSnapshot(view, size: CGSize(width: 560, height: 480), name: "settings-\(name)-\(appearanceName == .aqua ? "light" : "dark")", appearance: appearanceName)
                XCTAssertFalse(isBlankImage(image), name)
            }
        }
    }
}

func isolatedDefaults() -> UserDefaults {
    let name = "benzmirror.tests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defaults.removePersistentDomain(forName: name)
    return defaults
}

final class ShortcutBookTests: XCTestCase {
    func testAChangedShortcutIsUsedAndSurvivesSaving() throws {
        var book = ShortcutBook()
        XCTAssertEqual(book.combo(for: "Mirror.Screenshot")?.display, "⌘S")
        book.set(KeyCombo("S", [.command, .option]), for: "Mirror.Screenshot")
        book.set(nil, for: "Device.Home")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "benz-shortcut-test"))
        defer { defaults.removePersistentDomain(forName: "benz-shortcut-test") }
        book.save(to: defaults)
        let loaded = ShortcutBook.load(from: defaults)
        XCTAssertEqual(loaded.combo(for: "Mirror.Screenshot")?.display, "⌥⌘S")
        XCTAssertNil(loaded.combo(for: "Device.Home"), "a removed shortcut stays removed")
        XCTAssertTrue(loaded.isChanged("Device.Home"))
    }

    func testSettingTheOriginalShortcutClearsTheChange() {
        var book = ShortcutBook()
        book.set(KeyCombo("S", [.command, .option]), for: "Mirror.Screenshot")
        book.set(KeyCombo("S"), for: "Mirror.Screenshot")
        XCTAssertFalse(book.isChanged("Mirror.Screenshot"))
    }

    func testConflictsAreFoundAgainstChangedShortcutsToo() {
        var book = ShortcutBook()
        XCTAssertEqual(book.conflict(for: KeyCombo("S"), excluding: "Device.Home")?.id, "Mirror.Screenshot")
        book.set(KeyCombo("S", [.command, .option]), for: "Mirror.Screenshot")
        XCTAssertNil(book.conflict(for: KeyCombo("S"), excluding: "Device.Home"), "the old combination is free after a change")
        XCTAssertEqual(book.conflict(for: KeyCombo("S", [.command, .option]), excluding: "Device.Home")?.id, "Mirror.Screenshot")
        XCTAssertNil(book.conflict(for: KeyCombo("S"), excluding: "Mirror.Screenshot"))
    }

    func testReservedShortcutsAreRefused() {
        XCTAssertTrue(ShortcutRegistry.reserved.contains(KeyCombo("Q")))
        XCTAssertTrue(ShortcutRegistry.reserved.contains(KeyCombo("C")))
        XCTAssertFalse(ShortcutRegistry.items.contains { ShortcutRegistry.reserved.contains($0.original) }, "no original menu shortcut collides with a reserved one")
    }
}

final class LanguageCompletenessTests: XCTestCase {
    private func placeholders(_ text: String) -> [String] {
        let pattern = try! NSRegularExpression(pattern: "%(?:\\d+\\$)?(?:lld|ld|d|@|f|\\.\\df|s|u)")
        let range = NSRange(text.startIndex..., in: text)
        return pattern.matches(in: text, range: range).map { String(text[Range($0.range, in: text)!]) }.sorted()
    }

    func testEveryOfferedLanguageIsComplete() throws {
        let data = try Data(contentsOf: projectFile("Resources/Localizable.xcstrings"))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let strings = try XCTUnwrap(json["strings"] as? [String: [String: Any]])
        for language in AppLanguage.supported where language.code != "en" {
            var missing: [String] = [], mismatched: [String] = []
            for (key, entry) in strings {
                let localizations = entry["localizations"] as? [String: [String: Any]] ?? [:]
                let english = ((localizations["en"]?["stringUnit"] as? [String: Any])?["value"] as? String) ?? key
                guard let translated = (localizations[language.code]?["stringUnit"] as? [String: Any])?["value"] as? String else { missing.append(key); continue }
                if placeholders(english) != placeholders(translated) { mismatched.append(key) }
            }
            XCTAssertTrue(missing.isEmpty, "\(language.code) is missing \(missing.count) strings, for example \(missing.prefix(3))")
            XCTAssertTrue(mismatched.isEmpty, "\(language.code) changed the placeholders of \(mismatched.prefix(3))")
        }
    }

    func testTheInfoFileListsEveryLanguage() throws {
        let plist = try XCTUnwrap(NSDictionary(contentsOf: projectFile("Resources/Info.plist")))
        let listed = Set(plist["CFBundleLocalizations"] as? [String] ?? [])
        XCTAssertEqual(listed, Set(AppLanguage.supported.map(\.code)))
    }
}
