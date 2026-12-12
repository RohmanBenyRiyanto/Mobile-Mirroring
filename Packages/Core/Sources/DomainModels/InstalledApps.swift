import Foundation

public struct AppChoice: Identifiable, Equatable, Sendable {
    public let package: String
    public let name: String
    public let isRecent: Bool
    public var id: String { package }
}

public enum AppLabels {
    private static let store = LockedLabels()

    public static func learn(_ labels: [String: String]) { store.merge(labels) }
    public static func label(for package: String) -> String? { store.value(for: package) }
    public static func forget() { store.clear() }

    private final class LockedLabels: @unchecked Sendable {
        private let lock = NSLock()
        private var labels: [String: String] = [:]
        func merge(_ new: [String: String]) { lock.withLock { labels.merge(new) { _, latest in latest } } }
        func value(for package: String) -> String? { lock.withLock { labels[package] } }
        func clear() { lock.withLock { labels.removeAll() } }
    }
}

public enum InstalledApps {
    public static let labelsRemotePath = "/data/local/tmp/benzmirror-apps.jar"
    public static func labelsCommand(version: String) -> [String] {
        ["CLASSPATH=\(labelsRemotePath)", "app_process", "/", "com.genymobile.scrcpy.Server", version, "list_apps=true"]
    }

    public static func parseLabels(_ output: String) -> [String: String] {
        var labels: [String: String] = [:]
        for line in output.split(whereSeparator: \.isNewline) {
            let text = line.trimmingCharacters(in: .whitespaces)
            guard text.hasPrefix("* ") || text.hasPrefix("- ") else { continue }
            let body = text.dropFirst(2)
            guard let split = body.lastIndex(where: { $0 == " " || $0 == "\t" }) else { continue }
            let package = String(body[body.index(after: split)...])
            let label = body[..<split].trimmingCharacters(in: .whitespaces)
            if ForegroundApp.isValidPackage(package), !label.isEmpty { labels[package] = label }
        }
        return labels
    }

    public static let launchableCommand = "cmd package query-activities --brief -a android.intent.action.MAIN -c android.intent.category.LAUNCHER"
    public static let recentsCommand = "dumpsys activity recents | grep -E 'A=[0-9]+:'"

    public static func parse(launchableOutput: String, recentsOutput: String) -> [AppChoice] {
        var recent: [String] = []
        for line in recentsOutput.split(whereSeparator: \.isNewline) {
            guard let range = line.range(of: #"A=\d+:([A-Za-z0-9._]+)"#, options: .regularExpression) else { continue }
            let package = String(line[range]).split(separator: ":").last.map(String.init) ?? ""
            if ForegroundApp.isValidPackage(package), !recent.contains(package) { recent.append(package) }
        }
        var launchable: [String] = []
        for line in launchableOutput.split(whereSeparator: \.isNewline) {
            let text = line.trimmingCharacters(in: .whitespaces)
            guard let slash = text.firstIndex(of: "/"), !text.contains(" ") else { continue }
            let package = String(text[..<slash])
            if ForegroundApp.isValidPackage(package), !launchable.contains(package) { launchable.append(package) }
        }
        let recentSet = Set(recent)
        let all = recent.filter(Set(launchable).contains) + launchable.filter { !recentSet.contains($0) }.sorted { displayName(for: $0).localizedCaseInsensitiveCompare(displayName(for: $1)) == .orderedAscending }
        return all.map { AppChoice(package: $0, name: displayName(for: $0), isRecent: recentSet.contains($0)) }
    }

    public static func displayName(for package: String) -> String {
        AppLabels.label(for: package) ?? guessedName(for: package)
    }

    static func guessedName(for package: String) -> String {
        let generic: Set<String> = ["com", "org", "net", "io", "android", "app", "apps", "mobile", "gp", "google", "sec", "samsung", "main", "client", "release", "prod"]
        let parts = package.split(separator: ".").map(String.init)
        let qualifiers: Set<String> = ["debug", "staging", "stage", "dev", "beta", "alpha", "qa", "test", "canary", "internal", "nightly", "preview", "snapshot"]
        let meaningful = parts.filter { !generic.contains($0.lowercased()) }
        let word = meaningful.last ?? parts.last ?? package
        if qualifiers.contains(word.lowercased()), meaningful.count > 1 {
            return capitalised(meaningful[meaningful.count - 2]) + " " + capitalised(word)
        }
        return capitalised(word)
    }

    private static func capitalised(_ word: String) -> String {
        word.prefix(1).uppercased() + word.dropFirst()
    }

    public static func filter(_ apps: [AppChoice], query: String) -> [AppChoice] {
        let words = query.lowercased().split(separator: " ").map(String.init)
        guard !words.isEmpty else { return apps }
        return apps.filter { app in
            let haystack = (app.name + " " + app.package).lowercased()
            return words.allSatisfy { haystack.contains($0) }
        }
    }
}
