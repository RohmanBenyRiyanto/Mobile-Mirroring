import AppKit
import DomainModels
import Foundation
import Networking

@MainActor
public final class AppUpdater: ObservableObject {
    public enum State: Equatable {
        case idle
        case checking
        case upToDate
        case available(AppRelease)
        case downloading(AppRelease)
        case downloaded(AppRelease, URL)
        case failed(String, AppRelease?)
    }

    @Published public private(set) var state = State.idle
    public var onFound: ((AppRelease) -> Void)?

    private let current: ReleaseVersion?
    private var checkedOnLaunch = false
    private let fetch: @Sendable () async throws -> Data
    private let save: @Sendable (AppRelease) async throws -> URL

    public convenience init() {
        let info = Bundle.main.infoDictionary
        let version = ReleaseVersion(short: info?["CFBundleShortVersionString"] as? String ?? "",
                                     channel: info?["BenzReleaseChannel"] as? String,
                                     build: info?["CFBundleVersion"] as? String)
        self.init(current: version,
                  fetch: { try await UpdateClient().releases() },
                  save: { release in
                      let folder = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
                      return try await UpdateClient().download(release, into: folder)
                  })
    }

    init(current: ReleaseVersion?,
         fetch: @escaping @Sendable () async throws -> Data,
         save: @escaping @Sendable (AppRelease) async throws -> URL) {
        self.current = current
        self.fetch = fetch
        self.save = save
    }

    private var isBusy: Bool {
        switch state {
        case .checking, .downloading: return true
        default: return false
        }
    }

    public func checkOnLaunch() async {
        guard !checkedOnLaunch else { return }
        checkedOnLaunch = true
        await check(quietly: true)
    }

    public func check(quietly: Bool = false) async {
        guard !isBusy, let current else { return }
        if case .downloaded = state { return }
        state = .checking
        do {
            guard let release = try AppRelease.newest(in: try await fetch(), than: current) else { state = .upToDate; return }
            state = .available(release)
            if quietly { onFound?(release) }
        } catch {
            let reason = Self.describe(error)
            state = quietly ? .idle : .failed(String(localized: "Could not check for updates: \(reason)"), nil)
        }
    }

    public func download(_ release: AppRelease) async {
        guard !isBusy else { return }
        state = .downloading(release)
        do {
            let file = try await save(release)
            state = .downloaded(release, file)
        } catch UpdateError.checksumMismatch {
            state = .failed(String(localized: "The downloaded file does not match the published checksum, so it was deleted"), release)
        } catch {
            let reason = Self.describe(error)
            state = .failed(String(localized: "Could not download the update: \(reason)"), release)
        }
    }

    public func openInstaller(_ file: URL) { NSWorkspace.shared.open(file) }

    private static func describe(_ error: Error) -> String {
        if case let UpdateError.server(status) = error { return "HTTP \(status)" }
        return error.localizedDescription
    }
}
