import AppKit
import ServiceManagement
import WorkspaceFeature

enum FolderChoice {
    static func displayPath(_ custom: String?, fallback: FileManager.SearchPathDirectory) -> String {
        let path = custom ?? FileManager.default.urls(for: fallback, in: .userDomainMask)[0].appendingPathComponent(AppInfo.name).path
        return (path as NSString).abbreviatingWithTildeInPath
    }

    @MainActor
    static func choose(startingAt path: String?) -> String? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        if let path { panel.directoryURL = URL(fileURLWithPath: path) }
        return panel.runModal() == .OK ? panel.url?.path : nil
    }
}

enum LoginItem {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    static func set(_ on: Bool) throws {
        if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
    }
}
