import Foundation

public struct ReleaseVersion: Equatable, Sendable {
    public var numbers: [Int]
    public var beta: Int?
    public var build: Int?

    public init(numbers: [Int], beta: Int? = nil, build: Int? = nil) {
        self.numbers = numbers
        self.beta = beta
        self.build = build
    }

    public init?(tag: String) {
        let text = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        let parts = text.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        guard let core = parts.first else { return nil }
        let numbers = core.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
        guard !numbers.isEmpty, numbers.allSatisfy({ $0 != nil }) else { return nil }
        self.init(numbers: numbers.compactMap { $0 })
        guard parts.count == 2 else { return }
        let suffix = parts[1].split(separator: ".", omittingEmptySubsequences: false)
        guard (2...3).contains(suffix.count), suffix[0] == "beta", let beta = Int(suffix[1]) else { return nil }
        self.beta = beta
        if suffix.count == 3 {
            guard let build = Int(suffix[2]) else { return nil }
            self.build = build
        }
    }

    public init?(short: String, channel: String?, build: String?) {
        guard var version = ReleaseVersion(tag: short), version.beta == nil else { return nil }
        if let channel, !channel.isEmpty {
            let words = channel.split(separator: " ")
            guard words.count == 2, words[0] == "beta", let beta = Int(words[1]) else { return nil }
            version.beta = beta
        }
        version.build = build.flatMap { Int($0) }
        self = version
    }

    public func isNewer(than current: ReleaseVersion) -> Bool {
        let length = max(numbers.count, current.numbers.count)
        for index in 0..<length {
            let mine = index < numbers.count ? numbers[index] : 0
            let theirs = index < current.numbers.count ? current.numbers[index] : 0
            if mine != theirs { return mine > theirs }
        }
        switch (beta, current.beta) {
        case (nil, nil): return false
        case (nil, _): return true
        case (_, nil): return false
        case let (mine?, theirs?):
            if mine != theirs { return mine > theirs }
            guard let build, let currentBuild = current.build else { return false }
            return build > currentBuild
        }
    }

    public var title: String {
        let core = numbers.map(String.init).joined(separator: ".")
        guard let beta else { return core }
        return "\(core) beta \(beta)" + (build.map { " (\($0))" } ?? "")
    }
}

public struct AppRelease: Equatable, Sendable {
    public var version: ReleaseVersion
    public var fileName: String
    public var downloadURL: URL
    public var sha256: String

    public init(version: ReleaseVersion, fileName: String, downloadURL: URL, sha256: String) {
        self.version = version
        self.fileName = fileName
        self.downloadURL = downloadURL
        self.sha256 = sha256
    }

    private struct Entry: Decodable {
        struct Asset: Decodable {
            var name: String
            var browser_download_url: String
            var digest: String?
        }
        var tag_name: String
        var draft: Bool
        var prerelease: Bool
        var assets: [Asset]
    }

    public static let downloadPrefix = "https://github.com/RohmanBenyRiyanto/Mobile-Mirroring/releases/download/"

    public static func newest(in data: Data, than current: ReleaseVersion) throws -> AppRelease? {
        let entries = try JSONDecoder().decode([Entry].self, from: data)
        var best: AppRelease?
        for entry in entries where !entry.draft && (current.beta != nil || !entry.prerelease) {
            guard let version = ReleaseVersion(tag: entry.tag_name), version.isNewer(than: best?.version ?? current),
                  let asset = entry.assets.first(where: { isSafeFileName($0.name) && $0.browser_download_url.hasPrefix(downloadPrefix) }),
                  let url = URL(string: asset.browser_download_url),
                  let digest = asset.digest, digest.hasPrefix("sha256:") else { continue }
            let sha256 = digest.dropFirst("sha256:".count).lowercased()
            guard sha256.count == 64, sha256.allSatisfy(\.isHexDigit) else { continue }
            best = AppRelease(version: version, fileName: asset.name, downloadURL: url, sha256: sha256)
        }
        return best
    }

    static func isSafeFileName(_ name: String) -> Bool {
        name.hasSuffix(".dmg") && !name.hasPrefix(".") && name.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || "-._".contains($0)) }
    }
}
