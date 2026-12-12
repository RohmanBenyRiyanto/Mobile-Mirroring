import Components
import SwiftUI
import Theme
import WorkspaceFeature

struct AboutTab: View {
    @ObservedObject var updater: AppUpdater

    private var status: Text {
        switch updater.state {
        case .idle: return Text("Version \(AppInfo.marketingVersion)")
        case .checking: return Text("Checking for updates…")
        case .upToDate: return Text("You have the newest version")
        case let .available(release): return Text("Version \(release.version.title) is available")
        case .downloading: return Text("Downloading the update…")
        case let .downloaded(_, file): return Text("Saved to Downloads as \(file.lastPathComponent)")
        case let .failed(message, _): return Text(verbatim: message)
        }
    }

    @ViewBuilder private var action: some View {
        switch updater.state {
        case .idle, .upToDate, .failed(_, nil):
            Button("Check Now") { Task { await updater.check() } }
        case .checking, .downloading:
            ProgressView().controlSize(.small)
        case let .available(release), let .failed(_, release?):
            Button("Download") { Task { await updater.download(release) } }
        case let .downloaded(_, file):
            Button("Open Installer") { updater.openInstaller(file) }
        }
    }

    var body: some View {
        SettingsGroup("Updates") {
            CardRow {
                HStack(spacing: Theme.Space.s4) {
                    status.fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                    action.buttonStyle(PillButtonStyle())
                }
            }
        }
        SettingsGroup("Creator") {
            SettingsRow("Created by") { Text(verbatim: AppInfo.creator) }
            SettingsRow("Copyright") { Text(verbatim: "© 2026 \(AppInfo.creator) · Apache License 2.0").foregroundStyle(.secondary) }
        }
        SettingsGroup("Built on", footer: "Benz Mirror uses the scrcpy server (Apache License 2.0) on the phone. The client on the Mac is written in Swift. Nothing is installed on the phone.") {
            SettingsRow("scrcpy", detail: "Genymobile, Apache License 2.0") {
                Button("Open Website") { if let url = URL(string: "https://github.com/Genymobile/scrcpy") { NSWorkspace.shared.open(url) } }.buttonStyle(PillButtonStyle())
            }
            SettingsRow("Licenses") {
                Button("Open") {
                    if let url = Bundle.main.url(forResource: "THIRD-PARTY-NOTICES", withExtension: "txt") { NSWorkspace.shared.open(url) }
                }
                .buttonStyle(PillButtonStyle())
            }
        }
    }
}
