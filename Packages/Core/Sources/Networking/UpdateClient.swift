import CryptoKit
import DomainModels
import Foundation

public enum UpdateError: Error, Equatable {
    case server(Int)
    case checksumMismatch
}

public struct UpdateClient: Sendable {
    public static let releasesURL = URL(string: "https://api.github.com/repos/RohmanBenyRiyanto/Mobile-Mirroring/releases?per_page=20")!

    public init() {}

    public func releases() async throws -> Data {
        var request = URLRequest(url: Self.releasesURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("BenzMirror", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        try Self.check(response)
        return data
    }

    public func download(_ release: AppRelease, into folder: URL) async throws -> URL {
        let (temporary, response) = try await URLSession.shared.download(from: release.downloadURL)
        try Self.check(response)
        return try Self.keep(temporary, as: release, in: folder)
    }

    static func keep(_ temporary: URL, as release: AppRelease, in folder: URL) throws -> URL {
        defer { try? FileManager.default.removeItem(at: temporary) }
        let data = try Data(contentsOf: temporary, options: .mappedIfSafe)
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        guard digest == release.sha256 else { throw UpdateError.checksumMismatch }
        var destination = folder.appendingPathComponent(release.fileName)
        let stem = destination.deletingPathExtension().lastPathComponent
        var number = 2
        while FileManager.default.fileExists(atPath: destination.path) {
            destination = folder.appendingPathComponent("\(stem)-\(number).dmg")
            number += 1
        }
        try FileManager.default.moveItem(at: temporary, to: destination)
        var values = URLResourceValues()
        values.quarantineProperties = [kLSQuarantineTypeKey as String: kLSQuarantineTypeWebDownload as String,
                                       kLSQuarantineAgentNameKey as String: "Benz Mirror"]
        try destination.setResourceValues(values)
        return destination
    }

    private static func check(_ response: URLResponse) throws {
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw UpdateError.server(status) }
    }
}
