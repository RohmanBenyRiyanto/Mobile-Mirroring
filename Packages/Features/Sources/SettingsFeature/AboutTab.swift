import Components
import SwiftUI
import Theme
import WorkspaceFeature

struct AboutTab: View {
    var body: some View {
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
