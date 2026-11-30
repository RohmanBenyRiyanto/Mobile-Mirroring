import SwiftUI

@MainActor
final class SettingsNavigator: ObservableObject {
    @Published private(set) var page: SettingsPage
    @Published private(set) var history: [SettingsPage]
    @Published private(set) var position: Int
    @Published var highlight: String?
    @Published var query = ""

    init(page: SettingsPage) {
        self.page = page
        history = [page]
        position = 0
    }

    var canGoBack: Bool { position > 0 }
    var canGoForward: Bool { position < history.count - 1 }
    var isSearching: Bool { !SettingsSearch.normalized(query).isEmpty }

    func select(_ newPage: SettingsPage, highlighting entry: String? = nil) {
        highlight = entry
        guard newPage != page else { return }
        history = Array(history.prefix(position + 1)) + [newPage]
        position = history.count - 1
        page = newPage
    }

    func back() {
        guard canGoBack else { return }
        position -= 1
        page = history[position]
        highlight = nil
    }

    func forward() {
        guard canGoForward else { return }
        position += 1
        page = history[position]
        highlight = nil
    }

    func open(_ entry: SettingsEntry) {
        query = ""
        select(entry.page, highlighting: entry.id)
    }
}
